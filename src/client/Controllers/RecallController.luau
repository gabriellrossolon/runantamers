--!strict
-- Retorno à cidade (RecallService, Config.Recall). Botão no menu do HUD (tecla H, L3 no controle) e o
-- visual de TODOS os jogadores, lido dos atributos RecallState / RecallAt (hora do servidor):
--   Channel: círculo rúnico abre e gira no chão, fiapos de essência sobem, o corpo brilha e vira essência
--            dos pés para cima. Só o dono vê a barra de canalização e o leve zoom.
--   Ascend:  o resto do corpo se desfaz num clarão e uma esfera de essência dispara para o céu com rastro.
--            (A tela escurece no PortalController, que leva o corpo para a praça.)
--   Arrive:  a esfera desce do céu no círculo da praça, impacto, e o corpo se refaz dos pés para cima.
-- Cancelou na canalização: o círculo murcha, o corpo volta e o dono vê o aviso.
-- Só visual e intenção; quem decide é o servidor.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Locale = require(Shared.Locale)
local Commands = require(script.Parent.Parent.Lib.Commands)
local Audio = require(script.Parent.Parent.Lib.Audio)
local Juice = require(script.Parent.Parent.Lib.Juice)
local Build = require(script.Parent.Parent.UI.Build)
local Theme = require(script.Parent.Parent.UI.Theme)
local Art = require(script.Parent.Parent.UI.Art)
local HudController = require(script.Parent.HudController)
local NotifyController = require(script.Parent.NotifyController)
local PortalController = require(script.Parent.PortalController)

local Cfg = Config.Recall
local ESSENCE = Cfg.Color
local GLOW = Cfg.Glow
local WHITE = Color3.new(1, 1, 1)
local CIRCLE = 7.5 -- diâmetro do círculo rúnico (studs)
local SKY = 150 -- quanto a esfera sobe antes de sumir

local RecallController = {}
local localPlayer = Players.LocalPlayer

-- Peça que some/volta e o que precisa apagar junto (luz da lanterna, partículas, plaquinhas).
type Piece = { Item: Instance, Rel: number }
type Fx = {
	Player: Player,
	Phase: string, -- "Channel" | "Ascend" | "Arrive" | "Cancel" | "Restore"
	Start: number, -- hora (servidor) em que a fase começou
	Character: Model?,
	Pieces: { Piece },
	Switches: { [Instance]: boolean },
	Ground: Vector3,
	Height: number,
	Folder: Folder,
	Circle: BasePart?,
	Runes: Decal?,
	Ring: Decal?,
	Motes: ParticleEmitter?,
	Glow: Highlight?,
	Light: PointLight?,
	Orb: BasePart?,
	OrbLight: PointLight?,
	Sparks: ParticleEmitter?,
	Level: number, -- 0..1.15: até onde (fração da altura) o corpo virou essência
	Fired: { [string]: boolean },
	Waiting: boolean, -- Arrive: esperando a tela abrir (dono) ou o RecallAt (outros)
}
local fxs: { [Player]: Fx } = {}

local button: ImageButton? = nil
local buttonRing: ImageLabel? = nil
local bar: Frame? = nil
local barFill: ImageLabel? = nil
local barTime: TextLabel? = nil
local barTitle: TextLabel? = nil
local asked = false -- já pedi para cancelar nesta canalização (andou)
local revealGround: Vector3? = nil -- a tela abriu na praça antes do estado "Arrive" chegar
local lastPress = 0

local function now(): number
	return workspace:GetServerTimeNow()
end

local function mine(fx: Fx): boolean
	return fx.Player == localPlayer
end

local function rootOf(character: Model?): BasePart?
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.RespectCanCollide = true

