--!strict
-- Juice de tela e de mundo, só no cliente (nunca afeta estado do jogo).
--  Juice.shake(trauma)          tremor de câmera por trauma decrescente
--  Juice.flash(cor, intensidade) flash de tela (respeita "Flashes")
--  Juice.fovPunch(delta, dur)    soco de FOV
--  Juice.fovHold(alvo) / Juice.fovOffset(chave, delta)  FOV em camadas
--  Juice.burst(pos, cor, n, kind) partículas num ponto
--  Juice.shockwave(pos, cor, raio) anel que expande
--  Juice.pillar(pos, cor)        coluna de luz (level up)
--  Juice.worldText(pos, texto, cor) texto flutuante 3D
--  Juice.flyToGui(screenPos, alvo, n, cor, onEach) orbes voando até um elemento da UI

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local Juice = {}
Juice.shakeEnabled = true
Juice.flashEnabled = true

local camera = workspace.CurrentCamera
local trauma = 0
local rng = Random.new()

local fxFolder = Instance.new("Folder")
fxFolder.Name = "ClientFx"
fxFolder.Parent = workspace

-- Camada de UI para flash e orbes.
local overlayGui: ScreenGui = nil
local function overlay(): ScreenGui
	if overlayGui and overlayGui.Parent then
		return overlayGui
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "JuiceOverlay"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 50
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	overlayGui = gui
	return gui
end

RunService:BindToRenderStep("SparkShake", Enum.RenderPriority.Camera.Value + 1, function(dt)
	if trauma <= 0 then
		return
	end
	trauma = math.max(0, trauma - dt * 1.6)
	if not Juice.shakeEnabled then
		return
	end
	local amount = trauma * trauma
	local t = os.clock() * 25
	local rx = math.noise(t, 0.3) * amount * 0.05
	local ry = math.noise(0.7, t) * amount * 0.05
	local rz = math.noise(t, t * 0.5) * amount * 0.03
	camera = workspace.CurrentCamera
	camera.CFrame = camera.CFrame * CFrame.Angles(rx, ry, rz)
end)

function Juice.shake(amount: number)
	trauma = math.clamp(trauma + amount, 0, 1)
end

function Juice.flash(color: Color3?, strength: number?)
	if not Juice.flashEnabled then
		return
	end
	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = color or Color3.new(1, 1, 1)
	frame.BackgroundTransparency = 1 - (strength or 0.5)
	frame.BorderSizePixel = 0
	frame.ZIndex = 100
	frame.Parent = overlay()
	local t = TweenService:Create(frame, TweenInfo.new(0.45, Enum.EasingStyle.Quad), { BackgroundTransparency = 1 })
	t.Completed:Once(function()
		frame:Destroy()
	end)
	t:Play()
end

-- FOV em camadas: base + offsets nomeados (ex.: corrida) ou alvo fixo (captura) + soco transitório.
-- Um único lugar escreve camera.FieldOfView, então os efeitos não brigam entre si.
local fovBase = workspace.CurrentCamera.FieldOfView
local fovOffsets: { [string]: number } = {}
local fovHoldTarget: number? = nil
local fovCurrent = fovBase
local fovPunchValue = 0
local fovPunchDecay = 6

RunService:BindToRenderStep("SparkFov", Enum.RenderPriority.Camera.Value + 2, function(dt)
	local desired = fovHoldTarget
	if not desired then
		desired = fovBase
		for _, v in fovOffsets do
			desired += v
		end
	end
	fovCurrent += (desired - fovCurrent) * (1 - math.exp(-dt * 8))
	fovPunchValue *= math.exp(-dt * fovPunchDecay)
	camera = workspace.CurrentCamera
	camera.FieldOfView = math.clamp(fovCurrent + fovPunchValue, 20, 110)
end)

function Juice.fovPunch(delta: number, duration: number?)
	fovPunchValue = delta
	fovPunchDecay = 4 / (duration or 0.5)
end

-- Aproxima/afasta FOV e mantém (para foco da captura). nil = volta ao normal.
function Juice.fovHold(target: number?)
	fovHoldTarget = target
end

-- Offset nomeado somado à base (0 ou nil remove). Ex.: Juice.fovOffset("Sprint", 10).
function Juice.fovOffset(key: string, value: number?)
	fovOffsets[key] = if value and value ~= 0 then value else nil
end

