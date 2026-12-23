--!strict
-- Boneco de treino da vila (Config.Dummy). Só cliente:
--   * prompt "Configurar" no boneco (cada jogador vê o seu) e o painel para escolher o elemento;
--   * o elemento escolhido vira um atributo LOCAL "Element" no modelo compartilhado: a placa, a barra
--     do inimigo, as setas ▲▼ das cartas e os avisos de efetividade passam a mostrar o MEU boneco;
--   * medidor de dano durante a luta com o boneco: DPS, total, tempo, maior golpe e dano por fonte.
-- O servidor decide o dano; o medidor só soma o que chega nos Fx da minha luta.

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Net = require(Shared.Net)
local Locale = require(Shared.Locale)
local Format = require(Shared.Util.Format)
local Formulas = require(Shared.Util.Formulas)
local Commands = require(script.Parent.Parent.Lib.Commands)
local Audio = require(script.Parent.Parent.Lib.Audio)
local Juice = require(script.Parent.Parent.Lib.Juice)
local Theme = require(script.Parent.Parent.UI.Theme)
local Build = require(script.Parent.Parent.UI.Build)
local HudLayout = require(script.Parent.Parent.UI.HudLayout)
local PanelLib = require(script.Parent.Parent.UI.Panel)
local ElementBadge = require(script.Parent.Parent.UI.ElementBadge)
local StateController = require(script.Parent.StateController)

local TrainingController = {}

local localPlayer = Players.LocalPlayer
local STRAW = Color3.fromRGB(255, 222, 130)
local myId = `Dummy_{localPlayer.UserId}`

local dummyModel: Model? = nil
local panel: PanelLib.Panel
local cards: { [string]: { Frame: TextButton, Stroke: UIStroke, Check: Frame } } = {}
local teamRow: Frame

-- Medidor ------------------------------------------------------------------------------------------
type Source = { Key: string, Label: string, Color: Color3, Total: number, Order: number }
local meter = {
	Total = 0,
	Hits = 0,
	Max = 0,
	Active = 0, -- segundos em luta (pausas longas contam só IdlePause)
	Last = 0, -- os.clock() do último dano (0 = ainda não bateu)
	Recent = {} :: { { At: number, Amount: number } },
	Sources = {} :: { [string]: Source },
	Best = 0, -- melhor DPS desta sessão no boneco
}
local hud: ScreenGui
local hudRoot: Frame
local dpsLabel: TextLabel
local nowLabel: TextLabel
local statsLabel: TextLabel
local bestLabel: TextLabel
local list: Frame
local meterBadge: Frame
local rows: { [string]: { Row: Frame, Fill: Frame, Value: TextLabel } } = {}

local SOURCE_COLORS = {
	basic = Color3.fromRGB(235, 235, 245),
	spark = Theme.Energy,
	poison = Color3.fromRGB(150, 230, 90),
}

local function resetMeter()
	meter.Total, meter.Hits, meter.Max, meter.Active, meter.Last = 0, 0, 0, 0, 0
	table.clear(meter.Recent)
	table.clear(meter.Sources)
	for _, r in rows do
		r.Row:Destroy()
	end
	table.clear(rows)
end

local function elapsed(): number
	if meter.Last == 0 then
		return 0
	end
	return meter.Active + math.min(os.clock() - meter.Last, Config.Dummy.IdlePause)
end

local function dps(): number
	return meter.Total / math.max(elapsed(), 1)
end

local function windowDps(): number
	local t = os.clock()
	local span = Config.Dummy.WindowSeconds
	local sum = 0
	for i = #meter.Recent, 1, -1 do
		local e = meter.Recent[i]
		if t - e.At > span then
			table.remove(meter.Recent, i)
		else
			sum += e.Amount
		end
	end
	return sum / math.max(math.min(span, elapsed()), 1)
end