local function groundUnder(character: Model?): (Vector3, number)
	local root = rootOf(character)
	if not character or not root then return Vector3.zero, 5 end
	params.FilterDescendantsInstances = { character, Juice.folder() }
	local hit = workspace:Raycast(root.Position, -Vector3.yAxis * 14, params)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local drop = root.Size.Y / 2 + (if humanoid then humanoid.HipHeight else 2)
	local ground = if hit then hit.Position else root.Position - Vector3.yAxis * drop
	local size = character:GetExtentsSize()
	return ground, math.max(size.Y, 3)
end

local function ease01(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- Peças do corpo com a altura relativa (0 = pés, 1 = topo da cabeça).
local function collect(fx: Fx)
	fx.Pieces = {}
	local character = fx.Character
	if not character then return end
	for _, d in character:GetDescendants() do
		if (d:IsA("BasePart") and d.Transparency < 1) or d:IsA("Decal") then
			local pos = if d:IsA("BasePart") then d.Position elseif d.Parent and d.Parent:IsA("BasePart") then d.Parent.Position else nil
			if pos then
				table.insert(fx.Pieces, { Item = d, Rel = math.clamp((pos.Y - fx.Ground.Y) / fx.Height, 0, 1) })
			end
		end
	end
end

-- Corpo: reform=false → abaixo de "level" vira essência (some); reform=true → abaixo de "level" já voltou.
local function applyBody(fx: Fx, level: number, reform: boolean)
	fx.Level = level
	for _, p in fx.Pieces do
		local item = p.Item :: any
		if item.Parent then
			local v = if reform then math.clamp((p.Rel - level) * 6, 0, 1) else math.clamp((level - p.Rel) * 6, 0, 1)
			item.LocalTransparencyModifier = v
		end
	end
end

-- Luzes, partículas e plaquinhas do personagem apagam quando o corpo some por inteiro.
local function setExtras(fx: Fx, on: boolean)
	local character = fx.Character
	if not character then return end
	if not on then
		for _, d in character:GetDescendants() do
			if (d:IsA("Light") or d:IsA("ParticleEmitter") or d:IsA("Beam") or d:IsA("Trail") or d:IsA("BillboardGui"))
				and fx.Switches[d] == nil then
				fx.Switches[d] = (d :: any).Enabled
				;(d :: any).Enabled = false
			end
		end
	else
		for d, was in fx.Switches do
			if d.Parent then (d :: any).Enabled = was end
		end
		fx.Switches = {}
	end
end

local function part(fx: Fx, name: string, size: Vector3): BasePart
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Transparency = 1
	p.Size = size
	p.Parent = fx.Folder
	return p
end

local function decal(target: BasePart, texture: string, color: Color3, transparency: number): Decal
	local d = Instance.new("Decal")
	d.Texture = texture
	d.Face = Enum.NormalId.Top
	d.Color3 = color
	d.Transparency = transparency
	d.Parent = target
	return d
end

-- Círculo rúnico no chão (dois desenhos girando em sentidos opostos) + fiapos subindo da borda.
local function buildCircle(fx: Fx)
	local circle = part(fx, "RecallCircle", Vector3.new(0.1, 0.05, 0.1))
	circle.CFrame = CFrame.new(fx.Ground + Vector3.yAxis * 0.06)
	fx.Circle = circle
	fx.Runes = decal(circle, Juice.PFX.ritual, ESSENCE, 1)
	fx.Ring = decal(circle, Juice.PFX.ring, GLOW, 1)
	local light = Instance.new("PointLight")
	light.Color = ESSENCE
	light.Range = 14
	light.Brightness = 0
	light.Shadows = false
	light.Parent = circle
	fx.Light = light
	local motes = Instance.new("ParticleEmitter")
	motes.Texture = Juice.PFX.sparkle
	motes.Color = ColorSequence.new(WHITE, ESSENCE)
	motes.LightEmission = 1
	motes.LightInfluence = 0
	motes.Shape = Enum.ParticleEmitterShape.Disc
	motes.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	motes.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	motes.EmissionDirection = Enum.NormalId.Top
	motes.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(0.4, 0.5), NumberSequenceKeypoint.new(1, 0) })
	motes.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(0.2, 0.05), NumberSequenceKeypoint.new(1, 1) })
	motes.Lifetime = NumberRange.new(1.1, 1.8)
	motes.Speed = NumberRange.new(2.5, 5)
	motes.Acceleration = Vector3.yAxis * 2
	motes.SpreadAngle = Vector2.new(8, 8)
	motes.RotSpeed = NumberRange.new(-90, 90)
	motes.Rate = 0
	motes.Parent = circle
	fx.Motes = motes
	local glow = Instance.new("Highlight")
	glow.DepthMode = Enum.HighlightDepthMode.Occluded
	glow.FillColor = ESSENCE
	glow.OutlineColor = GLOW
	glow.FillTransparency = 1
	glow.OutlineTransparency = 1
	glow.Adornee = fx.Character
	glow.Parent = fx.Folder
	fx.Glow = glow
