--!strict
-- Placa de combate em cima do selvagem da SUA luta (pedido do dono, 21/12/2026): nome, nível, vida,
-- tempo da luta e estados elementais ficam onde o olho já está, e não no topo da tela.
-- O chefe continua com a barra grande do topo (BattleController). Só visual (cliente).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Locale = require(ReplicatedStorage.Shared.Locale)
local Theme = require(script.Parent.Theme)
local Art = require(script.Parent.Art)
local Build = require(script.Parent.Build)
local ElementBadge = require(script.Parent.ElementBadge)
local ClassBadge = require(script.Parent.ClassBadge)

local EnemyPlate = {}

local WIDTH, HEIGHT = 260, 102
local BAR_TOP = Color3.fromRGB(255, 120, 110)
local BAR_BOTTOM = Color3.fromRGB(190, 40, 60)

-- Estado no selvagem (atributo do servidor) → elemento que o causa e texto da etiqueta.
-- StPoison guarda acúmulos; os outros guardam o fim em tempo do servidor.
-- Effect = efeito de classe (Config/Classes): etiqueta com o triângulo do efeito em vez do elemento.
-- Wb<Efeito> = efeito que o próprio selvagem se deu numa artimanha (Config/WildTricks); vêm primeiro.
local STATES: { { Attr: string, Element: string?, Effect: string?, Key: string } } = {
	{ Attr = "WbFortify", Effect = "Fortify", Key = "fx.Fortify" },
	{ Attr = "WbThorns", Effect = "Thorns", Key = "fx.Thorns" },
	{ Attr = "WbHaste", Effect = "Haste", Key = "fx.Haste" },
	{ Attr = "StStun", Effect = "Stun", Key = "fx.Stun" },
	{ Attr = "StTaunt", Effect = "Taunt", Key = "fx.Taunt" },
	{ Attr = "StWeaken", Effect = "Weaken", Key = "fx.Weaken" },
	{ Attr = "StFrozen", Element = "Astral", Key = "st.Frozen" },
	{ Attr = "StBurn", Element = "Igneous", Key = "st.Burn" },
	{ Attr = "StWet", Element = "Abyssal", Key = "st.Wet" },
	{ Attr = "StShock", Element = "Arcane", Key = "st.Shock" },
	{ Attr = "StRoot", Element = "Sylvan", Key = "st.Root" },
	{ Attr = "StPoison", Element = "Void", Key = "st.Poison" },
	{ Attr = "StSlow", Element = "Astral", Key = "st.Chill" },
	{ Attr = "StVuln", Element = "Titanic", Key = "st.Crack" },
}

type Chip = {
	Frame: Frame,
	Scale: UIScale,
	Strip: Frame,
	Expires: number,
	Duration: number,
	Exit: number?,
}

type Plate = {
	Gui: BillboardGui,
	Scale: UIScale,
	Fit: UIScale,
	Body: Frame,
	Bar: Frame,
	Name: TextLabel,
	Element: Frame,
	Clock: TextLabel,
	Fill: Frame,
	Ghost: Frame,
	Gradient: UIGradient,
	Hp: TextLabel,
	Timer: Frame,
	TimerFill: Frame,
	States: Frame,
	Chips: { [string]: Chip },
	Edge: UIStroke,
	Glow: UIStroke,
	Chunk: Frame,
	LastHp: number,
	NextStates: number,
	Model: Model,
	Conns: { RBXScriptConnection },
	Stunned: boolean,
	LastSecond: number?,
}

local current: Plate? = nil
local enabled = true -- segue a tela de luta (menus com cursor escondem a HUD de jogo)

local function screenScale(): number
	local camera = workspace.CurrentCamera
	local y = if camera then camera.ViewportSize.Y else 800
	return math.clamp(y / 820, 0.86, 1.08)
end

