--!strict
-- Reserva em luta (pedido do dono, 21/12/2026): os Runans que não estão lutando viram orbes de luz que
-- giram em volta do Domador. O campo fica só com o Runan ativo e o selvagem, e o time continua à vista.
-- Entrar: brilho, "puf" e o orbe voa do corpo até a órbita. Sair (fim da luta): o orbe pousa e o Runan
-- reaparece. Troca: o escolhido estoura do orbe e salta para o campo (WorldFxController).
-- O desmaiado acompanha o Domador como chama espectral até receber cura.
-- Só visual (cliente); vale para os times de todos os jogadores.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Juice = require(script.Parent.Juice)
local Audio = require(script.Parent.Audio)
local Soul = require(script.Parent.LostSoul)

local BenchOrbs = {}
local Debris = game:GetService("Debris")
local MOTES: { [string]: string } = {
	Sylvan = Juice.PFX.leaf, Abyssal = Juice.PFX.bubble, Igneous = Juice.PFX.glow,
	Titanic = Juice.PFX.hexagon, Arcane = Juice.PFX.lightning, Void = Juice.PFX.vortex,
	Astral = Juice.PFX.sparkle,
}
local pops: { [Model]: { Start: number, Base: number } } = {}

local IN_TIME = 0.42 -- do corpo até a órbita
local OUT_TIME = 0.36 -- da órbita até o chão
local RADIUS = 3.2 -- raio da órbita em volta do Domador
local LIFT = 1.1 -- altura da órbita acima do centro do Domador
local SPIN = 1.7 -- rad/s
local ORB_SIZE = 0.75
local FAINT_COLOR = Color3.fromRGB(61, 36, 111)
local FAINT_SHELL = Color3.fromRGB(59, 192, 255)
local FAINT_DROP = 0.75 -- desmaiado gira mais baixo

type Orb = {
	Model: Model,
	Owner: number,
	Root: (Model) -> BasePart?,
	Color: Color3,
	Fainted: boolean,
	Phase: string, -- "In" | "Held" | "Out"
	Start: number,
	From: Vector3,
	To: Vector3?,
	Pos: Vector3,
	BigSize: number,
	Base: number,
	Mine: boolean,
	Flash: Highlight?,
	Spiral: { ParticleEmitter },
	NextMote: number,
	Mesh: SpecialMesh,
	ShellMesh: SpecialMesh,
	Face: typeof(Soul.new(Instance.new("Part")))?,
	Core: BasePart,
	Shell: BasePart,
	Light: PointLight,
	Trail: Trail,
	Sparkle: ParticleEmitter,
	Dizzy: ParticleEmitter,
	Fumes: ParticleEmitter,
	Hidden: { [Instance]: boolean },
	OnLand: (() -> ())?,
}

local orbs: { [Model]: Orb } = {}

local function elementColor(model: Model): Color3
	local el = model:GetAttribute("Element") :: string?
	local def = el and Config.Elements.ById[el]
	return if def then def.Color else Color3.fromRGB(255, 230, 160)
end

local function fainted(model: Model): boolean
	return ((model:GetAttribute("HP") :: number?) or 1) <= 0
end

-- Esconde (ou mostra de volta) o corpo e tudo que brilha nele. Placas de vida: a própria placa lê o
-- atributo "Benched" (ver ownHpBar no WorldFxController); as outras voltam como estavam.
local function hide(orb: Orb, on: boolean)
	local model = orb.Model
	model:SetAttribute("Benched", if on then true else nil)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") or d:IsA("Decal") or d:IsA("Texture") then
			d.LocalTransparencyModifier = if on then 1 else 0
		elseif d:IsA("BillboardGui") and d.Name == "HpTag" then
			continue
		elseif d:IsA("BillboardGui") or d:IsA("ParticleEmitter") or d:IsA("Light") or d:IsA("Beam")
			or d:IsA("Trail") or d:IsA("Highlight") then
			local item = d :: any
			if on then
				if item.Enabled then
					orb.Hidden[d] = true
					item.Enabled = false
				end
			elseif orb.Hidden[d] then
				item.Enabled = true
			end
		end
	end
	if not on then
		table.clear(orb.Hidden)
	end
end

