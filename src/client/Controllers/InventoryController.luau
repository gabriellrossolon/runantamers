--!strict
-- Criaturas: grade de cartas com preview 3D girando, cor por raridade, tags de mutação/tamanho,
-- força, comida favorita (se já descoberta), Levar/Guardar e Vender (pede confirmação no 2º clique).
-- Cartas novas chegam com selo "NOVO!". Servidor decide tudo (Equip/Unequip/SellCreature).

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Net = require(Shared.Net)
local Commands = require(script.Parent.Parent.Lib.Commands)
local Locale = require(Shared.Locale)
local Format = require(Shared.Util.Format)
local Formulas = require(Shared.Util.Formulas)
local CreatureVisual = require(Shared.CreatureVisual)
local Theme = require(script.Parent.Parent.UI.Theme)
local Build = require(script.Parent.Parent.UI.Build)
local PanelLib = require(script.Parent.Parent.UI.Panel)
local Audio = require(script.Parent.Parent.Lib.Audio)
local StateController = require(script.Parent.StateController)

local InventoryController = {}

local panel: PanelLib.Panel
local grid: ScrollingFrame
local headerInfo: TextLabel
local emptyLabel: TextLabel
local cards: { [string]: Frame } = {}
local previews: { [string]: Model } = {}
local seen: { [string]: boolean } = {}
local firstSync = true
local pendingPop: { [string]: string } = {}

function InventoryController.toggle()
	panel:toggle()
end

function InventoryController.open()
	panel:open()
end