local function rowFor(src: Source)
	local r = rows[src.Key]
	if r then
		return r
	end
	local row = Build.new("Frame", { Name = src.Key, Size = UDim2.new(1, 0, 0, 22), BackgroundTransparency = 1, LayoutOrder = src.Order, Parent = list })
	local bar = Build.new("Frame", {
		Name = "Bar", Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = Theme.BgDark, BackgroundTransparency = 0.25, Parent = row,
	}, { Build.corner(UDim.new(0, 6)) })
	local fill = Build.new("Frame", {
		Name = "Fill", Size = UDim2.fromScale(0, 1), BackgroundColor3 = src.Color, BackgroundTransparency = 0.45, Parent = bar,
	}, { Build.corner(UDim.new(0, 6)) })
	Build.text({
		Size = UDim2.new(0.62, -8, 1, -4), Position = UDim2.fromOffset(8, 2), Text = src.Label, TextXAlignment = Enum.TextXAlignment.Left,
		MaxTextSize = 15, TextColor3 = Theme.Text, Parent = row,
	})
	local value = Build.text({
		Size = UDim2.new(0.38, -8, 1, -4), Position = UDim2.new(0.62, 0, 0, 2), Text = "", TextXAlignment = Enum.TextXAlignment.Right,
		MaxTextSize = 15, TextColor3 = Theme.TextDim, Parent = row,
	})
	r = { Row = row, Fill = fill, Value = value }
	rows[src.Key] = r
	Build.pop(row, 0.15)
	return r
end

local function addDamage(key: string, label: string, color: Color3, amount: number, order: number)
	if amount <= 0 then
		return
	end
	local t = os.clock()
	if meter.Last > 0 then
		meter.Active += math.min(t - meter.Last, Config.Dummy.IdlePause)
	end
	meter.Last = t
	meter.Total += amount
	meter.Hits += 1
	meter.Max = math.max(meter.Max, amount)
	table.insert(meter.Recent, { At = t, Amount = amount })
	local src = meter.Sources[key]
	if not src then
		src = { Key = key, Label = label, Color = color, Total = 0, Order = order }
		meter.Sources[key] = src
	end
	src.Total += amount
	-- Pulso no número a cada golpe; mais forte nos grandes.
	if dpsLabel then
		Build.pop(dpsLabel, if amount >= meter.Max then 0.16 else 0.06)
	end
end

local function refreshMeter()
	if not hud or not hud.Enabled then
		return
	end
	local value = dps()
	dpsLabel.Text = Format.rate(math.floor(value * 10 + 0.5) / 10)
	nowLabel.Text = Locale.t("dummy.now", { value = Format.rate(math.floor(windowDps() + 0.5)) })
	statsLabel.Text = Locale.t("dummy.stats", {
		total = Format.number(meter.Total), time = Format.seconds(elapsed()), hits = meter.Hits, max = Format.number(meter.Max),
	})
	if meter.Hits >= 5 and elapsed() >= 5 and value > meter.Best + 0.05 then
		meter.Best = value
	end
	bestLabel.Text = if meter.Best > 0 then Locale.t("dummy.best", { value = Format.rate(math.floor(meter.Best + 0.5)) }) else ""
	for _, src in meter.Sources do
		local r = rowFor(src)
		local share = if meter.Total > 0 then src.Total / meter.Total else 0
		r.Value.Text = `{Format.number(src.Total)}  ·  {math.floor(share * 100 + 0.5)}%`
		TweenService:Create(r.Fill, Theme.Ease.Smooth, { Size = UDim2.fromScale(share, 1) }):Play()
		r.Row.LayoutOrder = -math.floor(src.Total)
	end
end