local function paint(orb: Orb)
	if orb.Fainted and not orb.Face then orb.Face = Soul.new(orb.Core) end
	orb.Shell.Material = if orb.Fainted then Enum.Material.Neon else Enum.Material.ForceField
	orb.Shell.Transparency = if orb.Fainted then .45 else 0
	orb.Trail.Lifetime = if orb.Fainted then .43 else .27
	local color = if orb.Fainted then FAINT_COLOR else orb.Color
	-- Neon pouco clareado: o brilho (bloom) já puxa para o branco; a cor do elemento precisa sobrar.
	orb.Core.Color = color:Lerp(Color3.new(1, 1, 1), 0.08)
	orb.Shell.Color = if orb.Fainted then FAINT_SHELL else color
	orb.Light.Color = color
	orb.Core.Material = if orb.Fainted then Enum.Material.SmoothPlastic else Enum.Material.Neon
	orb.Light.Brightness = 0.48
	orb.Trail.Color = if orb.Fainted then ColorSequence.new(FAINT_SHELL, FAINT_COLOR) else ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.4), color)
	orb.Sparkle.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.5))
	orb.Sparkle.Enabled = not orb.Fainted
	orb.Dizzy.Enabled = orb.Fainted
	orb.Fumes.Enabled = orb.Fainted
end

local function part(shape: Enum.PartType, material: Enum.Material, transparency: number): BasePart
	local p = Instance.new("Part")
	p.Shape = shape
	p.Material = material
	p.Transparency = transparency
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Size = Vector3.one * ORB_SIZE
	return p
end

-- A malha pode esticar em um eixo sem deformar os pontos do rastro.
local function sphere(p: BasePart): SpecialMesh
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	return mesh
end

local function makeOrb(model: Model, owner: number, root: (Model) -> BasePart?, at: Vector3, big: number, mine: boolean): Orb
	local core = part(Enum.PartType.Ball, Enum.Material.Neon, 0)
	core.Name = "BenchOrb"
	local shell = part(Enum.PartType.Ball, Enum.Material.ForceField, 0)
	shell.Name = "Shell"
	shell.Parent = core
	local light = Instance.new("PointLight")
	light.Range = 4
	light.Shadows = false
	light.Parent = core
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 0.28, 0)
	a0.Parent = core
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -0.28, 0)
	a1.Parent = core
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = a0, a1
	trail.Lifetime = 0.27
	trail.LightEmission = 1
	trail.FaceCamera = true
	trail.Transparency = NumberSequence.new(0.36, 1)
	trail.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.82), NumberSequenceKeypoint.new(0.35, 0.55), NumberSequenceKeypoint.new(1, 0) })
	trail.Parent = core
	local sparkle = Instance.new("ParticleEmitter")
	sparkle.Texture = MOTES[model:GetAttribute("Element") or ""] or Juice.PFX.sparkle
	sparkle.LightEmission = 1
	sparkle.Rate = 3
	sparkle.Lifetime = NumberRange.new(0.4, 0.7)
	sparkle.Speed = NumberRange.new(0.4, 1)
	sparkle.SpreadAngle = Vector2.new(180, 180)
	sparkle.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
	sparkle.Transparency = NumberSequence.new(0.1, 1)
	sparkle.Parent = core
	-- Desmaiado: estrelinhas de tontura girando em cima e fumacinha cinza caindo.
	local dizzyAt = Instance.new("Attachment")
	dizzyAt.Position = Vector3.new(0, .58, 0)
	dizzyAt.Parent = core
	local dizzy = Instance.new("ParticleEmitter")
	dizzy.Texture = Juice.TEX.star
	dizzy.Color = ColorSequence.new(Color3.fromRGB(166,255,252), FAINT_SHELL)
	dizzy.LightEmission = .8
	dizzy.Rate = 8
	dizzy.Lifetime = NumberRange.new(.48,.92)
	dizzy.Speed = NumberRange.new(.95,1.9)
	dizzy.SpreadAngle = Vector2.new(42,42)
	dizzy.Size = NumberSequence.new(.15,0)
	dizzy.Transparency = NumberSequence.new(.02,1)
	dizzy.Enabled = false
	dizzy.Parent = dizzyAt
	local fumes = Instance.new("ParticleEmitter")
	fumes.Texture = Juice.PFX.glow
	fumes.Color = ColorSequence.new(FAINT_SHELL, Color3.fromRGB(116,65,252))
	fumes.LightEmission = .75
	fumes.Rate = 12
	fumes.Lifetime = NumberRange.new(.35,.54)
	fumes.Speed = NumberRange.new(.8,1.5)
	fumes.Size = NumberSequence.new(2.1,.35)
	fumes.Transparency = NumberSequence.new(.64,1)
	fumes.Enabled = false
	fumes.Parent = core
	local flash = Instance.new("Highlight")
	flash.Adornee = model
	flash.DepthMode = Enum.HighlightDepthMode.Occluded
	flash.FillColor = if fainted(model) then FAINT_COLOR else elementColor(model)
	flash.OutlineColor = flash.FillColor:Lerp(Color3.new(1, 1, 1), 0.65)
	flash.FillTransparency = 0.65
	flash.Parent = core
	local spiral: { ParticleEmitter } = {}
	for i = 1, 2 do
		local arm = Instance.new("Attachment")
		arm.Parent = core
		local dust = sparkle:Clone()
		dust.Enabled = false
		dust.Speed = NumberRange.new(0)
		dust.Lifetime = NumberRange.new(0.14)
		dust.Color = ColorSequence.new(flash.FillColor)
		dust.Parent = arm
		spiral[i] = dust
	end
	local orb: Orb = {
		Base = model:GetScale(), Mine = mine, Flash = flash, Spiral = spiral, NextMote = 0,
		Mesh = sphere(core), ShellMesh = sphere(shell), Face = nil,
		Model = model, Owner = owner, Root = root, Color = elementColor(model), Fainted = fainted(model),
		Phase = "In", Start = os.clock(), From = at, To = nil, Pos = at, BigSize = big,
		Core = core, Shell = shell, Light = light, Trail = trail, Sparkle = sparkle, Dizzy = dizzy, Fumes = fumes,
		Hidden = {}, OnLand = nil,
	}
	paint(orb)
	core.CFrame = CFrame.new(at)
	core.Parent = Juice.folder()
	return orb
