--!strict
-- Lanterna de Essência pendurada no quadril de cada Domador (só cliente; nada aqui toca o servidor).
--   build(character)       monta a lanterna (malha + vidro/líquido soldados, sem massa nem colisão) e devolve a entrada;
--   step(entry, dt, now, essence)  balanço de pêndulo, enchimento, brilho e pulsos;
--   anchor(character)      ponto para onde a essência voa (o vidro), ou nil se não houver lanterna;
--   sip(character, k) / gulp(character)  pulso curto a cada gole e brilho forte quando a essência termina de entrar.
-- O nível do líquido segue a Essência: fill = sqrt(min(1, essência / Config.Lantern.FullAt)).

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Juice = require(script.Parent.Juice)

local Lantern = {}

local ESSENCE = Color3.fromRGB(120, 245, 220)
local CORE = Color3.fromRGB(150, 225, 255) -- miolo um pouco mais azul
local GLASS = Color3.fromRGB(175, 225, 255)
local WHITE = Color3.new(1, 1, 1)
local LIQUID = Color3.fromRGB(30, 190, 200) -- Neon clareia a cor: mais saturado para ler como ciano da essência

-- Armação: malha do Meshy (relicário arcano roxo e dourado, 5000 tris) em ReplicatedStorage.Assets.Props.
-- O vidro, o líquido de luz, a luz e as faíscas são peças daqui, encaixadas no vão da armação.
local TEMPLATE_PATH = { "Assets", "Props", "ArcaneLantern" }
-- Medidas em unidades da malha (altura total 1,90; vão do vidro de y = −0,62 a +0,12; hastes a r ≈ 0,32).
local GLASS_Y = -0.25 -- centro do vidro no espaço da malha
local GLASS_H, GLASS_D = 0.74, 0.6
local FILL_D = GLASS_D - 0.06
local FILL_BOTTOM = -GLASS_H / 2 + 0.02 -- relativo ao centro do vidro
local FILL_MAX = GLASS_H - 0.06
local HINGE_Y = 0.88 - GLASS_Y -- argola do topo; o pêndulo gira em volta deste ponto
local BODY_SCALE = 1.15 -- tamanho da lanterna em relação ao quadril
local VERTICAL = CFrame.Angles(0, 0, math.pi / 2) -- cilindro do Roblox deita no eixo X

export type Entry = {
	Model: Model,
	Glass: BasePart,
	Fill: BasePart,
	FillWeld: Weld,
	Light: PointLight,
	Motes: ParticleEmitter,
	Hang: Weld,
	Hip: CFrame,
	Torso: BasePart,
	Scale: number,
	Angle: Vector2, -- (frente/trás, lado)
	Spin: Vector2,
	Level: number, -- enchimento mostrado (segue o alvo suavemente)
	Pulse: number, -- brilho extra de goles (decai)
	Phase: number,
}

local entries: { [Model]: Entry } = {}
local warned = false

local function template(): MeshPart?
	local node: Instance? = game:GetService("ReplicatedStorage")
	for _, name in TEMPLATE_PATH do
		node = node and node:FindFirstChild(name)
	end
	if node and node:IsA("MeshPart") then
		return node
	end
	if not warned then
		warned = true
		warn("[Lantern] malha não encontrada em ReplicatedStorage." .. table.concat(TEMPLATE_PATH, "."))
	end
	return nil
end