end

local function buildOrb(fx: Fx, at: Vector3)
	local orb = part(fx, "RecallOrb", Vector3.one * 1.6)
	orb.Shape = Enum.PartType.Ball
	orb.Material = Enum.Material.Neon
	orb.Color = GLOW
	orb.Transparency = 0.05
	orb.CFrame = CFrame.new(at)
	local light = Instance.new("PointLight")
	light.Color = ESSENCE
	light.Range = 18
	light.Brightness = 4
	light.Shadows = false
	light.Parent = orb
	fx.OrbLight = light
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0.6, 0, 0)
	a0.Parent = orb
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(-0.6, 0, 0)
	a1.Parent = orb
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = a0, a1
	trail.Color = ColorSequence.new(WHITE, ESSENCE)
	trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.05), NumberSequenceKeypoint.new(1, 1) })
	trail.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0) })
	trail.Lifetime = 0.45
	trail.LightEmission = 1
	trail.FaceCamera = true
	trail.Parent = orb
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = Juice.PFX.sparkle
	sparks.Color = ColorSequence.new(WHITE, ESSENCE)
	sparks.LightEmission = 1
	sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 0) })
	sparks.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	sparks.Lifetime = NumberRange.new(0.4, 0.8)
	sparks.Speed = NumberRange.new(0.5, 2)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Rate = 60
	sparks.Parent = orb
	fx.Sparks = sparks
	fx.Orb = orb
end

local function clearOrb(fx: Fx)
	if fx.Orb then fx.Orb:Destroy() end
	fx.Orb, fx.OrbLight, fx.Sparks = nil, nil, nil
end

local function sound(fx: Fx, name: string, opts: { pitch: number?, volume: number? }?)
	if mine(fx) then
		Audio.play(name, opts)
	else
		local o = { pitch = opts and opts.pitch, volume = (opts and opts.volume or 1) * 0.7 }
		Audio.playAt(name, fx.Ground + Vector3.yAxis * 2, o)
	end
end

-- Barra de canalização (só do dono) --------------------------------------------------------------
local function showBar(on: boolean, success: boolean?)
	local b = bar
	if not b then return end
	local scale = Build.scaleOf(b)
	if on then
		b.Visible = true
		scale.Scale = 0.6
		TweenService:Create(scale, Theme.Ease.Pop, { Scale = 1 }):Play()
		return
	end
	if not b.Visible then return end
	if success then
		Build.flash(b, GLOW, 0.3)
		TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Scale = 0 }):Play()
	else
		Build.shake(b, 6)
		TweenService:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 0.7 }):Play()
	end
	task.delay(0.36, function()
		if b.Visible and scale.Scale < 0.95 then b.Visible = false end
	end)
end

-- Fases -------------------------------------------------------------------------------------------------
local function release(fx: Fx)
	applyBody(fx, 0, false)
	setExtras(fx, true)
	fx.Folder:Destroy()
	fxs[fx.Player] = nil
	if mine(fx) then
		Juice.fovOffset("Recall", nil)
	end