end

-- Ponto da órbita do orbe: em volta do Domador, espaçado pelos outros orbes do mesmo dono.
local function orbitPoint(orb: Orb, t: number): Vector3?
	local root = orb.Root(orb.Model)
	if not root then
		return nil
	end
	local index, count = 0, 0
	for _, other in orbs do
		if other.Owner == orb.Owner and other.Phase ~= "Out" then
			count += 1
			local a = (other.Model:GetAttribute("Index") :: number?) or 0
			local b = (orb.Model:GetAttribute("Index") :: number?) or 0
			if a < b then
				index += 1
			end
		end
	end
	local angle = t * SPIN + index * (2 * math.pi / math.max(count, 1))
	if orb.Fainted then
		-- Mais baixo, balançando devagar e "cansado".
		local bob = math.sin(t * 1.1 + index * 1.7) * 0.15
		return root.Position + Vector3.new(math.cos(angle) * RADIUS, LIFT - FAINT_DROP + bob, math.sin(angle) * RADIUS)
	end
	local bob = math.sin(t * 2.3 + index * 1.7) * 0.25
	return root.Position + Vector3.new(math.cos(angle) * RADIUS, LIFT + bob, math.sin(angle) * RADIUS)
end

local function setSize(orb: Orb, size: number, stretch: number?)
	local y = stretch or 1
	local w = 1 / math.sqrt(y)
	orb.Mesh.Scale = Vector3.new(w, y, w) * (size / ORB_SIZE)
	orb.ShellMesh.Scale = orb.Mesh.Scale * (if orb.Fainted then 1.19 else 1.55)
end

local function endShrink(orb: Orb)
	if not orb.Flash then return end
	orb.Flash:Destroy()
	orb.Flash = nil
	for _, dust in orb.Spiral do Debris:AddItem(dust.Parent :: Attachment, 0.16) end
	table.clear(orb.Spiral)
	hide(orb, true)
	orb.Model:ScaleTo(orb.Base)
end

-- Durante a sucção, o pivô dos pés sobe até o núcleo conforme o corpo diminui.
function BenchOrbs.suctionPivot(model: Model, height: number): Vector3?
	local orb = orbs[model]
	if not orb or not orb.Flash then return nil end
	return orb.Pos - Vector3.yAxis * (height * 0.5 * model:GetScale() / orb.Base)
end

local function stopPop(model: Model)
	local pop = pops[model]
	if pop then
		model:ScaleTo(pop.Base)
		pops[model] = nil
	end