local function tag(parent: Instance, text: string, color: Color3, order: number)
	local t = Build.new("Frame", {
		Size = UDim2.fromOffset(0, 18),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = color,
		LayoutOrder = order,
		Parent = parent,
	}, { Build.corner(UDim.new(0, 9)), Build.new("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6) }) })
	Build.new("TextLabel", {
		Size = UDim2.fromOffset(0, 18),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		Font = Theme.Font,
		Text = text,
		TextSize = 13,
		TextColor3 = Color3.fromRGB(25, 20, 40),
		Parent = t,
	})
end

local function makePreview(viewport: ViewportFrame, rec: any): Model
	local model = CreatureVisual.model(rec.Species)
	CreatureVisual.applyVariants(model, rec.Species, rec.Mutation, rec.Size, false)
	local _, size = model:GetBoundingBox()
	local radius = size.Magnitude / 2
	model:PivotTo(CFrame.new(0, -size.Y / 2, 0))
	model.Parent = viewport
	local cam = Instance.new("Camera")
	cam.FieldOfView = 40
	cam.CFrame = CFrame.lookAt(Vector3.new(0, radius * 0.35, -radius * 2.9), Vector3.zero)
	cam.Parent = viewport
	viewport.CurrentCamera = cam
	return model
end

local function buildCard(id: string, rec: any, equipped: boolean, order: number): Frame
	local sp = Config.Species.ById[rec.Species]
	local rarity = Config.Rarities[sp.Rarity]
	local card = Build.new("Frame", {
		Name = id,
		LayoutOrder = order,
		BackgroundColor3 = Color3.new(1, 1, 1),
	}, {
		Build.corner(Theme.CornerSmall),
		Build.gradient(Color3.new(rarity.Color.R * 0.45, rarity.Color.G * 0.45, rarity.Color.B * 0.45), Theme.BgDark),
		Build.stroke(if equipped then Theme.Gold else rarity.Color, if equipped then 3 else 2),
	})
	local viewport = Build.new("ViewportFrame", {
		Name = "Preview",
		Size = UDim2.new(1, -8, 0, 92),
		Position = UDim2.fromOffset(4, 4),
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(200, 200, 210),
		LightColor = Color3.new(1, 1, 1),
		Parent = card,
	})
	previews[id] = makePreview(viewport, rec)

	Build.text({
		Name = "Name",
		Size = UDim2.new(1, -8, 0, 22),
		Position = UDim2.fromOffset(4, 96),
		Text = rec.Species,
		TextColor3 = rarity.Color,
		MaxTextSize = 20,
		Parent = card,
	})
	local tags = Build.new("Frame", {
		Name = "Tags",
		Size = UDim2.new(1, -8, 0, 18),
		Position = UDim2.fromOffset(4, 118),
		BackgroundTransparency = 1,
		Parent = card,
	}, { Build.list(Enum.FillDirection.Horizontal, 4) })
	tag(tags, Locale.t(`rarity.{sp.Rarity}`), rarity.Color, 1)
	if rec.Mutation ~= "Normal" then
		tag(tags, Locale.t(`mut.{rec.Mutation}`), Config.Variants.MutationById[rec.Mutation].UiColor, 2)
	end
	if rec.Size ~= "Normal" then
		tag(tags, Locale.t(`size.{rec.Size}`), Color3.fromRGB(220, 220, 240), 3)
	end
	-- Força + comida favorita (só se já descoberta alimentando).
	local entry = StateController.data and StateController.data.Bestiary[rec.Species]
	local loveIcon = ""
	if type(entry) == "table" and type(entry.Tastes) == "table" then
		for _, t in Config.Food.Types do
			if entry.Tastes[t.Id] == "Love" then
				loveIcon = `   ❤ {t.Icon}`
			end
		end
	end
	Build.text({
		Name = "Strength",
		Size = UDim2.new(1, -8, 0, 18),
		Position = UDim2.fromOffset(4, 138),
		Text = `💪 {Locale.t("inv.strength", { n = Format.number(Formulas.creaturePower(rec)) })}{loveIcon}`,
		TextColor3 = Color3.fromRGB(255, 170, 120),
		MaxTextSize = 16,
		Parent = card,
	})
	Build.button({
		Name = "Action",
		Text = Locale.t(if equipped then "inv.unequip" else "inv.equip"),
		Color = if equipped then Theme.Locked else Theme.Good,
		Size = UDim2.new(1, -12, 0, 30),
		Position = UDim2.new(0, 6, 1, -72),
		TextSize = 18,
		Parent = card,
	}, function()
		if equipped then Commands.unequip(id) else Commands.equip(id) end
	end)
	local price = Formulas.sellPrice(rec)
	local canSell = not equipped and not rec.Protected and price > 0
	local armed = false
	local sell: TextButton
	sell = Build.button({
		Name = "Sell",
		Text = if canSell then Locale.t("inv.sell", { n = Format.number(price) }) else Locale.t(if rec.Protected then "inv.protected" else "inv.inTeam"),
		Color = Color3.fromRGB(200, 150, 50),
		Size = UDim2.new(1, -12, 0, 28),
		Position = UDim2.new(0, 6, 1, -36),
		TextSize = 16,
		Parent = card,
	}, function()
		if not armed then
			armed = true
			sell.Text = Locale.t("inv.sellConfirm")
			Build.setButtonColor(sell, Theme.Bad)
			Build.pop(sell, 0.12)
			task.delay(2.5, function()
				if armed and sell.Parent then
					armed = false
					sell.Text = Locale.t("inv.sell", { n = Format.number(price) })
					Build.setButtonColor(sell, Color3.fromRGB(200, 150, 50))
				end
			end)
			return
		end
		armed = false
		Commands.sell(id)
	end)
	if not canSell then
		Build.setDisabled(sell, true)
	end
	if equipped then
		Build.text({
			Name = "InTeam",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -4, 0, 4),
			Size = UDim2.fromOffset(54, 20),
			Text = Locale.t("inv.teamTag"),
			TextColor3 = Theme.BgDark,
			BackgroundColor3 = Theme.Gold,
			BackgroundTransparency = 0,
			MaxTextSize = 13,
			Parent = card,
		})
	end
	if not firstSync and not seen[id] then
		local newTag = Build.text({
			Name = "New",
			AnchorPoint = Vector2.new(0, 0),
			Position = UDim2.fromOffset(4, 4),
			Size = UDim2.fromOffset(60, 22),
			Text = "NEW!",
			TextColor3 = Theme.Gold,
			MaxTextSize = 20,
			Rotation = -12,
			Parent = card,
		})
		task.spawn(function()
			while newTag.Parent do
				Build.pop(newTag, 0.15)
				task.wait(0.9)
			end
		end)
	end
	return card
end

local function rebuild()
	local data = StateController.data
	if not data then
		return
	end
	for _, card in cards do
		card:Destroy()
	end
	table.clear(cards)
	table.clear(previews)
	local ids = Formulas.sortedCreatureIds(data)
	local equippedSet = {}
	for _, id in data.Equipped do
		equippedSet[id] = true
	end
	for i, id in ids do
		local card = buildCard(id, data.Creatures[id], equippedSet[id] == true, i)
		card.Parent = grid
		cards[id] = card
	end
	for id, kind in pendingPop do
		local card = cards[id]
		if card then
			Build.pop(card, if kind == "Equipped" then 0.15 else -0.08)
			Build.flash(card, if kind == "Equipped" then Theme.Good else Theme.Locked, 0.4)
		end
	end
	table.clear(pendingPop)
	emptyLabel.Visible = #ids == 0
	headerInfo.Text = `{Locale.t("inv.workers", { n = #data.Equipped, max = data.Slots })}   •   {Locale.t("inv.count", { n = #ids, max = Config.Economy.InventoryLimit })}`
end

local function markAllSeen()
	local data = StateController.data
	if data then
		for id in data.Creatures do
			seen[id] = true
		end
	end
end

function InventoryController.Init()
	panel = PanelLib.new("InventoryPanel", "inv.title", Vector2.new(760, 540))
	headerInfo = Build.text({
		Name = "Info",
		Size = UDim2.new(1, 0, 0, 26),
		TextColor3 = Theme.TextDim,
		MaxTextSize = 20,
		Parent = panel.Body,
	})
	grid = Build.new("ScrollingFrame", {
		Name = "Grid",
		Position = UDim2.fromOffset(0, 34),
		Size = UDim2.new(1, 0, 1, -34),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 8,
		ScrollBarImageColor3 = Theme.Gold,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		Parent = panel.Body,
	}, {
		Build.new("UIGridLayout", {
			CellSize = UDim2.fromOffset(150, 246),
			CellPadding = UDim2.fromOffset(10, 10),
			SortOrder = Enum.SortOrder.LayoutOrder,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
		}),
		Build.padding(6),
	})
	emptyLabel = Build.text({
		Name = "Empty",
		Size = UDim2.new(1, 0, 0.5, 0),
		Position = UDim2.fromScale(0, 0.25),
		Text = Locale.t("inv.empty"),
		TextColor3 = Theme.TextDim,
		MaxTextSize = 26,
		Visible = false,
		Parent = panel.Body,
	})

	panel.Opened:Connect(rebuild)
	panel.Closed:Connect(markAllSeen)
	Locale.Changed:Connect(function()
		emptyLabel.Text = Locale.t("inv.empty")
		if panel.IsOpen then
			rebuild()
		end
	end)

	-- Gira os previews só com o painel aberto.
	RunService.PreRender:Connect(function()
		if not panel.IsOpen then
			return
		end
		local t = os.clock()
		for _, model in previews do
			if model.Parent then
				local _, size = model:GetBoundingBox()
				model:PivotTo(CFrame.new(0, -size.Y / 2 + math.sin(t * 2) * 0.15, 0) * CFrame.Angles(0, t * 0.8, 0))
			end
		end
	end)
end

function InventoryController.Start()
	StateController.Changed:Connect(function(data, previous)
		if firstSync then
			firstSync = false
			for id in data.Creatures do
				seen[id] = true
			end
		end
		if panel.IsOpen then
			rebuild()
		end
	end)
	Net.event("Fx").OnClientEvent:Connect(function(name: string, payload)
		if name == "CreatureSold" then
			Audio.play("Purchase", { pitch = 1.1 })
			local NotifyController = require(script.Parent.NotifyController) :: any
			NotifyController.show(Locale.t("n.sold", { species = payload.Species, n = Format.number(payload.Amount) }), "reward")
		elseif name == "Equipped" or name == "Unequipped" then
			Audio.play(if name == "Equipped" then "Equip" else "Unequip")
			-- O snapshot chega logo depois e reconstrói as cartas; o efeito é aplicado após o rebuild.
			pendingPop[payload.CreatureId] = name
		end
	end)
	local _ = TweenService
end

return InventoryController