end

local function begin(player: Player, phase: string, start: number): Fx
	local old = fxs[player]
	if old then release(old) end
	local character = player.Character
	local folder = Instance.new("Folder")
	folder.Name = "Recall_" .. player.UserId
	folder.Parent = Juice.folder()
	local ground, height = groundUnder(character)
	local fx: Fx = {
		Player = player, Phase = phase, Start = start, Character = character, Pieces = {}, Switches = {},
		Ground = ground, Height = height, Folder = folder, Level = 0, Fired = {}, Waiting = false,
	}
	collect(fx)
	fxs[player] = fx
	return fx
end

local function startChannel(player: Player, start: number)
	local fx = begin(player, "Channel", start)
	buildCircle(fx)
	sound(fx, "EggShimmer", { pitch = 0.82, volume = 0.75 })
	sound(fx, "CaptureStart", { pitch = 1.25, volume = 0.5 })
	if mine(fx) then
		asked = false
		showBar(true)
		if button then Build.pop(button, 0.25) end
	end
end

local function toAscend(player: Player, start: number)
	local fx = fxs[player]
	if not fx or fx.Phase ~= "Channel" then
		fx = begin(player, "Ascend", start)
		buildCircle(fx)
		fx.Level = 0.55
	end
	fx.Phase, fx.Start, fx.Fired = "Ascend", start, {}
	if mine(fx) then
		showBar(false, true)
	end
end

local function toCancel(fx: Fx)
	fx.Phase, fx.Start = "Cancel", now()
	sound(fx, "Unequip", { pitch = 0.8, volume = 0.8 })
	Juice.burst(fx.Ground + Vector3.yAxis * fx.Height * 0.4, ESSENCE, if mine(fx) then 10 else 5, "dust", 0.8)
	if mine(fx) then
		showBar(false, false)
		NotifyController.show(Locale.t("recall.cancelled"), "error")
	end
end

local land: (Fx, Vector3?) -> ()

local function toArrive(player: Player, start: number)
	local fx = fxs[player]
	if not fx then
		fx = begin(player, "Arrive", start)
	end
	fx.Phase, fx.Start, fx.Fired = "Arrive", start, {}
	fx.Waiting = true
	clearOrb(fx)
	if fx.Circle then fx.Circle:Destroy() end
	fx.Circle, fx.Runes, fx.Ring, fx.Motes, fx.Light = nil, nil, nil, nil, nil
	applyBody(fx, 1.2, false)
	setExtras(fx, false)
	if mine(fx) and revealGround then
		local g = revealGround
		revealGround = nil
		land(fx, g)
	end
end

-- Começa a descida: na praça, com o corpo já lá (o dono só quando a tela abre).
land = function(fx: Fx, ground: Vector3?)
	if not fx.Waiting then return end
	fx.Waiting = false
	fx.Start = now()
	fx.Character = fx.Player.Character
	local g, height = groundUnder(fx.Character)
	fx.Ground, fx.Height = ground or g, height
	collect(fx)
	applyBody(fx, 1.2, false)
	setExtras(fx, false)
	buildCircle(fx)
	buildOrb(fx, fx.Ground + Vector3.yAxis * 70)
	sound(fx, "DodgeWhoosh", { pitch = 0.75, volume = 0.7 })
end

