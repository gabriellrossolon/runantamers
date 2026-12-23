--!strict
-- Bolsa de Ovos (Rework dos Ovos, 22/12/2026). Painel com:
--   * as 4 incubadoras do jogador (trancada / livre / contagem / PRONTO!), sempre ao vivo;
--   * os ovos da bolsa em cartas (ovo 3D girando, nome, quantos, tempo de incubação, Chances).
-- Aberto pela incubadora livre (open(slot)): cada carta ganha "Incubar" e o pedido vai ao servidor.
-- Aberto pelo HUD (open()): só consulta. Tudo visual; o servidor decide (IncubateEgg).

local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local EggsCfg = require(Shared.Config.Eggs)
local Locale = require(Shared.Locale)
local Format = require(Shared.Util.Format)
local Theme = require(script.Parent.Parent.UI.Theme)
local Build = require(script.Parent.Parent.UI.Build)
local Art = require(script.Parent.Parent.UI.Art)
local PanelLib = require(script.Parent.Parent.UI.Panel)
local EggView = require(script.Parent.Parent.UI.EggView)
local EggOdds = require(script.Parent.Parent.UI.EggOdds)
local Audio = require(script.Parent.Parent.Lib.Audio)
local Commands = require(script.Parent.Parent.Lib.Commands)
local StateController = require(script.Parent.StateController)

local EggBagController = {}

local Eggs = Config.Eggs
local panel: PanelLib.Panel
local subtitle: TextLabel
local countLabel: TextLabel
local grid: ScrollingFrame
local emptyLabel: TextLabel
local picking: number? = nil

type Card = { Frame: Frame, Count: TextLabel, Incubate: TextButton, Order: number }
local cards: { [string]: Card } = {}
type Tile = { Frame: Frame, View: ViewportFrame, State: TextLabel, Bar: Frame, Fill: Frame, Type: string? }
local tiles: { Tile } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

local function tierColor(typeId: string): Color3
	local def = Eggs.Types[typeId]
	return if def then Config.Rarities[def.Tier].Color else Theme.Text
end

local function makeCard(def: EggsCfg.EggType, order: number): Card
	local frame = Build.new("Frame", { Name = def.Id, LayoutOrder = order, BackgroundTransparency = 1, Parent = grid })
	local color = tierColor(def.Id)
	Art.frame("Card", { Name = "Skin", ZIndex = 0, ImageColor3 = color:Lerp(Color3.new(1, 1, 1), 0.45), Parent = frame }, 0.2)
	Build.new("Frame", {
		Name = "Glow", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 62), Size = UDim2.fromOffset(84, 84),
		BackgroundColor3 = def.Color, BackgroundTransparency = 0.72, Parent = frame,
	}, { Build.corner(UDim.new(1, 0)) })
	EggView.viewport(def.Id, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 10), Size = UDim2.fromOffset(100, 104), ZIndex = 2, Parent = frame })
	Build.text({ Name = "EggName", Position = UDim2.fromOffset(10, 114), Size = UDim2.new(1, -20, 0, 22), Text = Locale.t(`egg.type.{def.Id}`), MaxTextSize = 19, Parent = frame })
	Build.text({
		Name = "Time", Position = UDim2.fromOffset(10, 136), Size = UDim2.new(1, -20, 0, 16), RichText = true,
		Text = `<font color="#{color:ToHex()}">{Locale.t(`egg.cat.{def.Category}`)}</font> · ⏳ {Format.span(def.Incubation)}`,
		Font = Theme.FontBody, TextColor3 = Theme.TextDim, MaxTextSize = 14, Parent = frame,
	})
	local chip = Build.new("Frame", { Name = "CountChip", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 10), Size = UDim2.fromOffset(50, 26), BackgroundTransparency = 1, ZIndex = 3, Parent = frame })
	Art.frame("Pill", { Name = "Skin", ZIndex = 3, ImageColor3 = def.Color:Lerp(Color3.new(1, 1, 1), 0.4), Parent = chip }, 0.18)
	local count = Build.text({ Name = "Count", Size = UDim2.fromScale(1, 1), MaxTextSize = 17, ZIndex = 4, Parent = chip })
	local odds = Build.button({
		Name = "Odds", Text = Locale.t("egg.odds"), Color = Theme.Info, TextSize = 16,
		AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 10, 1, -10), Size = UDim2.new(0.5, -14, 0, 34), Parent = frame,
	}, function()
		EggOdds.open(def.Id)
	end)
	odds.ZIndex = 3
	local incubate = Build.button({
		Name = "Incubate", Text = Locale.t("egg.panel.incubate"), Color = Theme.Good, TextSize = 16,
		AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -10, 1, -10), Size = UDim2.new(0.5, -14, 0, 34), Parent = frame,
	}, function()
		local slot = picking
		if not slot then
			return
		end
		Audio.play("EggShimmer", { volume = 0.6, pitch = 1.25 })
		Commands.incubateEgg(slot, def.Id)
		panel:close()
	end)
	incubate.ZIndex = 3
	return { Frame = frame, Count = count, Incubate = incubate, Order = order }
