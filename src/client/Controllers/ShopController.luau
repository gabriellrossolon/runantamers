--!strict
-- Mercado (GDD §5): comprar comida com Moedas de Ouro. Cartões por item: ícone grande, nome,
-- estrelas de qualidade, quanto você tem, gosto conhecido (quem adora) e botão de preço.
-- Comprável: botão verde respirando. Sem ouro: cinza com preço vermelho. Compra: flash, item voa
-- até a fileira de comida do HUD, som e confete. Servidor decide (BuyFood).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Net = require(Shared.Net)
local Commands = require(script.Parent.Parent.Lib.Commands)
local Locale = require(Shared.Locale)
local Format = require(Shared.Util.Format)
local Theme = require(script.Parent.Parent.UI.Theme)
local Build = require(script.Parent.Parent.UI.Build)
local Art = require(script.Parent.Parent.UI.Art)
local PanelLib = require(script.Parent.Parent.UI.Panel)
local Audio = require(script.Parent.Parent.Lib.Audio)
local Juice = require(script.Parent.Parent.Lib.Juice)
local StateController = require(script.Parent.StateController)
local EggView = require(script.Parent.Parent.UI.EggView)
local EggOdds = require(script.Parent.Parent.UI.EggOdds)

local ShopController = {}

type Card = {
	Frame: Frame,
	Name: TextLabel,
	Have: TextLabel,
	Loves: TextLabel,
	Buy: TextButton,
	Price: TextLabel,
	Affordable: boolean,
}

local panel: PanelLib.Panel
local cards: { [string]: Card } = {}
-- Aba Ovos (Rework dos Ovos): ovos com preço em Config.Eggs, comprados com a mesma moeda.
type EggCard = { Frame: Frame, Have: TextLabel, Buy: TextButton, Price: TextLabel, Affordable: boolean }
local eggCards: { [string]: EggCard } = {}
local tab = "Food"
local setTab: (string) -> ()

function ShopController.toggle()
	panel:toggle()
end

function ShopController.open()
	if not panel.IsOpen then
		panel:open()
	end
end

-- Espécies que você já sabe que adoram este tipo (descoberto alimentando).
local function knownLovers(data: any, typeId: string): { string }
	local list = {}
	for speciesId, entry in data.Bestiary or {} do
		if type(entry) == "table" and type(entry.Tastes) == "table" and entry.Tastes[typeId] == "Love" then
			table.insert(list, speciesId)
		end
	end
	table.sort(list)
	return list
end

local function stars(n: number): string
	return string.rep("★", n) .. string.rep("☆", 4 - n)
end

local function refresh()
	local data = StateController.data
	if not data then
		return
	end
	for id, card in cards do
		local item = Config.Food.ById[id]
		card.Name.Text = Locale.t(`food.{id}`)
		card.Have.Text = `x{data.Food[id] or 0}`
		local lovers = knownLovers(data, item.Type)
		-- Estrelas + quem adora (só o que você já descobriu alimentando).
		local starText = stars(item.Quality)
		card.Loves.Text = if #lovers > 0 then `{starText}  <font color="#ff8cab">❤ {table.concat(lovers, ", ")}</font>` else starText
		local price = item.Price or 0
		local can = data.Gold >= price and (data.Food[id] or 0) < Config.Food.StackLimit
		card.Affordable = can
		card.Price.Text = Format.number(price)
		card.Price.TextColor3 = if data.Gold >= price then Theme.Text else Theme.Bad
		card.Buy:SetAttribute("BaseColor", Theme.Good)
		Build.setDisabled(card.Buy, not can)
	end
	local room = data.Eggs and Config.Eggs.bagCount(data.Eggs.Bag) < Config.Eggs.BagMax
	for id, card in eggCards do
		local def = Config.Eggs.Types[id]
		local price = def.Price or 0
		card.Have.Text = `x{data.Eggs and data.Eggs.Bag[id] or 0}`
		local can = data.Gold >= price and room == true
		card.Affordable = can
		card.Price.Text = Format.number(price)
		card.Price.TextColor3 = if data.Gold >= price then Theme.Text else Theme.Bad
		Build.setDisabled(card.Buy, not can)
	end
end