local function stepChannel(fx: Fx, t: number)
	local p = math.clamp(t / Cfg.Channel, 0, 1)
	local open = ease01(t / 0.45)
	if fx.Circle then
		local size = CIRCLE * (0.2 + 0.8 * open) * (1 + 0.04 * math.sin(t * 6))
		fx.Circle.Size = Vector3.new(size, 0.05, size)
		fx.Circle.CFrame = CFrame.new(fx.Ground + Vector3.yAxis * 0.06) * CFrame.Angles(0, t * (0.6 + 1.4 * p), 0)
	end
	if fx.Runes then fx.Runes.Transparency = 1 - open * (0.55 + 0.35 * p) end
	if fx.Ring then fx.Ring.Transparency = 1 - open * 0.5 * p end
	if fx.Motes then fx.Motes.Rate = 6 + 46 * p end
	if fx.Light then fx.Light.Brightness = 0.6 + 2.6 * p end
	if fx.Glow then
		fx.Glow.FillTransparency = 1 - 0.5 * p
		fx.Glow.OutlineTransparency = 1 - (0.4 + 0.5 * p) * open
	end
	applyBody(fx, 0.04 + 0.5 * p ^ 1.35, false)
	if not fx.Fired.rise and t >= Cfg.Channel - 1.7 then
		fx.Fired.rise = true
		sound(fx, "EggRise", { volume = 0.6 })
	end
	if mine(fx) then
		Juice.fovOffset("Recall", -7 * ease01(p))
		if barFill then barFill.Size = UDim2.fromScale(p, 1) end
		if barTime then barTime.Text = string.format("%.1f", math.max(0, Cfg.Channel - t)) end
	end
end

local function stepAscend(fx: Fx, t: number): boolean
	local a = t / Cfg.Ascend
	-- O resto do corpo se desfaz rápido e brilha branco.
	local melt = ease01(t / 0.38)
	applyBody(fx, 0.55 + 0.65 * melt, false)
	if fx.Glow then
		fx.Glow.FillColor = ESSENCE:Lerp(WHITE, melt)
		fx.Glow.FillTransparency = 0.5 - 0.4 * melt
		fx.Glow.OutlineTransparency = 0.1
	end
	if not fx.Fired.burst and t >= 0.3 then
		fx.Fired.burst = true
		setExtras(fx, false)
		if fx.Glow then fx.Glow.Enabled = false end
		local chest = fx.Ground + Vector3.yAxis * fx.Height * 0.55
		buildOrb(fx, chest)
		Juice.burst(chest, ESSENCE, if mine(fx) then 26 else 12, "star", 1.1)
		Juice.shockwave(fx.Ground + Vector3.yAxis * 0.2, ESSENCE, 9)
		Juice.column(fx.Ground, fx.Height, ESSENCE, 2.2)
		sound(fx, "DodgeWhoosh", { pitch = 0.55, volume = 0.9 })
		sound(fx, "Sparkle", { pitch = 1.1, volume = 0.8 })
		if mine(fx) then
			Juice.flash(GLOW, 0.22)
			Juice.fovOffset("Recall", nil)
			Juice.fovPunch(-5, 0.5)
		end
	end
	local orb = fx.Orb
	if orb then
		local k = math.clamp((t - 0.3) / (Cfg.Ascend - 0.3), 0, 1)
		local chest = fx.Ground + Vector3.yAxis * fx.Height * 0.55
		local wobble = Vector3.new(math.sin(t * 9) * 0.4 * (1 - k), 0, math.cos(t * 7) * 0.4 * (1 - k))
		orb.CFrame = CFrame.new(chest + Vector3.yAxis * (SKY * k * k + 1.5 * k) + wobble)
		orb.Size = Vector3.one * (1.6 + 0.6 * math.sin(math.min(k * 4, 1) * math.pi))
	end
	-- O círculo dá um clarão e se apaga.
	if fx.Circle then
		local fade = ease01((t - 0.3) / 0.9)
		local size = CIRCLE * (1 + 0.35 * fade)
		fx.Circle.Size = Vector3.new(size, 0.05, size)
		if fx.Runes then fx.Runes.Transparency = 0.1 + 0.9 * fade end
		if fx.Ring then fx.Ring.Transparency = 0.5 + 0.5 * fade end
		if fx.Motes then fx.Motes.Rate = if t < 0.3 then 90 else 0 end
		if fx.Light then fx.Light.Brightness = 4 * (1 - fade) end
	end
	-- O corpo fica escondido até chegar (Arrive); a esfera some lá em cima.
	if a >= 1.15 and fx.Orb then
		clearOrb(fx)
	end
	return false