local function onFx(name: string, payload: any)
	if type(payload) ~= "table" or payload.UserId ~= localPlayer.UserId or payload.SpawnId ~= myId then
		return
	end
	local amount = tonumber(payload.Damage) or 0
	if name == "BattleHit" then
		addDamage("basic", Locale.t("dummy.src.basic"), SOURCE_COLORS.basic, amount, 1)
	elseif name == "SkillUsed" then
		local def = Config.Skills.ById[payload.Skill]
		local color = if payload.Slot == 4 then Color3.fromRGB(255, 214, 110) elseif payload.Slot == 3 then Theme.Gold elseif payload.Slot == 0 then Color3.fromRGB(255, 150, 90) else Color3.fromRGB(140, 190, 255)
		local label = Locale.t(`skill.{payload.Skill}`)
		if payload.Slot == 0 then
			label = `{label} ({Locale.t("dummy.src.entry")})`
		end
		addDamage(`skill:{payload.Skill}`, label, color, amount, 2 + (if def then def.Slot else 0))
	elseif name == "StatusTick" and payload.Kind == "Burn" then
		addDamage("burn", Locale.t("st.Burn"), Color3.fromRGB(255, 120, 50), amount, 6)
	elseif name == "StatusTick" then
		addDamage("poison", Locale.t("dummy.src.poison"), SOURCE_COLORS.poison, amount, 6)
	elseif name == "Reaction" and amount > 0 then
		addDamage("rx:" .. payload.Id, Locale.t("rx." .. payload.Id), Color3.fromRGB(255, 230, 120), amount, 9)
	elseif name == "TamerMagic" and amount>0 then
		addDamage("magic:"..payload.Id,Locale.t("magic."..payload.Id),Config.Spells.Defs[payload.Id].Color,amount,8)
	elseif name == "SpellConfirmed" then
		addDamage("spark", Locale.t("dummy.src.spark"), SOURCE_COLORS.spark, amount, 7)
	end
end

-- Vida local ---------------------------------------------------------------------------------------
-- Cada jogador tem a vida do seu boneco (DummyHP/DummyMaxHP, do servidor). Só no meu cliente ela vai
-- para os atributos HP/MaxHP do modelo, que a placa e a barra da luta leem como num selvagem.
local function applyLocalHp()
	if not dummyModel then
		return
	end
	local max = (localPlayer:GetAttribute("DummyMaxHP") :: number?) or Config.Dummy.MaxHp
	local hp = (localPlayer:GetAttribute("DummyHP") :: number?) or max
	local before = dummyModel:GetAttribute("HP") :: number?
	dummyModel:SetAttribute("MaxHP", max)
	dummyModel:SetAttribute("HP", hp)
	if before and hp > before + max * 0.5 then
		-- Esvaziou e encheu de novo: brilho de "vida infinita".
		local pos = dummyModel:GetPivot().Position
		Juice.burst(pos + Vector3.yAxis * 4, Color3.fromRGB(140, 255, 120), 16, "spark", 0.9)
		Juice.shockwave(pos + Vector3.yAxis * 0.3, Color3.fromRGB(140, 255, 120), 7)
		Audio.playAt("Sparkle", pos, { volume = 0.5 })
	end
end

-- Elemento local ------------------------------------------------------------------------------------
local function myElement(): string?
	return localPlayer:GetAttribute("DummyElement") :: string?
end

local function applyLocalElement()
	if dummyModel then
		-- Só no meu cliente: cada jogador vê o boneco com o elemento que escolheu.
		dummyModel:SetAttribute("Element", myElement())
	end
	if meterBadge then
		local el = myElement()
		if el then
			ElementBadge.set(meterBadge, el)
		else
			ElementBadge.setNeutral(meterBadge)
		end
	end
end

-- Painel de configuração -----------------------------------------------------------------------------
local function relationText(attacker: string?, defender: string?): (string, Color3)
	local rel = Config.Elements.relation(attacker, defender)
	if rel == "Strong" then
		return "▲ " .. Locale.t("dummy.rel.strong"), Color3.fromRGB(110, 235, 120)
	elseif rel == "Weak" then
		return "▼ " .. Locale.t("dummy.rel.weak"), Color3.fromRGB(255, 110, 100)
	end
	return "= " .. Locale.t("dummy.rel.neutral"), Theme.TextDim