-- Texturas (VFX PACK da Store, ver TODO; IDs públicos). Flipbook = animação quadro a quadro.
local TEX = {
	spark = "rbxassetid://8037777212",
	star = "rbxassetid://4963436775",
	specs = "rbxassetid://9997556038",
	shards = "rbxassetid://10439119562",
	smoke = "rbxassetid://11364555263", -- 8x8
	smoke2 = "rbxassetid://11589526610", -- 4x4
	impact = "rbxassetid://12761750436", -- 2x2
	impactFlash = "rbxassetid://16957275379",
	glow = "rbxassetid://12082081459",
	energy = "rbxassetid://15041986621", -- 4x4
	lightning = "rbxassetid://13771290435", -- 4x4
	crescent = "rbxassetid://12542784457", -- 4x4
	dust = "rbxassetid://12118180335",
	rocks = "rbxassetid://12111686783", -- 2x2
	ring = "rbxassetid://11536435403",
	wind = "rbxassetid://16669803246",
	heart = "rbxasset://textures/particles/sparkles_main.dds",
}

-- Texturas do POLYGON Particle FX (Synty), brancas e low-poly: a cor vem do chamador.
local PFX = {
	ring = "rbxassetid://122432846606837",
	circle = "rbxassetid://114251414049828",
	hexagon = "rbxassetid://116108475646494",
	ritual = "rbxassetid://126941874734351",
	sparkle = "rbxassetid://108852916609535",
	glow = "rbxassetid://70376639194265",
	groundBreak = "rbxassetid://96459287799600",
	halfCircle = "rbxassetid://115176747339275",
	semiCircle = "rbxassetid://127276026396611",
	wind = "rbxassetid://99305580290807",
	fumes = "rbxassetid://110886831088222",
	lightning = "rbxassetid://112538414819782",
	vortex = "rbxassetid://135612297166754",
	smoke = "rbxassetid://88894933093833",
	leaf = "rbxassetid://91438805053805",
	bubble = "rbxassetid://101498647335548",
	rainbow = "rbxassetid://120494613519087",
	slash = {
		"rbxassetid://125412050717086",
		"rbxassetid://138457180052429",
		"rbxassetid://140503494834169",
		"rbxassetid://90720997341010",
	},
	swipe = {
		"rbxassetid://133182564103692",
		"rbxassetid://94024970724316",
		"rbxassetid://73820186096210",
		"rbxassetid://84232553815386",
	},
}
Juice.PFX = PFX
Juice.TEX = TEX

local function anchor(position: Vector3): Attachment
	local a = Instance.new("Attachment")
	a.WorldPosition = position
	a.Parent = workspace.Terrain
	Debris:AddItem(a, 4)
	return a
end

local function seq(a: number, b: number, c: number?): NumberSequence
	if c then
		return NumberSequence.new({ NumberSequenceKeypoint.new(0, a), NumberSequenceKeypoint.new(0.4, b), NumberSequenceKeypoint.new(1, c) })
	end
	return NumberSequence.new({ NumberSequenceKeypoint.new(0, a), NumberSequenceKeypoint.new(1, b) })
end

local FADE = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.7, 0.2), NumberSequenceKeypoint.new(1, 1) })