local function build(model: Model): Plate
	local _, ext = model:GetBoundingBox()
	local gui = Instance.new("BillboardGui")
	gui.Name = "EnemyPlate"
	gui.Size = UDim2.fromOffset(WIDTH, HEIGHT)
	-- Âncora embaixo: a placa cresce para cima, sem cobrir o bicho.
	gui.SizeOffset = Vector2.new(0, 0.5)
	gui.StudsOffsetWorldSpace = Vector3.new(0, ext.Y * 0.5 + 1.2, 0)
	gui.ClipsDescendants = false
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 260
	gui.ResetOnSpawn = false
	gui.Adornee = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")
	-- Duas camadas: Fit acompanha o tamanho da tela; Body leva os pops e tremidas.
	local holder = Build.new("Frame", {
		Name = "Fit", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(WIDTH, HEIGHT), BackgroundTransparency = 1, Parent = gui,
	})
	local fit = Build.new("UIScale", { Scale = screenScale(), Parent = holder })
	gui.Size = UDim2.fromOffset(WIDTH * fit.Scale, HEIGHT * fit.Scale)
	local body = Build.new("Frame", {
		Name = "Body", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = holder,
	})
	local scale = Build.new("UIScale", { Scale = 0, Parent = body })

	local panel = Art.frame("Panel", {
		Name = "Skin", Size = UDim2.new(1, 0, 0, 72), ImageColor3 = Color3.fromRGB(255, 170, 160),
		ZIndex = 0, Parent = body,
	}, 0.17)
	local edge = Build.stroke(Theme.Gold, 2, 1)
	edge.Parent = panel
	Build.corner(UDim.new(0, 12)).Parent = panel
	local glow = Build.stroke(Theme.Gold, 6, 1)
	Build.new("Frame", {
		Name = "Aura", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = panel,
	}, { Build.corner(UDim.new(0, 12)), glow })

	-- Linha do nome: elemento + nome (estrelas, nível) + relógio da luta.
	local element = ElementBadge.new(body, 22, { Position = UDim2.fromOffset(12, 7), ZIndex = 3 })
	local name = Build.text({
		Name = "Name", Position = UDim2.fromOffset(39, 5), Size = UDim2.new(1, -99, 0, 26),
		TextXAlignment = Enum.TextXAlignment.Left, Text = "", MaxTextSize = 19, RichText = true,
		TextStrokeTransparency = 0.15, Parent = body,
	})
	local clock = Build.text({
		Name = "Clock", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 8),
		Size = UDim2.fromOffset(44, 20), BackgroundTransparency = 0.15, BackgroundColor3 = Theme.BgDark,
		Text = "", MaxTextSize = 16, Parent = body,
	})
	Build.corner(UDim.new(0, 6)).Parent = clock

	-- Barra de vida: moldura escura, rastro claro que desce devagar e marca dourada de domar.
	Art.frame("BarFrame", {
		Position = UDim2.fromOffset(8, 30), Size = UDim2.new(1, -16, 0, 29), ZIndex = 1, Parent = body,
	}, 0.22)
	local back = Build.new("Frame", {
		Name = "Bar", Position = UDim2.fromOffset(14, 35), Size = UDim2.new(1, -28, 0, 19), ZIndex = 2,
		BackgroundColor3 = Color3.fromRGB(14, 10, 20), Parent = body,
	}, { Build.corner(UDim.new(1, 0)), Build.stroke(Color3.fromRGB(0, 0, 0), 2) })
	local ghost = Build.new("Frame", {
		Name = "Ghost", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(255, 240, 220),
		BackgroundTransparency = 0.25, ZIndex = 2, Parent = back,
	}, { Build.corner(UDim.new(1, 0)) })
	local chunk = Build.new("Frame", {
		Name = "Damage", BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1,
		BorderSizePixel = 0, ZIndex = 3, Parent = back,
	}, { Build.corner(UDim.new(0, 4)) })
	local gradient = Build.gradient(BAR_TOP, BAR_BOTTOM)
	local fill = Build.new("Frame", {
		Name = "Fill", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), ZIndex = 4, Parent = back,
	}, { Build.corner(UDim.new(1, 0)), gradient })
	local dummy = model:GetAttribute("Dummy") == true
	Build.new("Frame", {
		Name = "StunMark", AnchorPoint = Vector2.new(0.5, 0.5), Visible = not dummy,
		Position = UDim2.fromScale(Config.Combat.stunThreshold(model:GetAttribute("Rarity") :: string?), 0.5), Size = UDim2.new(0, 3, 1, 8),
		BackgroundColor3 = Theme.Gold, BorderSizePixel = 0, ZIndex = 5, Parent = back,
	}, { Build.stroke(Color3.fromRGB(70, 45, 10), 1) })
	local hp = Build.text({
		Name = "Hp", Size = UDim2.fromScale(1, 1), Text = "", MaxTextSize = 16, ZIndex = 6,
		TextStrokeTransparency = 0.1, Parent = back,
	})

	-- Tempo da luta: linha fina embaixo da barra.
	local timer = Build.new("Frame", {
		Name = "Timer", Position = UDim2.new(0, 18, 0, 60), Size = UDim2.new(1, -36, 0, 4),
		BackgroundColor3 = Color3.fromRGB(14, 10, 20), Parent = body,
	}, { Build.corner(UDim.new(1, 0)) })
	local timerFill = Build.new("Frame", {
		Size = UDim2.fromScale(1, 1), BackgroundColor3 = Theme.Gold, Parent = timer,
	}, { Build.corner(UDim.new(1, 0)) })

	-- Estados elementais ativos (Queimando, Molhado...).
	local states = Build.new("Frame", {
		Name = "States", Position = UDim2.fromOffset(0, 76), Size = UDim2.new(1, 0, 0, 22),
		BackgroundTransparency = 1, Parent = body,
	}, { Build.list(Enum.FillDirection.Horizontal, 4, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center) })

	gui.Enabled = enabled
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return {
		Gui = gui, Scale = scale, Fit = fit, Body = body, Bar = back, Name = name, Element = element, Clock = clock,
		Fill = fill, Ghost = ghost, Gradient = gradient, Hp = hp, Timer = timer, TimerFill = timerFill,
		States = states, Chips = {}, Edge = edge, Glow = glow, Chunk = chunk, LastHp = 1, NextStates = 0, Model = model, Conns = {}, Stunned = false,
	}