end

local function makeTile(slot: number, parent: Instance): Tile
	local frame = Build.new("Frame", { Name = `Slot{slot}`, LayoutOrder = slot, Size = UDim2.new(0.25, -8, 1, 0), BackgroundTransparency = 1, Parent = parent })
	Art.frame("Pill", { Name = "Skin", ZIndex = 0, ImageColor3 = Color3.fromRGB(190, 220, 255), Parent = frame }, 0.16)
	Build.text({ Name = "Num", Position = UDim2.fromOffset(10, 4), Size = UDim2.fromOffset(34, 22), Text = ({ "I", "II", "III", "IV" })[slot], TextColor3 = Theme.Gold, MaxTextSize = 20, Parent = frame })
	local view = EggView.viewport("Forest", { Position = UDim2.fromOffset(4, 18), Size = UDim2.fromOffset(46, 46), Visible = false, Parent = frame })
	local state = Build.text({ Name = "State", Position = UDim2.fromOffset(52, 10), Size = UDim2.new(1, -60, 0, 24), Text = "", MaxTextSize = 18, TextXAlignment = Enum.TextXAlignment.Left, Parent = frame })
	local bar = Build.new("Frame", { Name = "Bar", Position = UDim2.new(0, 52, 0, 40), Size = UDim2.new(1, -64, 0, 8), BackgroundColor3 = Theme.BgDark, BackgroundTransparency = 0.2, Visible = false, Parent = frame }, { Build.corner(UDim.new(1, 0)) })
	local fill = Build.new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Theme.Energy, Parent = bar }, { Build.corner(UDim.new(1, 0)) })
	return { Frame = frame, View = view, State = state, Bar = bar, Fill = fill, Type = nil }
end

local function refreshTiles()
	local data = StateController.data
	if not data or not data.Eggs then
		return
	end
	local t = now()
	for slot, tile in tiles do
		local entry = data.Eggs.Slots[tostring(slot)]
		if slot > data.Eggs.Unlocked then
			local rule = Eggs.Incubators.Unlock[slot]
			tile.View.Visible = false
			tile.Bar.Visible = false
			tile.State.Text = "🔒 " .. Locale.t("egg.inc.locked", { Level = rule.Level })
			tile.State.TextColor3 = Theme.Locked
		elseif not entry then
			tile.View.Visible = false
			tile.Bar.Visible = false
			tile.State.Text = Locale.t("egg.inc.empty")
			tile.State.TextColor3 = Theme.TextDim
		else
			if tile.Type ~= entry.Type then
				tile.Type = entry.Type
				EggView.set(tile.View, entry.Type)
			end
			tile.View.Visible = true
			local left = entry.Ends - t
			local total = Eggs.Types[entry.Type].Incubation
			if left <= 0 then
				tile.Bar.Visible = false
				tile.State.Text = Locale.t("egg.inc.ready")
				tile.State.TextColor3 = Theme.Good:Lerp(Color3.new(1, 1, 1), (math.sin(os.clock() * 5) + 1) * 0.2)
			else
				tile.Bar.Visible = true
				tile.Fill.Size = UDim2.fromScale(math.clamp(1 - left / total, 0.02, 1), 1)
				tile.State.Text = Format.countdown(left)
				tile.State.TextColor3 = Theme.Text
			end
		end
	end
end

