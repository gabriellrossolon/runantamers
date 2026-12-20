--!strict
-- Aviso de vantagem elemental sobre quem apanhou (só cliente, não mexe em nada do servidor).
--   Forte: [ícone de quem bate] ›› [ícone de quem apanha]. O ícone do atacante entra e o do alvo
--          estremece. Embaixo, "SUPER EFETIVO!" com brilho passando. Explosão na cor do atacante.
--   Fraco: o ícone do atacante bate e volta. "Pouco efetivo…" em cinza, murchando para baixo.
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Locale = require(Shared.Locale)
local Badge = require(script.Parent.Parent.UI.ElementBadge)
local Glyph = require(script.Parent.Parent.UI.SkillGlyph)
local Juice = require(script.Parent.Juice)
local Audio = require(script.Parent.Audio)

local ElementFx = {}

local WHITE = Color3.new(1, 1, 1)
local ORANGE = Color3.fromRGB(255, 140, 40)
local GOLDEN = Color3.fromRGB(255, 222, 90)
local SLATE = Color3.fromRGB(150, 158, 178)
local SLATE_LIGHT = Color3.fromRGB(205, 210, 225)

local function tween(inst: Instance, time: number, props: { [string]: any }, style: Enum.EasingStyle?, dir: Enum.EasingDirection?): Tween
	local t = TweenService:Create(inst, TweenInfo.new(time, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	t:Play()
	return t
end

local function scaleOf(gui: GuiObject, start: number): UIScale
	local s = Instance.new("UIScale")
	s.Scale = start
	s.Parent = gui
	return s
end

-- Ícone num "suporte" com UIScale próprio, para pular/estremecer sem mexer na posição do layout.
local function seat(parent: Instance, elementId: string?, size: number, x: number, z: number): (Frame, UIScale)
	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.new(0.5, x, 0, 30)
	holder.Size = UDim2.fromOffset(size, size)
	holder.ZIndex = z
	holder.Parent = parent
	local badge = Badge.new(holder, size, { ZIndex = z })
	Badge.set(badge, elementId)
	return holder, scaleOf(holder, 1)
end

local function label(parent: Instance, text: string, strong: boolean): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = "Verdict"
	l.BackgroundTransparency = 1
	l.AnchorPoint = Vector2.new(0.5, 0)
	l.Position = UDim2.new(0.5, 0, 0, 58)
	l.Size = UDim2.new(1, 0, 0, if strong then 42 else 32)
	l.Font = Enum.Font.FredokaOne
	l.TextScaled = true
	l.Text = text
	l.TextColor3 = WHITE
	l.ZIndex = 8
	l.Parent = parent
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = if strong then 3.5 else 2.5
	stroke.Color = if strong then Color3.fromRGB(90, 30, 10) else Color3.fromRGB(30, 34, 48)
	stroke.Parent = l
	local g = Instance.new("UIGradient")
	g.Rotation = 20
	if strong then
		-- Laranja -> ouro, com uma faixa branca que atravessa o texto (brilho).
		g.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, ORANGE), ColorSequenceKeypoint.new(0.42, GOLDEN),
			ColorSequenceKeypoint.new(0.5, WHITE), ColorSequenceKeypoint.new(0.58, GOLDEN),
			ColorSequenceKeypoint.new(1, ORANGE),
		})
		g.Offset = Vector2.new(-1, 0)
	else
		g.Color = ColorSequence.new(SLATE_LIGHT, SLATE)
	end
	g.Parent = l
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = if strong then 40 else 28
	limit.Parent = l
	return l
end

-- Setas entre os dois ícones: ›› laranja (forte) ou cinza (fraco).
local function chevrons(parent: Instance, strong: boolean): Frame
	local c = Instance.new("Frame")
	c.Name = "Chevrons"
	c.BackgroundTransparency = 1
	c.AnchorPoint = Vector2.new(0.5, 0.5)
	c.Position = UDim2.new(0.5, 0, 0, 30)
	c.Size = UDim2.fromOffset(40, 40)
	c.Rotation = 90
	c.ZIndex = 7
	c.Parent = parent
	scaleOf(c, 0.62)
	Glyph.set(c, "Up", {
		Color = if strong then GOLDEN else SLATE, Thickness = 5, Round = true,
		Outline = if strong then Color3.fromRGB(110, 40, 10) else Color3.fromRGB(30, 34, 48), OutlineWidth = 3.4, ZIndex = 7,
	})
	return c
end

-- Some com tudo junto. (CanvasGroup não desenha dentro de BillboardGui, então o fade é peça por peça.)
local function fadeOut(root: Instance, time: number)
	for _, d in root:GetDescendants() do
		if d:IsA("TextLabel") then
			tween(d, time, { TextTransparency = 1, TextStrokeTransparency = 1 })
		elseif d:IsA("ImageLabel") then
			tween(d, time, { ImageTransparency = 1 })
		elseif d:IsA("UIStroke") then
			tween(d, time, { Transparency = 1 })
		end
		if d:IsA("GuiObject") and d.BackgroundTransparency < 1 then
			tween(d, time, { BackgroundTransparency = 1 })
		end
	end
end

local lastCue: { [string]: number } = {}