end

local function stepArrive(fx: Fx, t: number): boolean
	if fx.Waiting then
		applyBody(fx, 1.2, false)
		-- Outros: descem quando chega a hora marcada. Dono: quando a tela abre (ou, por garantia, um pouco depois).
		if (not mine(fx) and t >= 0) or (mine(fx) and t >= 2.5) then land(fx, nil) end
		return false
	end
	local DROP = 0.42
	local orb = fx.Orb
	local chest = fx.Ground + Vector3.yAxis * fx.Height * 0.55
	if orb then
		local k = math.clamp(t / DROP, 0, 1)
		orb.CFrame = CFrame.new(chest + Vector3.yAxis * 70 * (1 - k * k))
	end
	if not fx.Fired.impact and t >= DROP then
		fx.Fired.impact = true
		clearOrb(fx)
		Juice.shockwave(fx.Ground + Vector3.yAxis * 0.2, ESSENCE, 10)
		Juice.burst(chest, ESSENCE, if mine(fx) then 22 else 10, "star", 1)
		Juice.burst(fx.Ground + Vector3.yAxis * 0.3, GLOW, 8, "dust", 0.7)
		Juice.column(fx.Ground, fx.Height, ESSENCE, 1.8)
		sound(fx, "Sparkle", { pitch = 0.92, volume = 0.8 })
		sound(fx, "DodgeLand", { pitch = 0.8, volume = 0.9 })
		if fx.Glow then
			fx.Glow.Enabled = true
			fx.Glow.FillColor = WHITE
			fx.Glow.FillTransparency = 0.1
			fx.Glow.OutlineTransparency = 0.1
		end
		if mine(fx) then Juice.shake(0.25) end
	end
	local r = math.clamp((t - DROP) / (Cfg.Materialize - DROP), 0, 1)
	if t >= DROP then
		-- Corpo se refaz dos pés para cima; o brilho branco volta à cor normal.
		applyBody(fx, -0.15 + 1.35 * ease01(r), true)
		if r > 0.15 then setExtras(fx, true) end
		if fx.Glow then
			fx.Glow.FillColor = WHITE:Lerp(ESSENCE, r)
			fx.Glow.FillTransparency = 0.1 + 0.9 * r
			fx.Glow.OutlineTransparency = 0.1 + 0.9 * r
		end
		if fx.Circle then
			local size = CIRCLE * (0.5 + 0.8 * ease01(r * 1.6))
			fx.Circle.Size = Vector3.new(size, 0.05, size)
			fx.Circle.CFrame = CFrame.new(fx.Ground + Vector3.yAxis * 0.06) * CFrame.Angles(0, -t * 1.2, 0)
			if fx.Runes then fx.Runes.Transparency = 0.15 + 0.85 * r end
			if fx.Ring then fx.Ring.Transparency = 0.4 + 0.6 * r end
			if fx.Motes then fx.Motes.Rate = if r < 0.5 then 40 else 0 end
			if fx.Light then fx.Light.Brightness = 3 * (1 - r) end
		end
	else
		applyBody(fx, 1.2, false)
	end
	return r >= 1
end

-- Cancelou (ou a viagem falhou): o círculo murcha e o corpo volta.
local function stepCancel(fx: Fx, t: number): boolean
	local k = ease01(t / 0.35)
	applyBody(fx, fx.Level * (1 - k), false)
	if k > 0.2 then setExtras(fx, true) end
	if fx.Circle then
		local size = CIRCLE * (1 - 0.8 * k)
		fx.Circle.Size = Vector3.new(size, 0.05, size)
		if fx.Runes then fx.Runes.Transparency = 0.3 + 0.7 * k end
		if fx.Ring then fx.Ring.Transparency = 0.6 + 0.4 * k end
		if fx.Motes then fx.Motes.Rate = 0 end
		if fx.Light then fx.Light.Brightness = 2 * (1 - k) end
	end
	if fx.Glow then
		fx.Glow.FillTransparency = 0.5 + 0.5 * k
		fx.Glow.OutlineTransparency = 0.3 + 0.7 * k
	end
	clearOrb(fx)
	return k >= 1