-- Presets de partícula. Cada um ajusta o emissor base (cor vem do chamador).
type Preset = (e: ParticleEmitter, scale: number) -> ()
local PRESETS: { [string]: Preset } = {
	spark = function(e, k)
		e.Texture = TEX.spark
		e.Speed = NumberRange.new(10 * k, 24 * k)
		e.Size = seq(0.8 * k, 0)
		e.Lifetime = NumberRange.new(0.3, 0.7)
		e.Drag = 5
		e.Acceleration = Vector3.new(0, -20, 0)
	end,
	comet = function(e, k)
		e.Texture = "rbxassetid://17087151546" -- Stars, VFX PACK 112672322113504
		e.Speed = NumberRange.new(5*k, 11*k)
		e.Size = seq(1.55*k, 0)
		e.Lifetime = NumberRange.new(.34, .62)
		e.Drag = 3
		e.RotSpeed = NumberRange.new(-75,75)
	end,
	star = function(e, k)
		e.Texture = TEX.star
		e.Speed = NumberRange.new(8 * k, 18 * k)
		e.Size = seq(1.1 * k, 0)
		e.Lifetime = NumberRange.new(0.5, 1)
		e.Drag = 4
		e.Acceleration = Vector3.new(0, -10, 0)
	end,
	specs = function(e, k)
		e.Texture = TEX.specs
		e.Speed = NumberRange.new(4 * k, 12 * k)
		e.Size = seq(0.5 * k, 0)
		e.Lifetime = NumberRange.new(0.6, 1.2)
		e.Drag = 3
		e.Acceleration = Vector3.new(0, 3, 0)
	end,
	shards = function(e, k)
		e.Texture = TEX.shards
		e.Speed = NumberRange.new(14 * k, 28 * k)
		e.Size = seq(0.9 * k, 0.2 * k)
		e.Lifetime = NumberRange.new(0.4, 0.8)
		e.Drag = 3
		e.Acceleration = Vector3.new(0, -40, 0)
		e.LightEmission = 0.4
	end,
	smoke = function(e, k)
		e.Texture = TEX.smoke
		e.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8
		e.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
		e.Speed = NumberRange.new(2 * k, 6 * k)
		e.Size = seq(1.6 * k, 4 * k)
		e.Lifetime = NumberRange.new(0.8, 1.3)
		e.Acceleration = Vector3.new(0, 3, 0)
		e.LightEmission = 0
		e.Transparency = seq(0.15, 1)
		e.RotSpeed = NumberRange.new(-40, 40)
	end,
	dust = function(e, k)
		e.Texture = TEX.smoke2
		e.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
		e.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
		e.SpreadAngle = Vector2.new(15, 180)
		e.EmissionDirection = Enum.NormalId.Top
		e.Speed = NumberRange.new(4 * k, 10 * k)
		e.Size = seq(1.2 * k, 3.5 * k)
		e.Lifetime = NumberRange.new(0.5, 0.9)
		e.Drag = 6
		e.LightEmission = 0.35
		e.Brightness = 2
		e.Transparency = seq(0.45, 1)
	end,
	impact = function(e, k)
		e.Texture = TEX.impact
		e.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid2x2
		e.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
		e.Speed = NumberRange.new(0)
		e.Size = seq(2 * k, 6 * k)
		e.Lifetime = NumberRange.new(0.25, 0.3)
		e.Rotation = NumberRange.new(0, 360)
		e.RotSpeed = NumberRange.new(0)
		e.Transparency = seq(0, 1)
		e.LockedToPart = true
	end,
	flash = function(e, k)
		e.Texture = TEX.glow
		e.Speed = NumberRange.new(0)
		e.Size = seq(3 * k, 7 * k)
		e.Lifetime = NumberRange.new(0.15, 0.2)
		e.Transparency = seq(0, 1)
		e.LightEmission = 1
		e.ZOffset = 1
	end,
	energy = function(e, k)
		e.Texture = TEX.energy
		e.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
		e.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
		e.Speed = NumberRange.new(0, 2)
		e.Size = seq(2 * k, 4 * k)
		e.Lifetime = NumberRange.new(0.35, 0.5)
		e.Rotation = NumberRange.new(0, 360)
		e.Transparency = seq(0, 1)
	end,
	lightning = function(e, k)
		e.Texture = TEX.lightning
		e.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
		e.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
		e.Speed = NumberRange.new(0)
		e.Size = seq(3 * k, 5 * k)
		e.Lifetime = NumberRange.new(0.3, 0.4)
		e.Rotation = NumberRange.new(0, 360)
		e.Transparency = seq(0, 1)
	end,
	slash = function(e, k)
		e.Texture = TEX.crescent
		e.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
		e.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
		e.Speed = NumberRange.new(0)
		e.Size = seq(3 * k, 4.5 * k)
		e.Lifetime = NumberRange.new(0.25, 0.3)
		e.Rotation = NumberRange.new(0, 360)
		e.Transparency = seq(0, 1)
	end,
	rocks = function(e, k)
		e.Texture = TEX.rocks
		e.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid2x2
		e.FlipbookMode = Enum.ParticleFlipbookMode.Random
		e.SpreadAngle = Vector2.new(40, 180)
		e.EmissionDirection = Enum.NormalId.Top
		e.Speed = NumberRange.new(14 * k, 24 * k)
		e.Size = seq(0.7 * k, 0.5 * k)
		e.Lifetime = NumberRange.new(0.6, 1)
		e.Acceleration = Vector3.new(0, -60, 0)
		e.LightEmission = 0
		e.Transparency = NumberSequence.new(0)
	end,
	wind = function(e, k)
		e.Texture = TEX.wind
		e.Speed = NumberRange.new(0)
		e.Size = seq(2 * k, 6 * k)
		e.Lifetime = NumberRange.new(0.3, 0.4)
		e.Rotation = NumberRange.new(0, 360)
		e.RotSpeed = NumberRange.new(300, 500)
		e.Transparency = seq(0.2, 1)
	end,
}