-- relation: "Strong"/"Weak" (outros valores não mostram nada). key: limita a um aviso a cada 1,4 s.
function ElementFx.cue(key: string, position: Vector3, relation: string?, attacker: string?, defender: string?, mine: boolean)
	if relation ~= "Strong" and relation ~= "Weak" then
		return
	end
	local now = os.clock()
	if now - (lastCue[key] or 0) < 1.4 then
		return
	end
	lastCue[key] = now
	local strong = relation == "Strong"

	local anchor = Instance.new("Attachment")
	anchor.WorldPosition = position
	anchor.Parent = workspace.Terrain
	Debris:AddItem(anchor, 2)
	local bb = Instance.new("BillboardGui")
	bb.Name = "ElementCue"
	bb.Size = UDim2.fromOffset(300, 110)
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	bb.MaxDistance = 140
	bb.Adornee = anchor
	bb.Parent = anchor
	local group = Instance.new("Frame")
	group.Name = "Group"
	group.BackgroundTransparency = 1
	group.Size = UDim2.fromScale(1, 1)
	group.Parent = bb
	local pop = scaleOf(group, 0.25)

	local attSize, defSize = if strong then 46 else 36, if strong then 38 else 34
	local att, attScale = seat(group, attacker, attSize, if strong then -44 else -36, 4)
	local def, defScale = seat(group, defender, defSize, if strong then 44 else 36, 4)
	local arrows = chevrons(group, strong)
	local verdict = label(group, Locale.t(if strong then "el.strong" else "el.weak"), strong)
	local atkColor = attacker and Config.Elements.ById[attacker] and Config.Elements.ById[attacker].Color or ORANGE

	if strong then
		-- Entrada: tudo estoura, o atacante avança da esquerda e o alvo estremece ao receber.
		tween(pop, 0.16, { Scale = 1.18 }, Enum.EasingStyle.Back).Completed:Once(function()
			tween(pop, 0.22, { Scale = 1 }, Enum.EasingStyle.Sine)
		end)
		att.Position -= UDim2.fromOffset(34, 0)
		tween(att, 0.2, { Position = att.Position + UDim2.fromOffset(34, 0) }, Enum.EasingStyle.Back)
		task.delay(0.17, function()
			if not def.Parent then
				return
			end
			defScale.Scale = 1.3
			tween(defScale, 0.35, { Scale = 1 }, Enum.EasingStyle.Elastic)
			for i, r in { -16, 12, -7, 0 } do
				task.delay((i - 1) * 0.05, function()
					if def.Parent then
						tween(def, 0.05, { Rotation = r })
					end
				end)
			end
			attScale.Scale = 1.12
			tween(attScale, 0.25, { Scale = 1 })
		end)
		local g = verdict:FindFirstChildOfClass("UIGradient") :: UIGradient
		task.delay(0.12, function()
			if g.Parent then
				tween(g, 0.55, { Offset = Vector2.new(1, 0) }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
			end
		end)
		tween(arrows, 0.5, { Position = arrows.Position + UDim2.fromOffset(4, 0) }, Enum.EasingStyle.Sine)
		tween(bb, 1.3, { StudsOffsetWorldSpace = Vector3.new(0, 2.4, 0) }, Enum.EasingStyle.Quart)
		task.delay(0.95, function()
			if group.Parent then
				fadeOut(group, 0.35)
				tween(pop, 0.35, { Scale = 1.15 })
			end
		end)
		-- No mundo: estrelas e onda na cor do elemento de quem bateu.
		Juice.burst(position, atkColor, 10, "star", 0.9)
		Juice.burst(position, GOLDEN, 6, "spark", 0.7)
		Juice.shockwave(position, atkColor, 5)
		if mine then
			Audio.play("Sparkle", { volume = 0.55, pitch = 1.35 })
			Audio.play("Hit", { volume = 0.3, pitch = 0.62 })
			Juice.shake(0.06)
		end
	else
		-- O atacante bate no alvo e volta sem força. O texto murcha e cai.
		tween(pop, 0.14, { Scale = 0.95 }, Enum.EasingStyle.Back)
		local rest = att.Position
		tween(att, 0.12, { Position = rest + UDim2.fromOffset(16, 0) }).Completed:Once(function()
			if att.Parent then
				tween(att, 0.3, { Position = rest - UDim2.fromOffset(6, 0), Rotation = -12 }, Enum.EasingStyle.Back)
				defScale.Scale = 1.06
				tween(defScale, 0.2, { Scale = 1 })
			end
		end)
		task.delay(0.35, function()
			if verdict.Parent then
				tween(verdict, 0.5, { Rotation = -5, Position = verdict.Position + UDim2.fromOffset(0, 6) }, Enum.EasingStyle.Sine)
			end
		end)
		tween(bb, 1.1, { StudsOffsetWorldSpace = Vector3.new(0, -0.5, 0) }, Enum.EasingStyle.Sine)
		task.delay(0.75, function()
			if group.Parent then
				fadeOut(group, 0.35)
			end
		end)
		Juice.burst(position, SLATE, 5, "smoke", 0.45)
		if mine then
			Audio.play("DodgeLand", { volume = 0.4, pitch = 1.25 })
		end
	end
end

return ElementFx