local function refresh()
	local data = StateController.data
	if not data or not data.Eggs then
		return
	end
	local bag = data.Eggs.Bag
	local any = false
	for id, card in cards do
		local n = bag[id] or 0
		card.Frame.Visible = n > 0
		any = any or n > 0
		card.Count.Text = `x{n}`
		card.Incubate.Visible = picking ~= nil
		local odds = card.Frame:FindFirstChild("Odds") :: TextButton?
		if odds then
			odds.Size = if picking then UDim2.new(0.5, -14, 0, 34) else UDim2.new(1, -20, 0, 34)
		end
	end
	emptyLabel.Visible = not any
	countLabel.Text = Locale.t("egg.panel.count", { N = Eggs.bagCount(bag), Max = Eggs.BagMax })
	subtitle.Text = if picking then Locale.t("egg.panel.pick", { N = picking }) else Locale.t("egg.panel.sub")
	subtitle.TextColor3 = if picking then Theme.Gold else Theme.TextDim
	refreshTiles()
end

-- slot: abrir escolhendo o ovo para essa incubadora (só pela própria incubadora).
function EggBagController.open(slot: number?)
	picking = slot
	if panel.IsOpen then
		refresh()
		return
	end
	panel:open()
end

function EggBagController.isOpen(): boolean
	return panel.IsOpen
end

function EggBagController.Init()
	panel = PanelLib.new("EggBagPanel", "egg.panel.title", Vector2.new(780, 560))
	subtitle = Build.text({
		Name = "Subtitle", Size = UDim2.new(1, -130, 0, 36), Text = "", TextColor3 = Theme.TextDim, TextWrapped = true,
		Font = Theme.FontBody, MaxTextSize = 15, TextXAlignment = Enum.TextXAlignment.Left, Parent = panel.Body,
	})
	countLabel = Build.text({
		Name = "Count", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), Size = UDim2.fromOffset(120, 22),
		Text = "", TextColor3 = Theme.Gold, MaxTextSize = 18, TextXAlignment = Enum.TextXAlignment.Right, Parent = panel.Body,
	})
	local strip = Build.new("Frame", { Name = "Incubators", Position = UDim2.fromOffset(0, 44), Size = UDim2.new(1, 0, 0, 66), BackgroundTransparency = 1, Parent = panel.Body }, {
		Build.list(Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Center),
	})
	for slot = 1, #Eggs.Incubators.Unlock do
		tiles[slot] = makeTile(slot, strip)
	end
	grid = Build.new("ScrollingFrame", {
		Name = "Grid", Position = UDim2.fromOffset(0, 120), Size = UDim2.new(1, 0, 1, -120), BackgroundTransparency = 1, BorderSizePixel = 0,
		ScrollBarThickness = 6, ScrollBarImageColor3 = Theme.Gold, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), Parent = panel.Body,
	}, {
		Build.new("UIGridLayout", {
			CellSize = UDim2.new(0.25, -10, 0, 214), CellPadding = UDim2.fromOffset(10, 10),
			HorizontalAlignment = Enum.HorizontalAlignment.Left, SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Build.padding(4),
	})
	for i, def in Eggs.List do
		cards[def.Id] = makeCard(def, i)
	end
	emptyLabel = Build.text({
		Name = "Empty", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.62, 0), Size = UDim2.new(0.8, 0, 0, 60),
		Text = Locale.t("egg.panel.empty"), TextWrapped = true, TextColor3 = Theme.TextDim, Font = Theme.FontBody, MaxTextSize = 20, Visible = false, Parent = panel.Body,
	})
	panel.Opened:Connect(refresh)
	panel.Closed:Connect(function()
		picking = nil
		EggOdds.close()
	end)
	Locale.Changed:Connect(function()
		emptyLabel.Text = Locale.t("egg.panel.empty")
		for id, card in cards do
			(card.Frame:FindFirstChild("EggName") :: TextLabel).Text = Locale.t(`egg.type.{id}`);
			(card.Frame:FindFirstChild("Odds") :: TextButton).Text = Locale.t("egg.odds")
			card.Incubate.Text = Locale.t("egg.panel.incubate")
		end
		refresh()
	end)
end

function EggBagController.Start()
	StateController.Changed:Connect(function()
		if panel.IsOpen then
			refresh()
		end
	end)
	-- Contagem das incubadoras ao vivo (só com o painel aberto).
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if panel.IsOpen and acc >= 0.2 then
			acc = 0
			refreshTiles()
		end
	end)
end

return EggBagController