local function part(name: string, size: Vector3, color: Color3, material: Enum.Material, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = Enum.PartType.Cylinder
	p.Size = size
	p.Color = color
	p.Material = material
	p.Anchored = false
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Massless = true
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function weld(root: BasePart, p: BasePart, offset: CFrame): Weld
	local w = Instance.new("Weld")
	w.Part0, w.Part1 = root, p
	w.C0 = offset
	w.Parent = p
	return w
end

local function torsoOf(character: Model): (BasePart?, CFrame?)
	local lower = character:FindFirstChild("LowerTorso")
	if lower and lower:IsA("BasePart") then
		-- R15: lateral direita do quadril, um pouco para trás e para fora (roupa em camadas/casacos largos).
		return lower, CFrame.new(lower.Size.X / 2 + 0.42, 0.05, 0.2)
	end
	local torso = character:FindFirstChild("Torso")
	if torso and torso:IsA("BasePart") then
		return torso, CFrame.new(torso.Size.X / 2 + 0.42, -torso.Size.Y / 2 + 0.3, 0.2)
	end
	return nil, nil
end

function Lantern.build(character: Model): Entry?
	local existing = entries[character]
	if existing and existing.Model.Parent then
		return existing
	end
	local torso, hip = torsoOf(character)
	local frameTemplate = template()
	if not torso or not hip or not frameTemplate then
		return nil
	end
	local s = math.clamp(torso.Size.X / 2, 0.75, 1.3) * BODY_SCALE
	local function at(y: number): CFrame
		return CFrame.new(0, y * s, 0)
	end

	local model = Instance.new("Model")
	model.Name = "RunanLantern"

	-- SmoothPlastic translúcido, e não Material.Glass: o Glass do Roblox esconde peças transparentes atrás dele.
	local glass = part("Glass", Vector3.new(GLASS_H, GLASS_D, GLASS_D) * s, GLASS, Enum.Material.SmoothPlastic, model)
	glass.Transparency = 0.82
	glass.Reflectance = 0.25

	-- Líquido de luz: cresce de baixo para cima (C0 recalculado no step).
	local fill = part("Fill", Vector3.new(0.02, FILL_D, FILL_D) * s, LIQUID, Enum.Material.Neon, model)
	fill.Transparency = 0
	local fillWeld = weld(glass, fill, at(FILL_BOTTOM) * VERTICAL)

	local frame = frameTemplate:Clone()
	frame.Name = "Frame"
	frame.Size = frameTemplate.Size * s
	frame.Anchored = false
	frame.CanCollide, frame.CanQuery, frame.CanTouch, frame.CastShadow = false, false, false, false
	frame.Massless = true
	frame.Parent = model
	weld(glass, frame, at(-GLASS_Y))

	local light = Instance.new("PointLight")
	light.Color = ESSENCE
	light.Shadows = false
	light.Range = 8
	light.Brightness = 0.5
	light.Parent = glass

	local motes = Instance.new("ParticleEmitter")
	motes.Texture = Juice.PFX.sparkle
	motes.Color = ColorSequence.new(WHITE, CORE)
	motes.LightEmission = 1
	motes.LightInfluence = 0
	motes.LockedToPart = true
	motes.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.08 * s), NumberSequenceKeypoint.new(1, 0) })
	motes.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	motes.Lifetime = NumberRange.new(0.5, 0.9)
	motes.Speed = NumberRange.new(0.15, 0.35)
	motes.SpreadAngle = Vector2.new(60, 60)
	motes.EmissionDirection = Enum.NormalId.Right -- eixo X do cilindro = "para cima" do vidro
	motes.Rate = 0
	motes.Parent = fill

	-- Pendurada pela argola: C1 leva a origem do vidro ao ponto da argola; C0 = quadril × ângulo do pêndulo.
	local hang = Instance.new("Weld")
	hang.Part0, hang.Part1 = torso, glass
	hang.C0 = hip
	hang.C1 = at(HINGE_Y)
	hang.Parent = glass
	model.PrimaryPart = glass
	model.Parent = character

	local entry: Entry = {
		Model = model, Glass = glass, Fill = fill, FillWeld = fillWeld, Light = light, Motes = motes,
		Hang = hang, Hip = hip, Torso = torso, Scale = s,
		Angle = Vector2.zero, Spin = Vector2.zero, Level = -1, Pulse = 0, Phase = math.random() * 10,
	}
	entries[character] = entry
	return entry
end

function Lantern.remove(character: Model)
	local entry = entries[character]
	entries[character] = nil
	if entry then
		entry.Model:Destroy()
	end
end

function Lantern.get(character: Model?): Entry?
	local entry = character and entries[character]
	if entry and entry.Model.Parent then
		return entry
	end
	return nil
end

function Lantern.anchor(character: Model?): BasePart?
	local entry = Lantern.get(character)
	return entry and entry.Glass
end

-- Gole: um pulso curto enquanto a essência entra.
function Lantern.sip(character: Model?, amount: number?)
	local entry = Lantern.get(character)
	if entry then
		entry.Pulse = math.min(1.6, entry.Pulse + (amount or 0.25))
	end
end