end

-- Estado do servidor mudou ---------------------------------------------------------------------------
local function refresh(player: Player)
	local state = player:GetAttribute("RecallState")
	local at = tonumber(player:GetAttribute("RecallAt")) or now()
	local fx = fxs[player]
	if state == "Channel" then
		startChannel(player, at)
	elseif state == "Ascend" then
		toAscend(player, at)
	elseif state == "Arrive" then
		toArrive(player, at)
	elseif fx then
		if fx.Phase == "Channel" then
			toCancel(fx)
		elseif fx.Phase == "Ascend" or (fx.Phase == "Arrive" and fx.Waiting) then
			-- Viagem falhou (o corpo voltou para onde estava) ou o estado sumiu antes da descida.
			fx.Level = 1.2
			fx.Phase, fx.Start = "Cancel", now()
			if mine(fx) then showBar(false, false) end
		end
		-- Arrive já descendo: termina sozinho.
	end
end

local function watch(player: Player)
	player:GetAttributeChangedSignal("RecallState"):Connect(function() refresh(player) end)
	player.CharacterAdded:Connect(function()
		local fx = fxs[player]
		if fx and fx.Phase ~= "Arrive" then release(fx) end
	end)
	if player:GetAttribute("RecallState") ~= nil then refresh(player) end
end

-- Botão / tecla ----------------------------------------------------------------------------------------------
local function blockedReason(): string?
	if localPlayer:GetAttribute("World") == "Hub" then return "recall.inCity" end
	if localPlayer:GetAttribute("BattleTarget") ~= nil then return "recall.noBattle" end
	if localPlayer:GetAttribute("TamerDown") or localPlayer:GetAttribute("PortalTravel")
		or localPlayer:GetAttribute("Cinema") then
		return "recall.notNow"
	end
	return nil
end

function RecallController.toggle()
	local t = os.clock()
	if t - lastPress < 0.25 then return end
	lastPress = t
	local state = localPlayer:GetAttribute("RecallState")
	if state == "Channel" then
		Commands.recall(false)
		return
	end
	if state ~= nil then return end
	local reason = blockedReason()
	if reason then
		Audio.play("Error")
		if button then Build.shake(button) end
		NotifyController.show(Locale.t(reason), "error")
		return
	end
	Commands.recall(true)
end

local function refreshButton()
	local b = button
	if not b then return end
	b.Visible = localPlayer:GetAttribute("World") ~= "Hub"
end