end

-- Vira orbe (idempotente). center = centro do corpo agora; height = altura do modelo.
function BenchOrbs.stow(model: Model, owner: number, root: (Model) -> BasePart?, center: Vector3, height: number, mine: boolean)
	local orb = orbs[model]
	if orb then
		if orb.Phase == "Out" then
			-- Voltou para a reserva antes de pousar: o orbe retoma a órbita de onde está.
			orb.Phase, orb.Start, orb.From, orb.OnLand = "In", os.clock(), orb.Pos, nil
		end
		return
	end
	-- Tamanho do orbe saindo do corpo / chegando ao chão (perto da câmera, grande demais ofusca).
	local big = math.clamp(height * 0.3, 1, 1.7)
	stopPop(model)
	orb = makeOrb(model, owner, root, center, big, mine)
	orbs[model] = orb
	model:SetAttribute("Benched", true)
	setSize(orb, 0.12)
	Audio.playAt("DodgeWhoosh", center, { volume = if mine then 0.36 else 0.17, pitch = 1.34 })
end

-- Fim da reserva: o orbe voa até `to` (posição no chão) e o Runan reaparece lá.
function BenchOrbs.release(model: Model, to: Vector3, onLand: (() -> ())?)
	local orb = orbs[model]
	if not orb or orb.Phase == "Out" then
		return
	end
	endShrink(orb)
	orb.Phase, orb.Start, orb.From, orb.To, orb.OnLand = "Out", os.clock(), orb.Pos, to, onLand
end

local function finish(orb: Orb)
	endShrink(orb)
	orbs[orb.Model] = nil
	hide(orb, false)
	orb.Core:Destroy()
end

function BenchOrbs.clear(model: Model)
	stopPop(model)
	local orb = orbs[model]
	if orb then finish(orb) end
end

local function reveal(orb: Orb, at: Vector3)
	local color = if orb.Fainted then FAINT_COLOR else orb.Color
	local motes = orb.Sparkle:Clone()
	motes.Enabled = false
	motes.Speed = NumberRange.new(5, 11)
	motes.Size = NumberSequence.new(0.65, 0)
	motes.Acceleration = -Vector3.yAxis * 12
	local origin = Instance.new("Attachment")
	origin.Parent = workspace.Terrain
	origin.WorldPosition = at
	motes.Parent = origin
	motes:Emit(9)
	Debris:AddItem(origin, 1)
	finish(orb)
	pops[orb.Model] = { Start = os.clock(), Base = orb.Base }
	orb.Model:ScaleTo(orb.Base * 0.32)
	Juice.burst(at, color, 7, "star", 0.9)
	Audio.playAt("Sparkle", at, { volume = if orb.Mine then 0.55 else 0.23, pitch = 0.94 })
end

-- Saída imediata (troca em luta): o orbe estoura onde está e devolve esse ponto.
function BenchOrbs.burst(model: Model): Vector3?
	local orb = orbs[model]
	if not orb then
		return nil
	end
	local at = orb.Pos
	reveal(orb, at)
	return at
end

-- Onde o corpo escondido deve ficar: embaixo do orbe (ou no ponto de pouso, saindo). nil = não é orbe.
function BenchOrbs.anchor(model: Model): Vector3?
	local orb = orbs[model]
	if not orb then
		return nil
	end
	return if orb.Phase == "Out" then orb.To else orb.Pos
end

-- Peça visível do orbe (feixes e efeitos que precisam mirar o Runan enquanto ele é orbe).
function BenchOrbs.part(model: Model): BasePart?
	local orb = orbs[model]
	return if orb then orb.Core else nil
end

function BenchOrbs.has(model: Model): boolean
	return orbs[model] ~= nil
end

-- Orbe na reserva (entrando ou girando), ainda sem ordem de pousar.
function BenchOrbs.held(model: Model): boolean
	local orb = orbs[model]
	return orb ~= nil and orb.Phase ~= "Out"
end