end

local function refreshTeam()
	if not teamRow then
		return
	end
	for _, child in teamRow:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	local data = StateController.data
	if not data then
		return
	end
	local target = myElement()
	for i, id in data.Equipped or {} do
		local rec = data.Creatures[id]
		if not rec then
			continue
		end
		local el = Formulas.elementOf(rec)
		local text, color = relationText(el, target)
		local chip = Build.new("Frame", {
			Name = "Member", Size = UDim2.fromOffset(168, 40), BackgroundColor3 = Theme.BgDark, BackgroundTransparency = 0.2,
			LayoutOrder = i, Parent = teamRow,
		}, { Build.corner(Theme.CornerSmall), Build.stroke(color, 1.5, 0.3) })
		local badge = ElementBadge.new(chip, 28, { Position = UDim2.fromOffset(6, 6) })
		ElementBadge.set(badge, el)
		Build.text({
			Size = UDim2.new(1, -44, 0, 18), Position = UDim2.fromOffset(40, 3), Text = rec.Species, MaxTextSize = 16,
			TextXAlignment = Enum.TextXAlignment.Left, Parent = chip,
		})
		Build.text({
			Size = UDim2.new(1, -44, 0, 15), Position = UDim2.fromOffset(40, 21), Text = text, TextColor3 = color, MaxTextSize = 13,
			TextXAlignment = Enum.TextXAlignment.Left, Parent = chip,
		})
	end
end

local function refreshCards(animate: boolean)
	local current = myElement() or "None"
	for id, card in cards do
		local on = id == current
		card.Stroke.Color = if on then Theme.Gold else Theme.StrokeSoft
		card.Stroke.Thickness = if on then 3 else 1.5
		card.Check.Visible = on
		if on and animate then
			Build.pop(card.Frame, 0.12)
		end
	end
	refreshTeam()
end

local function card(parent: Instance, id: string, order: number)
	local def = Config.Elements.ById[id]
	local button = Build.new("TextButton", {
		Name = id, Size = UDim2.fromOffset(118, 132), BackgroundColor3 = Color3.new(1, 1, 1), AutoButtonColor = false, Text = "",
		LayoutOrder = order, Parent = parent,
	}, { Build.corner(Theme.CornerSmall), Build.gradient(Theme.BgLight, Theme.BgDark) })
	local stroke = Build.stroke(Theme.StrokeSoft, 1.5)
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = button
	local badge = ElementBadge.new(button, 60, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 8) })
	if def then
		ElementBadge.set(badge, id)
	else
		ElementBadge.setNeutral(badge)
	end
	Build.text({
		Size = UDim2.new(1, -8, 0, 22), Position = UDim2.fromOffset(4, 72), MaxTextSize = 19,
		Text = if def then Locale.t(`el.{id}`) else Locale.t("dummy.none"), TextColor3 = if def then def.Color:Lerp(Color3.new(1, 1, 1), 0.35) else Theme.TextDim,
		Parent = button,
	})
	-- Ensina o ciclo: quem vence este elemento (o time leva vantagem com ele).
	local hint = Build.new("Frame", {
		Size = UDim2.new(1, -8, 0, 26), Position = UDim2.fromOffset(4, 98), BackgroundTransparency = 1, Parent = button,
	}, { Build.list(Enum.FillDirection.Horizontal, 4, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center) })
	if def then
		local beater: string? = nil
		for _, other in Config.Elements.List do
			if other.Beats == id then
				beater = other.Id
			end
		end
		Build.text({ Size = UDim2.fromOffset(64, 18), AutomaticSize = Enum.AutomaticSize.X, Text = Locale.t("dummy.weakTo"), MaxTextSize = 13,
			TextColor3 = Theme.TextDim, LayoutOrder = 1, Parent = hint })
		local small = ElementBadge.new(hint, 22, { LayoutOrder = 2 })
		ElementBadge.set(small, beater)
	else
		Build.text({ Size = UDim2.fromOffset(100, 18), Text = Locale.t("dummy.allNeutral"), MaxTextSize = 13, TextColor3 = Theme.TextDim,
			LayoutOrder = 1, Parent = hint })
	end
	local check = Build.new("Frame", {
		Name = "Check", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -6, 0, 6), Size = UDim2.fromOffset(22, 22),
		BackgroundColor3 = Theme.Gold, Visible = false, Parent = button,
	}, { Build.corner(UDim.new(1, 0)) })
	Build.text({ Size = UDim2.fromScale(1, 1), Text = "✓", TextColor3 = Theme.BgDark, MaxTextSize = 16, TextStrokeTransparency = 1, Parent = check })
	button.MouseEnter:Connect(function()
		Audio.play("UiHover")
		TweenService:Create(Build.scaleOf(button), Theme.Ease.Quick, { Scale = 1.05 }):Play()
	end)
	button.MouseLeave:Connect(function()
		TweenService:Create(Build.scaleOf(button), Theme.Ease.Quick, { Scale = 1 }):Play()
	end)
	button.Activated:Connect(function()
		if (myElement() or "None") == id then
			Build.pop(button, 0.08)
			return
		end
		Audio.play("UiClick")
		Audio.play("Sparkle", { volume = 0.4, pitch = 1.2 })
		Build.pop(button, 0.2)
		Commands.setDummyElement(if def then id else nil)
	end)
	cards[id] = { Frame = button, Stroke = stroke, Check = check }