end

local function refreshStun(p: Plate)
	local model = p.Model
	local stunned = model:GetAttribute("Stunned") == true and not model:GetAttribute("Dummy")
	p.Gradient.Color = if stunned then ColorSequence.new(Color3.fromRGB(255, 235, 130), Theme.Gold)
		else ColorSequence.new(BAR_TOP, BAR_BOTTOM)
	if stunned and not p.Stunned then
		-- Ponto de domar: a placa inteira estoura dourada.
		Build.pop(p.Name, 0.3)
		Build.flash(p.Bar, Theme.Gold, 0.45)
	end
	p.Edge.Enabled = stunned
	p.Glow.Enabled = stunned
	p.Stunned = stunned
end

local function refreshHp(p: Plate, animate: boolean)
	local model = p.Model
	local hp = (model:GetAttribute("HP") :: number?) or 0
	local max = math.max((model:GetAttribute("MaxHP") :: number?) or 1, 1)
	local frac = math.clamp(hp / max, 0, 1)
	p.Hp.Text = `{math.ceil(hp)} / {math.ceil(max)}`
	p.Fill.Size = UDim2.fromScale(frac, 1)
	local hit = animate and frac < p.LastHp
	-- Só o trecho perdido acende. O rastro espera o clarão antes de descer.
	if hit then
		p.Chunk.Position = UDim2.fromScale(frac, 0)
		p.Chunk.Size = UDim2.fromScale(p.LastHp - frac, 1)
		p.Chunk.BackgroundTransparency = 0
		TweenService:Create(p.Chunk, TweenInfo.new(0.18), { BackgroundTransparency = 1 }):Play()
	else
		p.Chunk.BackgroundTransparency = 1
	end
	p.LastHp = frac
	local info = TweenInfo.new(if hit then 0.48 else 0, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, if hit then 0.14 else 0)
	TweenService:Create(p.Ghost, info, { Size = UDim2.fromScale(frac, 1) }):Play()
	if hit then
		-- Golpe: a placa dá um tranco e a barra pisca branco.
		p.Scale.Scale = 1.07
		TweenService:Create(p.Scale, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		Build.shake(p.Body, 3)
	end
end

local function refreshStates(p: Plate)
	local now = workspace:GetServerTimeNow()
	for i, def in STATES do
		local v = (p.Model:GetAttribute(def.Attr) :: number?) or 0
		local poison = def.Attr == "StPoison"
		local chip = p.Chips[def.Attr]
		if v <= (if poison then 0 else now) then
			if chip and not chip.Exit then
				chip.Exit = now + 0.16
				TweenService:Create(chip.Scale, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 0 }):Play()
			elseif chip and chip.Exit and now >= chip.Exit then
				chip.Frame:Destroy()
				p.Chips[def.Attr] = nil
			end
			continue
		end
		if not chip then
			local frame = if def.Effect then ClassBadge.effectChip(p.States, def.Effect, 22, Locale.t(def.Key), { LayoutOrder = i })
				else ElementBadge.chip(p.States, def.Element :: string, 22, Locale.t(def.Key), { LayoutOrder = i })
			if not frame then continue end
			frame.Name = def.Attr
			local label = frame:FindFirstChild("Label") :: TextLabel
			local strip = Build.new("Frame", {
				Name = "Remaining", Position = UDim2.new(0, 0, 1, -3), Size = UDim2.new(1, 0, 0, 2),
				BackgroundColor3 = Theme.Text, BorderSizePixel = 0, Visible = not poison, Parent = label,
			}, { Build.corner(UDim.new(1, 0)) })
			chip = { Frame = frame, Scale = Build.scaleOf(frame), Strip = strip, Expires = 0, Duration = 1, Exit = nil }
			p.Chips[def.Attr] = chip
		end
		if chip.Expires == 0 or chip.Exit then
			chip.Exit = nil
			chip.Scale.Scale = 0.2
			TweenService:Create(chip.Scale, TweenInfo.new(0.24, Enum.EasingStyle.Back), { Scale = 1 }):Play()
		end
		if chip.Expires ~= v then
			if poison then
				local label = chip.Frame:FindFirstChild("Label") :: TextLabel
				label.Text = `{Locale.t(def.Key)} x{v}`
			else
				-- Cada renovação começa cheia, inclusive ao entrar numa luta em andamento.
				chip.Duration = v - now
			end
			chip.Expires = v
		end
		if not poison then
			chip.Strip.Size = UDim2.new(math.clamp((v - now) / chip.Duration, 0, 1), 0, 0, 2)
		end
	end