function RecallController.Init()
	local b = HudController.addMenuButton("Recall", "Sparkle", "H", 35, RecallController.toggle)
	b:SetAttribute("TooltipKey", "recall.button")
	button = b
	buttonRing = Build.new("ImageLabel", {
		Name = "ActiveRing", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1.45, 1.45), BackgroundTransparency = 1, Image = Juice.PFX.ring,
		ImageColor3 = ESSENCE, ImageTransparency = 0.1, ZIndex = 2, Visible = false, Parent = b,
	}) :: ImageLabel

	-- Barra de canalização: acima do centro de baixo, com o nome e o tempo que falta.
	local gui = Build.new("ScreenGui", {
		Name = "Recall", ResetOnSpawn = false, DisplayOrder = 6, IgnoreGuiInset = false,
		Parent = localPlayer:WaitForChild("PlayerGui"),
	})
	local frame = Build.new("Frame", {
		Name = "Channel", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0.8, 0),
		Size = UDim2.fromOffset(330, 58), BackgroundTransparency = 1, Visible = false, Parent = gui,
	}) :: Frame
	Build.scaleOf(frame)
	barTitle = Build.text({
		Name = "Title", Size = UDim2.new(1, -60, 0, 24), Position = UDim2.fromOffset(4, 0),
		TextXAlignment = Enum.TextXAlignment.Left, Text = Locale.t("recall.channel"),
		TextColor3 = GLOW, TextStrokeTransparency = 0.2, TextStrokeColor3 = Color3.fromRGB(10, 22, 30),
		MaxTextSize = 20, Parent = frame,
	})
	barTime = Build.text({
		Name = "Time", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -4, 0, 0), Size = UDim2.fromOffset(56, 24),
		TextXAlignment = Enum.TextXAlignment.Right, Text = "", TextColor3 = Theme.Text,
		TextStrokeTransparency = 0.2, MaxTextSize = 20, Parent = frame,
	})
	local track = Build.new("Frame", {
		Name = "Track", Position = UDim2.fromOffset(0, 28), Size = UDim2.new(1, 0, 0, 26),
		BackgroundTransparency = 1, Parent = frame,
	})
	barFill = Art.bar(track, ESSENCE, 0.16)
	bar = frame
	Locale.Changed:Connect(function()
		if barTitle then barTitle.Text = Locale.t("recall.channel") end
	end)

	local inputs = ReplicatedStorage:FindFirstChild("Inputs") or Build.new("Folder", { Name = "Inputs", Parent = ReplicatedStorage })
	local context = Build.new("InputContext", { Name = "RecallContext", Priority = 100, Parent = inputs })
	local action = Build.new("InputAction", { Name = "Recall", Parent = context })
	Build.new("InputBinding", { Name = "Keyboard", KeyCode = Enum.KeyCode.H, Parent = action })
	Build.new("InputBinding", { Name = "Gamepad", KeyCode = Enum.KeyCode.ButtonL3, Parent = action })
	action.Pressed:Connect(function()
		if UserInputService:GetFocusedTextBox() then return end
		RecallController.toggle()
	end)
end

function RecallController.Start()
	PortalController.onRecallReveal = function(ground: Vector3)
		local fx = fxs[localPlayer]
		if fx and fx.Phase == "Arrive" then
			land(fx, ground)
		else
			revealGround = ground
			task.delay(3, function() revealGround = nil end)
		end
	end
	localPlayer:GetAttributeChangedSignal("World"):Connect(refreshButton)
	refreshButton()
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do watch(player) end
	Players.PlayerRemoving:Connect(function(player)
		local fx = fxs[player]
		if fx then release(fx) end
	end)

	-- Depois da câmera (ela mexe na transparência local do próprio personagem).
	RunService:BindToRenderStep("Recall", Enum.RenderPriority.Camera.Value + 2, function()
		local t0 = now()
		for player, fx in fxs do
			local t = t0 - fx.Start
			local done = false
			if fx.Phase == "Channel" then
				stepChannel(fx, t)
			elseif fx.Phase == "Ascend" then
				done = stepAscend(fx, t)
			elseif fx.Phase == "Arrive" then
				done = stepArrive(fx, t)
			elseif fx.Phase == "Cancel" then
				done = stepCancel(fx, t)
			end
			if done then release(fx) end
		end
		-- Dono andou/pulou durante a canalização: cancela na hora (o servidor também confere).
		local fx = fxs[localPlayer]
		if fx and fx.Phase == "Channel" and not asked then
			local humanoid = localPlayer.Character and localPlayer.Character:FindFirstChildOfClass("Humanoid")
			if humanoid and (humanoid.MoveDirection.Magnitude > 0.05 or humanoid.Jump) then
				asked = true
				Commands.recall(false)
			end
		end
		local ring = buttonRing
		if ring then
			ring.Visible = fx ~= nil and fx.Phase == "Channel"
			if ring.Visible then ring.Rotation = (os.clock() * 160) % 360 end
		end
	end)
end

return RecallController