end

local function buildPanel()
	panel = PanelLib.new("Training", "dummy.title", Vector2.new(620, 466))
	local body = panel.Body
	Build.text({
		Size = UDim2.new(1, 0, 0, 22), Text = Locale.t("dummy.help"), MaxTextSize = 17, TextColor3 = Theme.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left, Parent = body,
	})
	local grid = Build.new("Frame", {
		Name = "Grid", Size = UDim2.new(1, 0, 0, 280), Position = UDim2.fromOffset(0, 30), BackgroundTransparency = 1, Parent = body,
	})
	Build.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(118, 132), CellPadding = UDim2.fromOffset(10, 10), SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center, Parent = grid,
	})
	card(grid, "None", 0)
	for i, id in Config.Dummy.Elements do
		card(grid, id, i)
	end
	Build.text({
		Size = UDim2.new(1, 0, 0, 20), Position = UDim2.fromOffset(0, 318), Text = Locale.t("dummy.team"), MaxTextSize = 16,
		TextColor3 = Theme.Gold, TextXAlignment = Enum.TextXAlignment.Left, Parent = body,
	})
	teamRow = Build.new("Frame", {
		Name = "Team", Size = UDim2.new(1, 0, 0, 44), Position = UDim2.fromOffset(0, 342), BackgroundTransparency = 1, Parent = body,
	}, { Build.list(Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Center) })
	panel.Opened:Connect(function()
		refreshCards(false)
	end)
end