end

-- Liga a placa ao selvagem da luta. nameText/nameColor vêm prontos do BattleController.
function EnemyPlate.bind(model: Model?, nameText: string?, nameColor: Color3?)
	local old = current
	if old and old.Model == model then
		if nameText then old.Name.Text = nameText end
		if nameColor then old.Name.TextColor3 = nameColor end
		return
	end
	EnemyPlate.unbind()
	if not model then return end
	local p = build(model)
	current = p
	model:SetAttribute("HasEnemyPlate", true)
	p.Name.Text = nameText or ""
	p.Name.TextColor3 = nameColor or Theme.Text
	ElementBadge.set(p.Element, model:GetAttribute("Element") :: string?)
	refreshHp(p, false)
	refreshStun(p)
	refreshStates(p)
	p.Scale.Scale = 0.2
	TweenService:Create(p.Scale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	table.insert(p.Conns, model:GetAttributeChangedSignal("HP"):Connect(function()
		refreshHp(p, true)
	end))
	table.insert(p.Conns, model:GetAttributeChangedSignal("Stunned"):Connect(function()
		refreshStun(p)
	end))
	table.insert(p.Conns, model:GetAttributeChangedSignal("MaxHP"):Connect(function()
		refreshHp(p, false)
	end))
	-- Elemento pode mudar no meio da luta (boneco de treino): troca o ícone com um pop.
	table.insert(p.Conns, model:GetAttributeChangedSignal("Element"):Connect(function()
		ElementBadge.set(p.Element, model:GetAttribute("Element") :: string?)
		Build.pop(p.Element, 0.35)
	end))
	for _, def in STATES do
		table.insert(p.Conns, model:GetAttributeChangedSignal(def.Attr):Connect(function()
			refreshStates(p)
		end))
	end
	table.insert(p.Conns, model.AncestryChanged:Connect(function()
		if not model:IsDescendantOf(workspace) and current == p then
			EnemyPlate.unbind()
		end
	end))
end

function EnemyPlate.unbind()
	local p = current
	if not p then return end
	current = nil
	for _, c in p.Conns do c:Disconnect() end
	p.Model:SetAttribute("HasEnemyPlate", nil)
	local gui = p.Gui
	local out = TweenService:Create(p.Scale, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 0 })
	out.Completed:Once(function() gui:Destroy() end)
	out:Play()