-- Fim da absorção: clarão branco-azulado e faíscas saindo do vidro.
function Lantern.gulp(character: Model?)
	local entry = Lantern.get(character)
	if entry then
		entry.Pulse = 1.6
		Juice.burst(entry.Glass.Position, ESSENCE, 12, "star", 0.55)
	end
end

local function fillOf(essence: number): number
	return math.sqrt(math.clamp(essence / math.max(1, Config.Lantern.FullAt), 0, 1))
end

local function springTo(entry: Entry, target: Vector2, dt: number)
	-- Pêndulo amortecido (passos curtos para não explodir em quedas de FPS).
	local steps = math.clamp(math.ceil(dt / (1 / 120)), 1, 6)
	local h = math.min(dt, 0.1) / steps
	for _ = 1, steps do
		-- Mola mole e pouco amortecida: a lanterna balança "bobinha" e demora a parar (pedido do dono).
		local accel = (target - entry.Angle) * 55 - entry.Spin * 3.2
		entry.Spin += accel * h
		entry.Angle += entry.Spin * h
	end
	entry.Angle = Vector2.new(math.clamp(entry.Angle.X, -0.95, 0.95), math.clamp(entry.Angle.Y, -0.7, 0.7))
end

function Lantern.step(entry: Entry, dt: number, now: number, essence: number)
	-- Balanço: atrasa contra o movimento do corpo e balança no ritmo dos passos.
	local torso = entry.Torso
	local vel = torso.CFrame:VectorToObjectSpace(torso.AssemblyLinearVelocity)
	local planar = Vector3.new(vel.X, 0, vel.Z).Magnitude
	local walk = math.clamp(planar / 16, 0, 1.4)
	local turn = torso.AssemblyAngularVelocity.Y
	local bob = math.sin(now * 9 + entry.Phase) * 0.22 * walk
	local target = Vector2.new(
		math.clamp(vel.Z * 0.022, -0.5, 0.5) + bob,
		0.08 + math.clamp(-vel.X * 0.03 + turn * 0.06, -0.55, 0.55) + math.sin(now * 4.5 + entry.Phase) * 0.1 * walk
	)
	-- Pulo e queda dão um tranco: sobe → a lanterna chacoalha para os lados.
	entry.Spin += Vector2.new(0, math.clamp(vel.Y, -40, 40) * 0.0015 * (if math.sin(entry.Phase) > 0 then 1 else -1)) * math.min(dt * 60, 3)
	springTo(entry, target, dt)
	entry.Hang.C0 = entry.Hip * CFrame.Angles(entry.Angle.X, 0, entry.Angle.Y)

	-- Enchimento: sobe suave até o alvo (no primeiro passo já começa no nível certo).
	local goal = fillOf(essence)
	if entry.Level < 0 then
		entry.Level = goal
	else
		entry.Level += (goal - entry.Level) * (1 - math.exp(-dt * 6))
	end
	local level = entry.Level
	local s = entry.Scale
	local h = math.max(0.02, FILL_MAX * level)
	-- O topo do líquido ondula de leve quando a lanterna balança.
	local slosh = math.clamp(entry.Spin.X * 0.012, -0.03, 0.03)
	entry.Fill.Size = Vector3.new(h * s, FILL_D * s, FILL_D * s)
	entry.FillWeld.C0 = CFrame.new(0, (FILL_BOTTOM + h / 2) * s, 0) * CFrame.Angles(slosh, 0, 0) * VERTICAL
	entry.Fill.Transparency = if level < 0.02 then 1 else 0

	-- Brilho: aceso fraco mesmo vazia (ilumina à noite); mais forte cheia e nos goles.
	entry.Pulse = math.max(0, entry.Pulse - dt * 2.2)
	local pulse = entry.Pulse
	local breathe = 0.5 + 0.5 * math.sin(now * 2.2 + entry.Phase)
	entry.Light.Brightness = 0.55 + 1.1 * level + 0.15 * breathe + 1.6 * pulse
	entry.Light.Range = 7 + 5 * level + 4 * math.min(pulse, 1)
	entry.Fill.Color = LIQUID:Lerp(WHITE, math.min(pulse, 1) * 0.7)
	entry.Motes.Rate = if level < 0.02 then 0 else 3 + 12 * level + 30 * pulse
end

return Lantern