local function makeCard(item: any, order: number): Card
	local quality = Config.Food.Qualities[item.Quality]
	local frame = Build.new("Frame", {
		Name = item.Id,
		LayoutOrder = order,
		BackgroundTransparency = 1,
		Parent = panel.Body:FindFirstChild("Grid"),
	})
	-- Moldura de carta (arte do lote 1) na cor da qualidade.
	Art.frame("Card", { Name = "Skin", ZIndex = 0, ImageColor3 = quality.Color:Lerp(Color3.new(1, 1, 1), 0.4), Parent = frame }, 0.2)
	-- Brilho de fundo na cor do tipo.
	Build.new("Frame", {
		Name = "Glow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 46),
		Size = UDim2.fromOffset(70, 70),
		BackgroundColor3 = item.Color,
		BackgroundTransparency = 0.75,
		Parent = frame,
	}, { Build.corner(UDim.new(1, 0)) })
	local icon = Art.icon(item.Art, { Name = "Icon", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 46), Size = UDim2.fromOffset(66, 66), ZIndex = 2, Parent = frame })
	local name = Build.text({ Name = "FoodName", Position = UDim2.fromOffset(14, 82), Size = UDim2.new(1, -28, 0, 22), MaxTextSize = 21, Parent = frame })
	local starsLabel = Build.text({ Name = "Stars", Position = UDim2.fromOffset(14, 104), Size = UDim2.new(1, -28, 0, 16), Text = stars(item.Quality), TextColor3 = quality.Color, RichText = true, MaxTextSize = 17, Parent = frame })
	-- Quanto você tem: selo no canto.
	local haveChip = Build.new("Frame", {
		Name = "HaveChip",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 12),
		Size = UDim2.fromOffset(54, 26),
		BackgroundTransparency = 1,
		Parent = frame,
	})
	Art.frame("Pill", { Name = "Skin", ZIndex = 0, ImageColor3 = item.Color:Lerp(Color3.new(1, 1, 1), 0.45), Parent = haveChip }, 0.18)
	local have = Build.text({ Name = "Have", Size = UDim2.fromScale(1, 1), MaxTextSize = 16, Parent = haveChip })
	local loves = starsLabel
	local buy = Build.button({
		Name = "Buy",
		Color = Theme.Good,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -14),
		Size = UDim2.new(1, -32, 0, 38),
		TextSize = 22,
	}, function()
		Commands.buyFood(item.Id, 1)
	end)
	buy.Parent = frame
	buy.Text = ""
	local HudController = require(script.Parent.HudController) :: any
	local coin = HudController.coin(28, buy)
	coin.AnchorPoint = Vector2.new(1, 0.5)
	coin.Position = UDim2.new(0.5, -4, 0.5, 0)
	coin.ZIndex = 3
	local price = Build.text({
		Name = "Price",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0.5, 2, 0.5, 0),
		Size = UDim2.new(0.5, -8, 1, -8),
		TextXAlignment = Enum.TextXAlignment.Left,
		MaxTextSize = 24,
		ZIndex = 3,
		Parent = buy,
	})
	-- Ícone balança de leve (vivo).
	icon:SetAttribute("Phase", order)
	return { Frame = frame, Name = name, Have = have, Loves = loves, Buy = buy, Price = price, Affordable = false }
end

local function makeEggCard(def: any, order: number, grid: Instance): EggCard
	local frame = Build.new("Frame", { Name = def.Id, LayoutOrder = order, BackgroundTransparency = 1, Parent = grid })
	local tier = Config.Rarities[def.Tier]
	Art.frame("Card", { Name = "Skin", ZIndex = 0, ImageColor3 = tier.Color:Lerp(Color3.new(1, 1, 1), 0.4), Parent = frame }, 0.2)
	Build.new("Frame", {
		Name = "Glow", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 52), Size = UDim2.fromOffset(78, 78),
		BackgroundColor3 = def.Color, BackgroundTransparency = 0.72, Parent = frame,
	}, { Build.corner(UDim.new(1, 0)) })
	EggView.viewport(def.Id, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 6), Size = UDim2.fromOffset(92, 92), ZIndex = 2, Parent = frame })
	Build.text({ Name = "EggName", Position = UDim2.fromOffset(12, 96), Size = UDim2.new(1, -24, 0, 22), Text = Locale.t(`egg.type.{def.Id}`), MaxTextSize = 20, Parent = frame })
	Build.text({
		Name = "Time", Position = UDim2.fromOffset(12, 118), Size = UDim2.new(1, -24, 0, 16), RichText = true,
		Text = `<font color="#{tier.Color:ToHex()}">{Locale.t(`egg.cat.{def.Category}`)}</font> · ⏳ {Format.span(def.Incubation)}`,
		Font = Theme.FontBody, TextColor3 = Theme.TextDim, MaxTextSize = 14, Parent = frame,
	})
	local haveChip = Build.new("Frame", { Name = "HaveChip", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 12), Size = UDim2.fromOffset(54, 26), BackgroundTransparency = 1, ZIndex = 3, Parent = frame })
	Art.frame("Pill", { Name = "Skin", ZIndex = 3, ImageColor3 = def.Color:Lerp(Color3.new(1, 1, 1), 0.45), Parent = haveChip }, 0.18)
	local have = Build.text({ Name = "Have", Size = UDim2.fromScale(1, 1), MaxTextSize = 16, ZIndex = 4, Parent = haveChip })
	local odds = Build.button({
		Name = "Odds", Text = Locale.t("egg.odds"), Color = Theme.Info, TextSize = 14,
		Position = UDim2.fromOffset(12, 12), Size = UDim2.fromOffset(78, 28), Parent = frame,
	}, function()
		EggOdds.open(def.Id)
	end)
	odds.ZIndex = 3
	local buy = Build.button({
		Name = "Buy", Color = Theme.Good, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -14),
		Size = UDim2.new(1, -32, 0, 38), TextSize = 22,
	}, function()
		Commands.buyEgg(def.Id)
	end)
	buy.Parent = frame
	buy.Text = ""
	local HudController = require(script.Parent.HudController) :: any
	local coin = HudController.coin(28, buy)
	coin.AnchorPoint = Vector2.new(1, 0.5)
	coin.Position = UDim2.new(0.5, -4, 0.5, 0)
	coin.ZIndex = 3
	local price = Build.text({
		Name = "Price", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0.5, 2, 0.5, 0), Size = UDim2.new(0.5, -8, 1, -8),
		TextXAlignment = Enum.TextXAlignment.Left, MaxTextSize = 24, ZIndex = 3, Parent = buy,
	})
	return { Frame = frame, Have = have, Buy = buy, Price = price, Affordable = false }