end

function EnemyPlate.setEnabled(on: boolean)
	enabled = on
	if current then
		current.Gui.Enabled = on
	end
end

-- A cada quadro da luta: relógio, linha do tempo e estados que expiraram.
-- left = segundos que faltam; total = duração da luta; training = boneco (sem relógio).
function EnemyPlate.tick(left: number, total: number, training: boolean)
	local p = current
	if not p then return end
	local s = screenScale()
	if p.Fit.Scale ~= s then
		p.Fit.Scale = s
		p.Gui.Size = UDim2.fromOffset(WIDTH * s, HEIGHT * s)
	end
	-- Na tela baixa, aproveita o espaço das etiquetas vazias. Se o topo
	-- ainda for cortado, desloca até a margem sem perder o vínculo com o alvo.
	local camera = workspace.CurrentCamera
	local base = p.Gui.Adornee
	if camera and base and base:IsA("BasePart") then
		local anchor = camera:WorldToViewportPoint(base.Position + p.Gui.StudsOffsetWorldSpace)
		local spare = if camera.ViewportSize.Y < 540 and not next(p.Chips) then 22 * s else 0
		local shift = math.clamp(HEIGHT * s + 8 - anchor.Y, spare, 34 * s)
		p.Gui.SizeOffset = Vector2.new(0, 0.5 - shift / (HEIGHT * s))
	end
	p.Clock.Visible = not training
	p.Timer.Visible = not training
	if not training then
		local urgent = left < 10
		p.Clock.Text = string.format("%ds", math.ceil(left))
		p.Clock.TextColor3 = if urgent then Theme.Bad else Theme.Text
		p.TimerFill.Size = UDim2.fromScale(math.clamp(left / math.max(total, 1), 0, 1), 1)
		p.TimerFill.BackgroundColor3 = if urgent then Theme.Bad else Theme.Gold
		local second = math.ceil(left)
		if urgent and second ~= p.LastSecond then
			p.LastSecond = second
			Build.pop(p.Clock, 0.25)
		end
	end
	local now = os.clock()
	if p.Stunned then
		local wave = 0.5 + 0.5 * math.sin(now * 6)
		p.Edge.Transparency = 0.04 + 0.21 * wave
		p.Glow.Transparency = 0.58 + 0.27 * wave
		p.Glow.Thickness = 6 + 3 * (1 - wave)
	end
	if now >= p.NextStates then
		p.NextStates = now + 0.05
		refreshStates(p)
	end
end

return EnemyPlate