-- kind: spark | star | specs | shards | smoke | dust | impact | flash | energy | lightning | slash |
--       rocks | wind | confetti. scale (opcional) aumenta tamanho e velocidade.
function Juice.burst(position: Vector3, color: Color3, count: number, kind: string?, scale: number?)
	local a = anchor(position)
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	e.Rate = 0
	e.LightEmission = 1
	e.LightInfluence = 0
	e.Color = ColorSequence.new(color)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-200, 200)
	e.Transparency = FADE
	local k = scale or 1
	if kind == "confetti" then
		e.Texture = ""
		e.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 90, 120)),
			ColorSequenceKeypoint.new(0.33, Color3.fromRGB(255, 220, 80)),
			ColorSequenceKeypoint.new(0.66, Color3.fromRGB(90, 220, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(150, 255, 120)),
		})
		e.LightEmission = 0.3
		e.Lifetime = NumberRange.new(1.2, 2)
		e.Speed = NumberRange.new(14, 26)
		e.Acceleration = Vector3.new(0, -25, 0)
		e.Size = NumberSequence.new(0.35)
		e.SpreadAngle = Vector2.new(60, 60)
		e.EmissionDirection = Enum.NormalId.Top
	else
		(PRESETS[kind or "spark"] or PRESETS.spark)(e, k)
	end
	e.Parent = a
	e:Emit(count)
end

-- Efeitos de combate compartilham texturas e emissores por impacto.
local CombatParticles = require(script.Parent.CombatParticles)
Juice.impact = CombatParticles.impact
Juice.shockwave = CombatParticles.shockwave
Juice.groundBreak = CombatParticles.groundBreak

function Juice.pillar(position: Vector3, color: Color3)
	local beam = Instance.new("Part")
	beam.Shape = Enum.PartType.Cylinder
	beam.Anchored = true
	beam.CanCollide = false
	beam.CanQuery = false
	beam.CanTouch = false
	beam.CastShadow = false
	beam.Material = Enum.Material.Neon
	beam.Color = color
	beam.Transparency = 0.1
	beam.Size = Vector3.new(120, 0.5, 0.5)
	beam.CFrame = CFrame.new(position + Vector3.new(0, 58, 0)) * CFrame.Angles(0, 0, math.rad(90))
	beam.Parent = fxFolder
	local grow = TweenService:Create(beam, TweenInfo.new(0.25, Enum.EasingStyle.Quad), { Size = Vector3.new(120, 9, 9) })
	local fade = TweenService:Create(beam, TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = Vector3.new(120, 0.2, 0.2), Transparency = 1 })
	grow.Completed:Once(function()
		fade:Play()
	end)
	fade.Completed:Once(function()
		beam:Destroy()
	end)
	grow:Play()
end

-- Subiu de nível: coluna fina e translúcida que sobe do chão e se desfaz (a pillar é o raio grande
-- das capturas raras; esta é mais íntima). height = altura do modelo; color opcional (dourado).
function Juice.column(position: Vector3, height: number, color: Color3?, width: number?)
	local h = math.max(height, 2) * 2.6 + 4
	local w = width or 2.4
	local beam = Instance.new("Part")
	beam.Shape = Enum.PartType.Cylinder
	beam.Anchored, beam.CanCollide, beam.CanQuery, beam.CanTouch, beam.CastShadow = true, false, false, false, false
	beam.Material = Enum.Material.Neon
	beam.Color = color or Color3.fromRGB(255, 214, 110)
	beam.Transparency = 0.55
	beam.Size = Vector3.new(0.2, 0.3, 0.3)
	beam.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	beam.Parent = fxFolder
	local grow = TweenService:Create(beam, TweenInfo.new(0.3, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
		Size = Vector3.new(h, w, w),
		CFrame = CFrame.new(position + Vector3.yAxis * (h / 2)) * CFrame.Angles(0, 0, math.rad(90)),
	})
	local fade = TweenService:Create(beam, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		Size = Vector3.new(h * 1.15, 0.15, 0.15), Transparency = 1,
	})
	grow.Completed:Once(function() fade:Play() end)
	fade.Completed:Once(function() beam:Destroy() end)
	grow:Play()