end

local function confetti(center: Vector2)
	local overlay = Players.LocalPlayer.PlayerGui:FindFirstChild("JuiceOverlay")
	if not overlay then
		return
	end
	local rng = Random.new()
	for _ = 1, 16 do
		local bit = Build.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(8, 8),
			Position = UDim2.fromOffset(center.X, center.Y),
			BackgroundColor3 = Color3.fromHSV(rng:NextNumber(), 0.55, 1),
			Rotation = rng:NextNumber(0, 360),
			ZIndex = 80,
			Parent = overlay,
		})
		local vx, vy = rng:NextNumber(-220, 220), rng:NextNumber(-380, -140)
		local start = os.clock()
		local conn
		conn = RunService.PreRender:Connect(function()
			local t = os.clock() - start
			bit.Position = UDim2.fromOffset(center.X + vx * t, center.Y + vy * t + 700 * t * t)
			bit.Rotation += 8
			bit.BackgroundTransparency = math.clamp((t - 0.45) / 0.35, 0, 1)
			if t > 0.8 then
				conn:Disconnect()
				bit:Destroy()
			end
		end)
	end
end

local function screenCenter(gui: GuiObject): Vector2
	local c = gui.AbsolutePosition + gui.AbsoluteSize / 2
	local sg = gui:FindFirstAncestorOfClass("ScreenGui")
	if sg and not sg.IgnoreGuiInset then
		c += game:GetService("GuiService"):GetGuiInset()
	end
	return c
end

local function celebrate(foodId: string)
	local card = cards[foodId]
	if not card then
		return
	end
	Build.flash(card.Frame, Theme.Good, 0.45)
	Build.pop(card.Frame, 0.06)
	local from = screenCenter(card.Frame)
	confetti(from)
	-- Item voa até a fileira de comida do HUD.
	local item = Config.Food.ById[foodId]
	local hud = Players.LocalPlayer.PlayerGui:FindFirstChild("HUD")
	local chip = hud and hud:FindFirstChild(item.Type, true) :: GuiObject?
	if chip then
		Juice.flyToGui(from, chip, 1, item.Color, function()
			Audio.play("Collect", { pitch = 1.3, volume = 0.6 })
		end)
	end
end

local function celebrateEgg(typeId: string)
	local card = eggCards[typeId]
	local def = Config.Eggs.Types[typeId]
	if not card or not def then
		return
	end
	Build.flash(card.Frame, Theme.Good, 0.45)
	Build.pop(card.Frame, 0.06)
	local from = screenCenter(card.Frame)
	confetti(from)
	local NotifyController = require(script.Parent.NotifyController) :: any
	NotifyController.show(Locale.t("egg.n.bought", { Name = Locale.t(`egg.type.{typeId}`) }), "reward")
	-- O ovo voa até a bolsa de ovos do HUD (aparece com o estado novo).
	task.delay(0.15, function()
		local HudController = require(script.Parent.HudController) :: any
		local bag = HudController.EggBag
		if bag and bag.Visible then
			Juice.flyToGui(from, bag, 3, def.Color, function(i)
				if i == 1 then
					Build.pop(bag, 0.3)
					Audio.play("Sparkle", { pitch = 1.3 })
				end
			end)
		end
	end)
end