function BenchOrbs.step(dt: number)
	local t = os.clock()
	for model, pop in pops do
		local a = math.min((t - pop.Start) / 0.27, 1)
		if a >= 1 or not model.Parent then
			stopPop(model)
		else
			local e = TweenService:GetValue(a, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
			model:ScaleTo(pop.Base * (0.32 + 0.68 * e))
		end
	end
	for model, orb in orbs do
		if not model.Parent then
			finish(orb)
			continue
		end
		local isFainted = fainted(model)
		if isFainted ~= orb.Fainted then
			orb.Fainted = isFainted
			paint(orb)
		end
		-- A placa de vida e outras coisas podem ter sido religadas: o corpo segue escondido.
		for d in orb.Hidden do
			if d.Parent and (d :: any).Enabled then
				(d :: any).Enabled = false
			end
		end
		local goal = orbitPoint(orb, t)
		local small = if orb.Fainted then ORB_SIZE * 1.16 else ORB_SIZE
		if orb.Phase == "In" then
			local a = math.clamp((t - orb.Start) / IN_TIME, 0, 1)
			local e = TweenService:GetValue(a, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
			local target = goal or orb.From
			orb.Pos = orb.From:Lerp(target, e) + Vector3.yAxis * math.sin(a * math.pi) * 1.6
			local u = math.min(a / 0.52, 1)
			if orb.Flash then
				model:ScaleTo(orb.Base * (1 - 0.9 * u * u))
				orb.Flash.FillTransparency = 0.65 * (1 - u)
				-- No máximo nove pares, mesmo em telas de 144 Hz.
				if u >= orb.NextMote then
					orb.NextMote = u + 0.12
					for i, dust in orb.Spiral do
						local arm = dust.Parent :: Attachment
						local angle = u * 7 + i * math.pi
						arm.Position = Vector3.new(math.cos(angle), u - 0.5, math.sin(angle)) * orb.BigSize * (1 - u)
						dust:Emit(1)
					end
				end
				if u >= 1 then endShrink(orb) end
			end
			setSize(orb, (0.12 + (orb.BigSize - 0.12) * u) * (1 - e) + small * e, 1 - 0.28 * math.sin(a * 2 * math.pi))
			if a >= 1 then
				orb.Phase = "Held"
				setSize(orb, small)
			end
		elseif orb.Phase == "Held" then
			if goal then
				-- Desmaiado vai arrastado atrás da órbita.
				orb.Pos = orb.Pos:Lerp(goal, 1 - math.exp(-dt * (if orb.Fainted then 3.5 else 10)))
			end
			-- Respira devagar (desmaiado não pulsa).
			local pulse = if orb.Fainted then .035 * math.sin(t * 2.4 + orb.Start) else math.sin(t * 4 + orb.Start) * 0.06
			setSize(orb, small * (1 + pulse))
		else
			local to = orb.To :: Vector3
			local land = to + Vector3.yAxis * math.max(orb.BigSize * 0.6, 0.8)
			local a = math.clamp((t - orb.Start) / OUT_TIME, 0, 1)
			local e = TweenService:GetValue(a, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			orb.Pos = orb.From:Lerp(land, e) + Vector3.yAxis * math.sin(a * math.pi) * 2
			setSize(orb, small + (orb.BigSize - small) * e)
			if a >= 1 then
				local onLand = orb.OnLand
				reveal(orb, land)
				Juice.burst(to + Vector3.yAxis * 0.3, Color3.fromRGB(213, 199, 164), 6, "dust", 0.8)
				Juice.shockwave(to, if orb.Fainted then FAINT_COLOR else orb.Color, 3.6)
				if onLand then
					onLand()
				end
				continue
			end
		end
		local camera = workspace.CurrentCamera
		local distance = if camera then (camera.CFrame.Position - orb.Pos).Magnitude else 10
		local fade = math.clamp((4.5 - distance) / 3, 0, 1)
		orb.Core.CFrame = CFrame.new(orb.Pos)
		orb.Shell.CFrame = orb.Core.CFrame
		if orb.Face then Soul.step(orb.Face, orb.Fainted and orb.Phase == "Held" and fade == 0, camera, t+orb.Start, distance) end
		orb.Core.LocalTransparencyModifier = fade
		orb.Shell.LocalTransparencyModifier = fade
		orb.Dizzy.Enabled = orb.Fainted and fade == 0
		orb.Fumes.Enabled = orb.Fainted and fade == 0
		orb.Light.Enabled = orb.Mine and not orb.Fainted and fade == 0
		orb.Trail.Enabled = fade == 0
		orb.Sparkle.Enabled = fade == 0 and not orb.Fainted
	end
end

return BenchOrbs