end

function Juice.worldText(position: Vector3, text: string, color: Color3, size: number?, width: number?)
	local a = anchor(position)
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(width or 260, 70)
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	bb.MaxDistance = 150
	bb.Adornee = a
	bb.Parent = overlay()
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.Text = text
	label.TextColor3 = color
	label.TextScaled = true
	label.TextStrokeTransparency = 0
	label.TextStrokeColor3 = Color3.new(color.R * 0.25, color.G * 0.2, color.B * 0.3)
	label.Rotation = math.random(-8, 8)
	if width then
		label.AnchorPoint = Vector2.one*.5
		label.Position = UDim2.fromScale(.5,.5)
	end
	label.Parent = bb
	local scale = Instance.new("UIScale")
	scale.Scale = 0.2
	scale.Parent = label
	local sizeConstraint = Instance.new("UITextSizeConstraint")
	sizeConstraint.MaxTextSize = size or 42
	sizeConstraint.Parent = label
	-- Pop com exagero e arco para o lado (números não se empilham no mesmo lugar).
	local pop = TweenService:Create(scale, TweenInfo.new(0.16, Enum.EasingStyle.Quad), { Scale = 1.35 })
	pop.Completed:Once(function()
		TweenService:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	end)
	pop:Play()
	local side = math.random(-18, 18) / 10
	TweenService:Create(bb, TweenInfo.new(1.3, Enum.EasingStyle.Quart), { StudsOffsetWorldSpace = Vector3.new(side, 5, 0) }):Play()
	task.delay(0.8, function()
		TweenService:Create(label, TweenInfo.new(0.5), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	end)
	Debris:AddItem(bb, 1.5)
end

-- Converte posição 3D em posição de tela (pixels). nil se atrás da câmera.
function Juice.toScreen(position: Vector3): Vector2?
	camera = workspace.CurrentCamera
	local p, visible = camera:WorldToViewportPoint(position)
	if p.Z < 0 then
		return nil
	end
	local _ = visible
	return Vector2.new(p.X, p.Y)
end

-- Orbes voam de um ponto da tela até um GuiObject (ex.: contador de energia).
function Juice.flyToGui(from: Vector2, target: GuiObject, count: number, color: Color3, onEach: ((number) -> ())?)
	local gui = overlay()
	for i = 1, count do
		task.delay((i - 1) * 0.045, function()
			local orb = Instance.new("Frame")
			orb.AnchorPoint = Vector2.new(0.5, 0.5)
			orb.Size = UDim2.fromOffset(18, 18)
			orb.BackgroundColor3 = color
			orb.BorderSizePixel = 0
			orb.ZIndex = 60
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(1, 0)
			corner.Parent = orb
			local stroke = Instance.new("UIStroke")
			stroke.Color = Color3.new(1, 1, 1)
			stroke.Thickness = 2
			stroke.Parent = orb
			local scatter = from + Vector2.new(rng:NextNumber(-70, 70), rng:NextNumber(-70, 40))
			orb.Position = UDim2.fromOffset(from.X, from.Y)
			orb.Parent = gui
			local out = TweenService:Create(orb, TweenInfo.new(0.22, Enum.EasingStyle.Quad), { Position = UDim2.fromOffset(scatter.X, scatter.Y) })
			out:Play()
			out.Completed:Wait()
			local dest = target.AbsolutePosition + target.AbsoluteSize / 2
			local sg = target:FindFirstAncestorOfClass("ScreenGui")
			if sg and not sg.IgnoreGuiInset then
				local inset = game:GetService("GuiService"):GetGuiInset()
				dest += inset
			end
			local fly = TweenService:Create(orb, TweenInfo.new(0.45 + rng:NextNumber(0, 0.15), Enum.EasingStyle.Back, Enum.EasingDirection.In), {
				Position = UDim2.fromOffset(dest.X, dest.Y),
				Size = UDim2.fromOffset(10, 10),
			})
			fly:Play()
			fly.Completed:Wait()
			orb:Destroy()
			if onEach then
				onEach(i)
			end
		end)
	end
end

function Juice.folder(): Folder
	return fxFolder
end

return Juice