function ShopController.Init()
	panel = PanelLib.new("ShopPanel", "shop.title", Vector2.new(720, 580))
	local subtitle = Build.text({
		Name = "Subtitle",
		Size = UDim2.new(1, 0, 0, 22),
		Text = Locale.t("shop.subtitle"),
		TextColor3 = Theme.TextDim,
		Font = Theme.FontBody,
		MaxTextSize = 16,
		Parent = panel.Body,
	})
	-- Abas: Comida | Ovos.
	local tabs = Build.new("Frame", {
		Name = "Tabs", Position = UDim2.fromOffset(0, 28), Size = UDim2.new(1, 0, 0, 40), BackgroundTransparency = 1, Parent = panel.Body,
	}, { Build.list(Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Center) })
	local tabButtons: { [string]: TextButton } = {}
	for i, id in { "Food", "Eggs" } do
		tabButtons[id] = Build.button({
			Name = id, Text = Locale.t(if id == "Food" then "shop.tab.food" else "shop.tab.eggs"), Color = Theme.Info,
			Size = UDim2.fromOffset(150, 40), TextSize = 20, LayoutOrder = i, Parent = tabs,
		}, function()
			setTab(id)
		end)
	end
	local function makeGrid(name: string): Frame
		local g = Build.new("Frame", {
			Name = name,
			Position = UDim2.fromOffset(0, 78),
			Size = UDim2.new(1, 0, 1, -78),
			BackgroundTransparency = 1,
			Parent = panel.Body,
		})
		Build.new("UIGridLayout", {
			CellSize = UDim2.new(0.33, -8, 0.5, -8),
			CellPadding = UDim2.fromOffset(10, 10),
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Parent = g,
		})
		return g
	end
	local grid = makeGrid("Grid")
	local eggGrid = makeGrid("EggGrid")
	eggGrid.Visible = false
	local order = 0
	for q = 1, 4 do
		for _, t in Config.Food.Types do
			local item = Config.Food.ById[t.Id .. q]
			if item.Price then
				order += 1
				cards[item.Id] = makeCard(item, order)
			end
		end
	end
	for i, def in Config.Eggs.List do
		if def.Price then
			eggCards[def.Id] = makeEggCard(def, i, eggGrid)
		end
	end
	setTab = function(id: string)
		tab = id
		grid.Visible = id == "Food"
		eggGrid.Visible = id == "Eggs"
		subtitle.Text = Locale.t(if id == "Food" then "shop.subtitle" else "shop.eggs.sub")
		for key, button in tabButtons do
			Build.setButtonColor(button, if key == id then Theme.Gold else Theme.Info)
		end
		local shown = if id == "Food" then grid else eggGrid
		Build.pop(shown, 0.04)
	end
	setTab("Food")
	panel.Opened:Connect(refresh)
	Locale.Changed:Connect(function()
		setTab(tab)
		for id, card in eggCards do
			(card.Frame:FindFirstChild("EggName") :: TextLabel).Text = Locale.t(`egg.type.{id}`);
			(card.Frame:FindFirstChild("Odds") :: TextButton).Text = Locale.t("egg.odds")
		end
		refresh()
	end)

	-- Botões compráveis "respiram"; ícones balançam.
	RunService.PreRender:Connect(function()
		if not panel.IsOpen then
			return
		end
		local t = os.clock()
		local s = 1 + math.sin(t * 5) * 0.035
		for _, card in cards do
			local scale = Build.scaleOf(card.Buy)
			if card.Affordable and scale.Scale > 0.95 and scale.Scale < 1.1 then
				scale.Scale = s
			end
			local icon = card.Frame:FindFirstChild("Icon") :: GuiObject?
			if icon then
				icon.Rotation = math.sin(t * 2 + ((icon:GetAttribute("Phase") :: number?) or 0)) * 6
			end
		end
		for _, card in eggCards do
			local scale = Build.scaleOf(card.Buy)
			if card.Affordable and scale.Scale > 0.95 and scale.Scale < 1.1 then
				scale.Scale = s
			end
		end
	end)
end

function ShopController.Start()
	StateController.Changed:Connect(function()
		if panel.IsOpen then
			refresh()
		end
	end)
	Net.event("Fx").OnClientEvent:Connect(function(name: string, payload)
		if name == "FoodBought" then
			Audio.play("Purchase")
			Juice.shake(0.12)
			task.defer(celebrate, payload.FoodId)
		elseif name == "EggBought" then
			Audio.play("Purchase")
			Audio.play("EggShimmer", { volume = 0.6, pitch = 1.2 })
			Juice.shake(0.12)
			task.defer(celebrateEgg, payload.Type)
		elseif name == "PurchaseFailed" then
			Audio.play("Error")
		end
	end)
end

return ShopController