-- Medidor (HUD) -------------------------------------------------------------------------------------
local function buildHud()
	hud = Build.new("ScreenGui", {
		Name = "TrainingMeter", ResetOnSpawn = false, DisplayOrder = 6, Enabled = false, IgnoreGuiInset = false,
		Parent = localPlayer:WaitForChild("PlayerGui"),
	})
	local dock = Build.new("Frame",{Name="TrainingDock",Size=UDim2.fromOffset(268,300),
		AnchorPoint=Vector2.new(1,0),BackgroundTransparency=1,Parent=hud})
	hudRoot = Build.new("Frame", {
		Name = "Meter", AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1,0), Size = UDim2.fromScale(1,1),
		BackgroundColor3 = Color3.new(1, 1, 1), Parent = dock,
	}, {
		Build.corner(Theme.Corner),
		Build.gradient(Color3.fromRGB(48, 40, 30), Color3.fromRGB(20, 18, 24)),
		Build.stroke(Color3.fromRGB(230, 180, 90), 2),
	})
	-- DPS e comandos fixos. Só os detalhes e o histórico de golpes rolam.
	local fit = Build.new("UIScale", { Parent = dock })
	local details = Build.new("ScrollingFrame", {
		Name="Details", Position=UDim2.fromOffset(0,65), Size=UDim2.new(1,0,1,-116),
		ScrollBarThickness=4, ScrollBarImageColor3=STRAW, BackgroundTransparency=1,
		BorderSizePixel=0, ScrollingDirection=Enum.ScrollingDirection.Y, Parent=hudRoot,
	})
	meterBadge = ElementBadge.new(hudRoot, 30, { Position = UDim2.fromOffset(12, 10) })
	Build.text({
		Size = UDim2.new(1, -60, 0, 22), Position = UDim2.fromOffset(48, 6), Text = Locale.t("dummy.name"), MaxTextSize = 17,
		TextColor3 = STRAW, TextXAlignment = Enum.TextXAlignment.Left, Parent = hudRoot,
	})
	dpsLabel = Build.text({
		Name = "Dps", Size = UDim2.fromOffset(135,34), Position = UDim2.fromOffset(46,27),
		Text = "0", MaxTextSize = 54, TextColor3 = Theme.Text, TextStrokeTransparency = 0.2, Parent = hudRoot,
	})
	Build.text({
		Size = UDim2.fromOffset(50,24), Position = UDim2.fromOffset(180,32), Text = "DPS",
		MaxTextSize = 15, TextColor3 = STRAW, Parent = hudRoot,
	})
	nowLabel = Build.text({
		Size = UDim2.new(1, -24, 0, 18), Position = UDim2.fromOffset(12, 0), Text = "", MaxTextSize = 15, TextColor3 = Theme.TextDim,
		Parent = details,
	})
	statsLabel = Build.text({
		Size = UDim2.new(1, -24, 0, 34), Position = UDim2.fromOffset(12, 20), Text = "", MaxTextSize = 14, TextColor3 = Theme.Text,
		TextWrapped = true, Parent = details,
	})
	bestLabel = Build.text({
		Size = UDim2.new(1, -24, 0, 16), Position = UDim2.fromOffset(12, 56), Text = "", MaxTextSize = 14, TextColor3 = Theme.Gold,
		Parent = details,
	})
	list = Build.new("Frame", {
		Name = "Sources", Size = UDim2.new(1, -24, 0, 0), Position = UDim2.fromOffset(12, 78), AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1, Parent = details,
	}, { Build.list(Enum.FillDirection.Vertical, 4) })
	local buttons = Build.new("Frame", {
		Name = "Buttons", AnchorPoint = Vector2.new(0, 1), Size = UDim2.new(1, -24, 0, 36), Position = UDim2.new(0, 12, 1, -10),
		BackgroundTransparency = 1, Parent = hudRoot,
	}, { Build.list(Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Center) })
	Build.button({ Name = "Element", Text = Locale.t("dummy.btn.element"), Color = Color3.fromRGB(190, 130, 60), Size = UDim2.fromOffset(78, 34),
		LayoutOrder = 1, Parent = buttons }, function()
		panel:open()
	end)
	Build.button({ Name = "Reset", Text = Locale.t("dummy.btn.reset"), Color = Theme.Info, Size = UDim2.fromOffset(78, 34),
		LayoutOrder = 2, Parent = buttons }, function()
		resetMeter()
		refreshMeter()
		Build.pop(dpsLabel, 0.2)
	end)
	Build.button({ Name = "Stop", Text = Locale.t("dummy.btn.stop"), Color = Theme.Bad, Size = UDim2.fromOffset(78, 34),
		LayoutOrder = 3, Parent = buttons }, function()
		Commands.stopDummy()
	end)
	local function resize()
		local w,h = hud.AbsoluteSize.X,hud.AbsoluteSize.Y
		local portrait = w < 540
		local factor = HudLayout.trainingScale(hud.AbsoluteSize)
		fit.Scale = factor
		local top = if portrait then 14+110*math.clamp(math.min((w-32)/408,h/570),.74,1.06)
			elseif w>=980 then 72 elseif w>=660 and h<410 then 6 else 94
		local reserved = if portrait then 346 elseif h<480 then 125 else 172
		local content = 82 + math.max(0,(#list:GetChildren()-1)*26-4)
		local available = (h-top-reserved)/factor
		dock.Size=UDim2.fromOffset(268,math.clamp(116+content,144,math.max(144,available)))
		dock.Position=UDim2.new(1,-8,0,top)
		details.CanvasSize=UDim2.fromOffset(0,content)
	end
	list.ChildAdded:Connect(resize)
	list.ChildRemoved:Connect(resize)
	hud:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
	resize()
end

local function showHud(on: boolean)
	if on == hud.Enabled then
		return
	end
	if on then
		resetMeter()
		applyLocalElement()
		hud.Enabled = true
		local s = Build.scaleOf(hudRoot)
		s.Scale = 0.6
		TweenService:Create(s, Theme.Ease.Pop, { Scale = 1 }):Play()
		refreshMeter()
	else
		local s = Build.scaleOf(hudRoot)
		local out = TweenService:Create(s, Theme.Ease.In, { Scale = 0.6 })
		out.Completed:Once(function()
			if localPlayer:GetAttribute("BattleTarget") ~= myId then
				hud.Enabled = false
			end
		end)
		out:Play()
	end
end

-- Prompt no boneco ----------------------------------------------------------------------------------
local function attach(model: Instance)
	if not model:IsA("Model") or not model:GetAttribute("Dummy") or dummyModel == model then
		return
	end
	dummyModel = model
	applyLocalElement()
	applyLocalHp()
	local root = model.PrimaryPart or model:WaitForChild("Root", 10) :: BasePart?
	if not root then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "DummyPrompt"
	prompt.ActionText = Locale.t("dummy.prompt")
	prompt.ObjectText = Locale.t("dummy.name")
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.UIOffset = Vector2.new(0, 40)
	prompt:SetAttribute("Kind", "Dummy")
	prompt:SetAttribute("LocKey", "dummy.prompt")
	prompt.Triggered:Connect(function()
		Audio.play("UiClick")
		panel:open()
	end)
	prompt.Parent = root
end

function TrainingController.Init()
	buildPanel()
	buildHud()
end

function TrainingController.Start()
	for _, m in CollectionService:GetTagged("WildCreature") do
		attach(m)
	end
	CollectionService:GetInstanceAddedSignal("WildCreature"):Connect(attach)
	localPlayer:GetAttributeChangedSignal("DummyHP"):Connect(applyLocalHp)
	localPlayer:GetAttributeChangedSignal("DummyMaxHP"):Connect(applyLocalHp)
	localPlayer:GetAttributeChangedSignal("DummyElement"):Connect(function()
		applyLocalElement()
		refreshCards(true)
		local el = myElement()
		local def = el and Config.Elements.ById[el]
		if hud.Enabled and meterBadge then
			Build.pop(meterBadge, 0.4)
		end
		if dummyModel and def then
			Juice.burst(dummyModel:GetPivot().Position + Vector3.yAxis * 5, def.Color, 14, "spark", 0.9)
		end
	end)
	localPlayer:GetAttributeChangedSignal("BattleTarget"):Connect(function()
		showHud(localPlayer:GetAttribute("BattleTarget") == myId)
	end)
	StateController.Changed:Connect(function()
		if panel.IsOpen then
			refreshTeam()
		end
	end)
	Net.event("Fx").OnClientEvent:Connect(onFx)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= 0.25 then
			acc = 0
			refreshMeter()
		end
	end)
	Locale.Changed:Connect(function()
		for _, r in rows do
			r.Row:Destroy()
		end
		table.clear(rows)
	end)
end

return TrainingController
