--!strict
-- Montaria do Domador: o Disco Rúnico (Config.Mount; decisão do dono, 19/12/2026).
-- O servidor (MountService) marca quem está montado (atributo "Mounted" no Player). Aqui:
--   * cada cliente desenha o disco embaixo de TODO jogador montado (peças locais, ancoradas,
--     movidas por BulkMoveTo): placa de vidro escuro, aro neon, runas girando em cima e embaixo,
--     halo, cristais em órbita com rastro, coração de luz, motes caindo, rastro de vento e um selo
--     rúnico projetado no chão;
--   * conjurar: selo no chão que se expande, coluna de luz, o disco sobe girando e cresce com mola;
--     dispensar: o disco encolhe e estoura em faíscas;
--   * o próprio jogador: sobe Config.Mount.Lift (HipHeight), pose de surfe e zumbido que
--     acompanha a velocidade. A velocidade fica no MovementController.
-- Entrada: Z / DPad ↓ / botão no menu do HUD. Fora de luta; ao entrar em luta o servidor desmonta.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Locale = require(Shared.Locale)
local Build = require(script.Parent.Parent.UI.Build)
local Theme = require(script.Parent.Parent.UI.Theme)
local Audio = require(script.Parent.Parent.Lib.Audio)
local Juice = require(script.Parent.Parent.Lib.Juice)
local MountPose = require(script.Parent.Parent.Lib.MountPose)
local Commands = require(script.Parent.Parent.Lib.Commands)
local HudController = require(script.Parent.HudController)
local NotifyController = require(script.Parent.NotifyController)

local MountController = {}

local Mount = Config.Mount
local PFX = Juice.PFX
local localPlayer = Players.LocalPlayer
local WHITE = Color3.new(1, 1, 1)
local DIAMETER = Mount.Radius * 2
local SUMMON_TIME = 0.55
local DISMISS_TIME = 0.32

local function bright(c: Color3, k: number): Color3
	return Color3.new(c.R * k, c.G * k, c.B * k)
end

local function part(props: { [string]: any }): BasePart
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	for k, v in props do
		(p :: any)[k] = v
	end
	return p
end

local function decal(parent: Instance, texture: string, face: Enum.NormalId, color: Color3, transparency: number): Decal
	local d = Instance.new("Decal")
	d.Texture = texture
	d.Face = face
	d.Color3 = color
	d.Transparency = transparency
	d.Parent = parent
	return d
end

-- Peça do disco: tamanho e posição relativos ao centro (topo da placa = y 0), escalados juntos.
type Piece = { Part: BasePart, Size: Vector3, Offset: CFrame, Spin: number?, Orbit: number? }

type Rider = {
	Player: Player,
	Character: Model,
	Root: BasePart,
	Humanoid: Humanoid,
	BaseHip: number,
	Model: Model,
	Pieces: { Piece },
	Shards: { Piece },
	Seal: BasePart,
	SealDecal: Decal,
	Light: PointLight,
	Motes: ParticleEmitter,
	Wakes: { Trail },
	State: string, -- "in" | "ride" | "out"
	Since: number,
	Scale: number,
	Yaw: number,
	YawRate: number,
	Roll: number,
	Pitch: number,
	Spin: number,
	NextRay: number,
	GroundY: number?,
	Rig: MountPose.Rig,
	Speed: number,
	Drive: number,
	Boost: number,
	Air: number,
	Impact: number,
	Fall: number,
	Boosting: boolean,
	NextPulse: number,
}

local riders: { [Player]: Rider } = {}
local folder: Folder
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.RespectCanCollide = true

-- Estado do próprio jogador.
local own: { Humanoid: Humanoid, Base: number, Hum: AudioPlayer? }? = nil
local button: ImageButton? = nil
local buttonRing: ImageLabel? = nil

local function isMounted(player: Player): boolean
	return player:GetAttribute("Mounted") == true
end

local function build(player: Player): (Model, { Piece }, { Piece }, BasePart, Decal, PointLight, ParticleEmitter, { Trail })
	local model = Instance.new("Model")
	model.Name = `RuneDisc_{player.UserId}`
	local pieces: { Piece } = {}
	local function add(p: BasePart, offset: CFrame, spin: number?): Piece
		p.Parent = model
		local piece: Piece = { Part = p, Size = p.Size, Offset = offset, Spin = spin }
		table.insert(pieces, piece)
		return piece
	end
	local turn = CFrame.Angles(0, 0, math.pi / 2) -- cilindro deitado (eixo X vira Y)

	-- Centro invisível: carrega luz, motes e os rastros.
	local pivot = part({ Name = "Pivot", Size = Vector3.new(0.2, 0.2, 0.2), Transparency = 1 })
	add(pivot, CFrame.new(0, -0.3, 0))
	-- Placa: vidro escuro, com o aro neon um pouco maior por baixo (vira o contorno brilhante).
	add(part({
		Name = "Plate", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, DIAMETER, DIAMETER),
		Material = Enum.Material.Glass, Color = Color3.fromRGB(34, 22, 72), Transparency = 0.12, Reflectance = 0.15,
	}), CFrame.new(0, -0.15, 0) * turn)
	add(part({
		Name = "Rim", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.16, DIAMETER + 0.32, DIAMETER + 0.32),
		Material = Enum.Material.Neon, Color = Mount.Color,
	}), CFrame.new(0, -0.22, 0) * turn)
	add(part({
		Name = "Underglow", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.06, DIAMETER - 0.7, DIAMETER - 0.7),
		Material = Enum.Material.Neon, Color = Mount.Glow, Transparency = 0.35,
	}), CFrame.new(0, -0.34, 0) * turn)
	-- Coração: cristal de luz embaixo do centro.
	add(part({
		Name = "Heart", Shape = Enum.PartType.Ball, Size = Vector3.one * 0.75,
		Material = Enum.Material.Neon, Color = Mount.Glow:Lerp(WHITE, 0.35),
	}), CFrame.new(0, -0.45, 0))
	-- Runas: círculo ritual girando por cima (visto pelo jogador) e por baixo (visto pelos outros).
	local runesTop = part({ Name = "Runes", Size = Vector3.new(DIAMETER * 0.9, 0.02, DIAMETER * 0.9), Transparency = 1 })
	decal(runesTop, PFX.ritual, Enum.NormalId.Top, bright(Mount.Glow, 1.6), 0.1)
	add(runesTop, CFrame.new(0, 0.012, 0), 0.9)
	local runesUnder = part({ Name = "RunesUnder", Size = Vector3.new(DIAMETER * 0.86, 0.02, DIAMETER * 0.86), Transparency = 1 })
	decal(runesUnder, PFX.ritual, Enum.NormalId.Bottom, bright(Mount.Color, 1.7), 0.05)
	add(runesUnder, CFrame.new(0, -0.39, 0), -0.7)
	-- Halo: anel fino girando ao contrário, mais largo que o disco.
	local halo = part({ Name = "Halo", Size = Vector3.new(DIAMETER * 1.34, 0.02, DIAMETER * 1.34), Transparency = 1 })
	decal(halo, PFX.ring, Enum.NormalId.Top, bright(Mount.Color, 1.5), 0.3)
	decal(halo, PFX.ring, Enum.NormalId.Bottom, bright(Mount.Color, 1.5), 0.3)
	add(halo, CFrame.new(0, -0.2, 0), -1.5)

	-- Cristais em órbita, com rastro.
	local shards: { Piece } = {}
	for i = 1, 3 do
		local shard = part({
			Name = `Shard{i}`, Size = Vector3.new(0.24, 0.6, 0.24), Material = Enum.Material.Neon,
			Color = Mount.Glow:Lerp(WHITE, 0.25),
		})
		local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
		a0.Position, a1.Position = Vector3.new(0, 0.18, 0), Vector3.new(0, -0.18, 0)
		a0.Parent, a1.Parent = shard, shard
		local trail = Instance.new("Trail")
		trail.Attachment0, trail.Attachment1 = a0, a1
		trail.FaceCamera = true
		trail.Lifetime = 0.22
		trail.LightEmission = 1
		trail.WidthScale = NumberSequence.new(1, 0)
		trail.Transparency = NumberSequence.new(0.2, 1)
		trail.Color = ColorSequence.new(WHITE, Mount.Color)
		trail.Parent = shard
		local piece = add(shard, CFrame.identity)
		piece.Orbit = (i - 1) * math.pi * 2 / 3
		table.insert(shards, piece)
	end

	local light = Instance.new("PointLight")
	light.Color = Mount.Glow
	light.Range = 12
	light.Brightness = 1.6
	light.Shadows = false
	light.Parent = pivot

	-- Motes: faíscas que caem do disco (mais com velocidade).
	local motesAt = Instance.new("Attachment")
	motesAt.Parent = pivot
	local motes = Instance.new("ParticleEmitter")
	motes.Texture = PFX.sparkle
	motes.Color = ColorSequence.new(Mount.Glow, Mount.Color)
	motes.LightEmission = 1
	motes.LightInfluence = 0
	motes.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
	motes.Transparency = NumberSequence.new(0.1, 1)
	motes.Lifetime = NumberRange.new(0.5, 0.9)
	motes.Speed = NumberRange.new(0.5, 2)
	motes.SpreadAngle = Vector2.new(180, 180)
	motes.Acceleration = Vector3.new(0, -5, 0)
	motes.Shape = Enum.ParticleEmitterShape.Disc
	motes.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	motes.Rate = 6
	motes.Parent = motesAt

	-- Rastro de vento nas duas bordas do disco.
	local wakes: { Trail } = {}
	for _, side in { -1, 1 } do
		local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
		a0.Position = Vector3.new(side * Mount.Radius * 0.92, 0.12, 0.4)
		a1.Position = Vector3.new(side * Mount.Radius * 0.92, -0.12, 0.4)
		a0.Parent, a1.Parent = pivot, pivot
		local trail = Instance.new("Trail")
		trail.Attachment0, trail.Attachment1 = a0, a1
		trail.Lifetime = 0.25
		trail.FaceCamera = true
		trail.LightEmission = 1
		trail.MinLength = 0.05
		trail.WidthScale = NumberSequence.new(1, 0.2)
		trail.Transparency = NumberSequence.new(0.15, 1)
		trail.Color = ColorSequence.new(Mount.Glow, Mount.Color)
		trail.Enabled = false
		trail.Parent = pivot
		table.insert(wakes, trail)
	end

	-- Selo no chão, embaixo do disco (some com a altura).
	local seal = part({ Name = "GroundSeal", Size = Vector3.new(DIAMETER * 1.15, 0.02, DIAMETER * 1.15), Transparency = 1 })
	local sealDecal = decal(seal, PFX.ritual, Enum.NormalId.Top, bright(Mount.Color, 1.5), 1)
	seal.Parent = model

	model.Parent = folder
	return model, pieces, shards, seal, sealDecal, light, motes, wakes
end

-- Altura da sola: pelos pés de verdade (vale para todos, mesmo sem saber o HipHeight do outro
-- cliente). Mede no plano inclinado para manter as duas solas apoiadas nas curvas.
local FEET = { "LeftFoot", "RightFoot", "Left Leg", "Right Leg" }
local function feetY(r: Rider, normal: Vector3?): number
	local root = r.Root
	local up = normal or Vector3.yAxis
	local bottom = math.huge
	for _, name in FEET do
		local foot = r.Character:FindFirstChild(name)
		if foot and foot:IsA("BasePart") then
			local sole = foot.Position - foot.CFrame.UpVector * foot.Size.Y / 2
			bottom = math.min(bottom, (sole - root.Position):Dot(up) / up.Y)
		end
	end
	return root.Position.Y + (if bottom < math.huge then bottom else -r.BaseHip - root.Size.Y / 2)
end

local function burstAt(r: Rider, summon: boolean)
	local pos = Vector3.new(r.Root.Position.X, feetY(r), r.Root.Position.Z)
	local mine = r.Player == localPlayer
	if summon then
		Juice.burst(pos, Mount.Glow, 14, "star", 0.8)
		Juice.burst(pos, Mount.Color, 10, "spark", 0.9)
		Juice.column(pos - Vector3.yAxis * Mount.Lift, 9, Mount.Color, 2.4)
		-- Selo de conjuração: abre no chão e some.
		local ground = r.GroundY or (pos.Y - Mount.Lift)
		local flash = part({ Name = "SummonSeal", Size = Vector3.new(1, 0.02, 1), Transparency = 1 })
		local d = decal(flash, PFX.ritual, Enum.NormalId.Top, bright(Mount.Glow, 1.8), 0)
		flash.CFrame = CFrame.new(pos.X, ground + 0.06, pos.Z)
		flash.Parent = Juice.folder()
		TweenService:Create(flash, TweenInfo.new(0.6, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
			Size = Vector3.new(DIAMETER * 2.6, 0.02, DIAMETER * 2.6),
			CFrame = flash.CFrame * CFrame.Angles(0, math.pi * 0.6, 0),
		}):Play()
		local fade = TweenService:Create(d, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 1 })
		fade.Completed:Once(function()
			flash:Destroy()
		end)
		fade:Play()
		if mine then
			Audio.play("EggShimmer", { pitch = 1.3, volume = 0.8 })
			Audio.play("DodgeWhoosh", { pitch = 0.75, volume = 0.8 })
			Juice.fovPunch(5, 0.35)
			Juice.shake(0.12)
		else
			Audio.playAt("EggShimmer", pos, { pitch = 1.3, volume = 0.6 })
		end
	else
		Juice.burst(pos, Mount.Glow, 16, "spark", 0.8)
		Juice.burst(pos, Mount.Color, 8, "specs", 0.8)
		if mine then
			Audio.play("Sparkle", { pitch = 0.8, volume = 0.9 })
			Audio.play("DodgeWhoosh", { pitch = 1.25, volume = 0.5 })
			Juice.fovPunch(-3, 0.25)
		else
			Audio.playAt("Sparkle", pos, { pitch = 0.8, volume = 0.7 })
		end
	end
end

local function removeRider(player: Player)
	local r = riders[player]
	if r then
		riders[player] = nil
		r.Rig.connection:Disconnect()
		MountPose.restore(r.Rig)
		r.Model:Destroy()
	end
end

local function addRider(player: Player)
	if riders[player] then
		local r = riders[player]
		if r.State == "out" then
			r.State, r.Since = "ride", os.clock() - SUMMON_TIME
		end
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not root or not humanoid or humanoid.Health <= 0 then
		return
	end
	local base = if player == localPlayer and own then own.Base else humanoid.HipHeight
	local model, pieces, shards, seal, sealDecal, light, motes, wakes = build(player)
	local _, yaw = root.CFrame:ToOrientation()
	local r: Rider = {
		Player = player, Character = character, Root = root, Humanoid = humanoid, BaseHip = base,
		Model = model, Pieces = pieces, Shards = shards, Seal = seal, SealDecal = sealDecal, Light = light,
		Motes = motes, Wakes = wakes, State = "in", Since = os.clock(), Scale = 0.01,
		Yaw = yaw, YawRate = 0, Roll = 0, Pitch = 0, Spin = 0, NextRay = 0, GroundY = nil,
		Rig = MountPose.bind(character, humanoid), Speed = 0, Drive = 0, Boost = 0, Air = 0,
		Impact = 0, Fall = 0, Boosting = false, NextPulse = 0,
	}
	riders[player] = r
	burstAt(r, true)
end

-- Mola de entrada: passa um pouco de 1 e assenta.
local function springIn(t: number): number
	local c1, c3 = 1.9, 2.9
	local x = math.clamp(t, 0, 1)
	return 1 + c3 * (x - 1) ^ 3 + c1 * (x - 1) ^ 2
end

-- Onda horizontal no pouso/freada e vertical ao romper a velocidade de cruzeiro.
local function pulse(r: Rider, vertical: boolean, strength: number)
	local root = r.Root
	local pos = Vector3.new(root.Position.X, feetY(r), root.Position.Z)
	local ring = part({ Name = "RuneWave", Size = Vector3.new(3, 0.02, 3), Transparency = 1 })
	ring.CFrame = if vertical then CFrame.lookAt(pos + Vector3.yAxis, pos + Vector3.yAxis + root.CFrame.LookVector)
		* CFrame.Angles(math.pi / 2, 0, 0) else CFrame.new(pos)
	local color = if vertical then Mount.Glow else Mount.Color
	local top = decal(ring, PFX.ring, Enum.NormalId.Top, bright(color, 1.8), 0.12)
	local bottom = decal(ring, PFX.ring, Enum.NormalId.Bottom, bright(color, 1.8), 0.12)
	ring.Parent = Juice.folder()
	local info = TweenInfo.new(0.38, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local size = DIAMETER * (1.35 + strength)
	TweenService:Create(ring, info, { Size = Vector3.new(size, 0.02, size) }):Play()
	TweenService:Create(top, info, { Transparency = 1 }):Play()
	local fade = TweenService:Create(bottom, info, { Transparency = 1 })
	fade.Completed:Once(function() ring:Destroy() end)
	fade:Play()
	Juice.burst(pos, color, math.ceil(12 * strength), "spark", 0.8)
	if not vertical and r.Player == localPlayer then
		Audio.play("DodgeWhoosh", { pitch = 0.68, volume = 0.42 * strength })
		Juice.shake(0.1 * strength)
	end
end

local moves: { BasePart } = {}
local frames: { CFrame } = {}

local function step(r: Rider, now: number, dt: number): boolean
	if not r.Root.Parent or not r.Character.Parent or r.Humanoid.Health <= 0 then
		return false
	end
	local age = now - r.Since
	local scale, rise
	if r.State == "in" then
		local t = age / SUMMON_TIME
		scale = math.max(0.01, springIn(t))
		rise = (1 - math.clamp(t * 1.4, 0, 1)) ^ 2 * Mount.Lift
		if t >= 1 then
			r.State = "ride"
		end
	elseif r.State == "out" then
		local t = age / DISMISS_TIME
		if t >= 1 then
			return false
		end
		scale = if t < 0.25 then 1 + t * 0.6 else 1.15 * (1 - (t - 0.25) / 0.75) ^ 2
		rise = 0
	else
		scale, rise = 1, 0
	end
	scale = math.max(scale, 0.01)

	-- Inclinação: frente sobe com a velocidade, inclina para dentro nas curvas.
	local root = r.Root
	local _, yaw = root.CFrame:ToOrientation()
	local dyaw = (yaw - r.Yaw + math.pi) % (math.pi * 2) - math.pi
	r.Yaw = yaw
	local rate = if dt > 0 then dyaw / dt else 0
	r.YawRate += (rate - r.YawRate) * (1 - math.exp(-dt * 8))
	local vel = root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
	local speed = vel.Magnitude
	local forward = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	local fwdSpeed = if forward.Magnitude > 0 then vel:Dot(forward.Unit) else 0
	local fast = math.clamp(speed / Mount.BoostSpeed, 0, 1)
	local previous = r.Speed
	r.Speed += (fast - previous) * (1 - math.exp(-dt * 8))
	r.Drive = math.clamp((fast - previous) * 1.8, -1, 1)
	local airborne = r.Humanoid.FloorMaterial == Enum.Material.Air
	local vy = root.AssemblyLinearVelocity.Y
	r.Air += ((if airborne then 1 else 0) - r.Air) * (1 - math.exp(-dt * 12))
	r.Impact *= math.exp(-dt * 9)
	local boosting = speed > (if r.Boosting then Mount.Speed + 2 else Mount.BoostSpeed - 4)
	local landing = not airborne and r.Fall > 19
	local brake = not airborne and fast < 0.18 and previous > 0.48
	if r.State == "ride" and now >= r.NextPulse then
		if landing or brake then
			r.Impact = if landing then math.min(1, r.Fall / 54) else 0.55
			pulse(r, false, r.Impact)
			r.NextPulse = now + 0.38
		elseif boosting and not r.Boosting then
			pulse(r, true, 1)
			r.NextPulse = now + 0.38
		end
	end
	r.Fall = if airborne then math.max(r.Fall, -vy) else 0
	r.Boosting = boosting
	r.Boost += ((if boosting then 1 else 0) - r.Boost) * (1 - math.exp(-dt * 10))
	local targetPitch = math.rad(5 * math.clamp(fwdSpeed / Mount.BoostSpeed, -0.5, 1)
		+ 9 * r.Drive + 10 * r.Air * math.clamp(vy / 45, -1, 1) + math.sin(now * 2.7))
	local targetRoll = math.clamp(r.YawRate * 0.09, -math.rad(14), math.rad(14)) * r.Speed
	local k = 1 - math.exp(-dt * 7)
	r.Pitch += (targetPitch - r.Pitch) * k
	r.Roll += (targetRoll - r.Roll) * k
	r.Spin += dt * (0.8 + r.Speed * 2.4 + 3 * r.Boost)

	local rotation = CFrame.Angles(0, yaw, 0) * CFrame.Angles(r.Pitch, 0, r.Roll)
	local fy = feetY(r, rotation.UpVector) - rise
	local center = CFrame.new(root.Position.X, fy, root.Position.Z) * rotation

	table.clear(moves)
	table.clear(frames)
	local sizeChanged = math.abs(scale - r.Scale) > 1e-3
	r.Scale = scale
	for _, piece in r.Pieces do
		local p = piece.Part
		if piece.Orbit then
			local theta = piece.Orbit + now * 1.1 + r.Spin
			local radius = (Mount.Radius + 0.6 + r.Boost * 0.55 + r.Impact) * scale
			local bob = math.sin(now * 3 + piece.Orbit * 2) * 0.22
			local pos = center:PointToWorldSpace(Vector3.new(math.cos(theta) * radius, -0.05 + bob, math.sin(theta) * radius))
			table.insert(moves, p)
			table.insert(frames, CFrame.new(pos) * CFrame.Angles(now * 2.5, theta, math.rad(45)))
		else
			local offset = piece.Offset
			local scaled = CFrame.new(offset.Position * scale) * offset.Rotation
			if piece.Spin then
				scaled = CFrame.new(scaled.Position) * CFrame.Angles(0, r.Spin * piece.Spin, 0) * offset.Rotation
			end
			table.insert(moves, p)
			table.insert(frames, center * scaled)
		end
		if sizeChanged then
			p.Size = piece.Size * scale
		end
	end
	workspace:BulkMoveTo(moves, frames, Enum.BulkMoveMode.FireCFrameChanged)

	-- Selo no chão (o raio do chão não pega o próprio disco nem personagens).
	if now >= r.NextRay then
		r.NextRay = now + 0.1
		rayParams.FilterDescendantsInstances = { folder, Juice.folder(), r.Character }
		local hit = workspace:Raycast(root.Position, Vector3.new(0, -(r.BaseHip + Mount.Lift + 14), 0), rayParams)
		r.GroundY = if hit and hit.Normal.Y > 0.7 then hit.Position.Y else nil
	end
	local gy = r.GroundY
	if gy then
		local gap = math.max(0, fy - gy)
		local pulse = 1 + math.sin(now * 3.2) * 0.05
		local s = DIAMETER * 1.15 * scale * pulse
		r.Seal.Size = Vector3.new(s, 0.02, s)
		r.Seal.CFrame = CFrame.new(root.Position.X, gy + 0.05, root.Position.Z) * CFrame.Angles(0, -r.Spin * 0.6, 0)
		r.SealDecal.Transparency = math.clamp(0.42 + (gap - Mount.Lift) / 9, 0.42, 1)
	else
		r.SealDecal.Transparency = 1
	end

	r.Light.Brightness = (1.3 + fast + r.Boost + 3 * r.Impact + math.sin(now * 5) * 0.15) * math.min(scale, 1)
	r.Motes.Rate = if r.State == "out" then 0 else 5 + fast * 30
	local wake = speed > 6 and r.State ~= "out"
	for _, trail in r.Wakes do
		trail.Enabled = wake
		trail.Lifetime = 0.16 + 0.13 * r.Speed + 0.18 * r.Boost
	end
	return true
end

-- ===== Jogador local =====

local function setOwn(mounted: boolean)
	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if mounted then
		if own or not humanoid then
			return
		end
		local state = { Humanoid = humanoid, Base = humanoid.HipHeight, Hum = nil :: AudioPlayer? }
		own = state
		TweenService:Create(humanoid, TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			HipHeight = state.Base + Mount.Lift,
		}):Play()
		state.Hum = Audio.loop("CaptureStart")
	else
		local state = own
		if not state then
			return
		end
		own = nil
		if state.Humanoid.Parent then
			TweenService:Create(state.Humanoid, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				HipHeight = state.Base,
			}):Play()
		end
		if state.Hum then
			state.Hum:Destroy()
		end
	end
end

local function refreshButton()
	local b, ring = button, buttonRing
	if not b or not ring then
		return
	end
	local on = isMounted(localPlayer)
	ring.Visible = on
	local icon = b:FindFirstChild("Icon") :: ImageLabel?
	if icon then
		icon.ImageColor3 = if on then Theme.Gold else WHITE
	end
end

local function blockedReason(): string?
	if localPlayer:GetAttribute("BattleTarget") ~= nil then
		return "mount.noBattle"
	end
	if localPlayer:GetAttribute("TamerDown") or localPlayer:GetAttribute("PortalTravel") or localPlayer:GetAttribute("Cinema") then
		return "mount.notNow"
	end
	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return "mount.notNow"
	end
	return nil
end

local lastPress = 0
function MountController.toggle()
	local now = os.clock()
	if now - lastPress < 0.25 then
		return
	end
	lastPress = now
	if isMounted(localPlayer) then
		Commands.mount(false)
		return
	end
	local reason = blockedReason()
	if reason then
		Audio.play("Error")
		if button then
			Build.shake(button)
		end
		NotifyController.show(Locale.t(reason), "error")
		return
	end
	if button then
		Build.pop(button, 0.25)
	end
	Commands.mount(true)
end

function MountController.isMounted(): boolean
	return isMounted(localPlayer)
end

-- ===== Ligações =====

local function onMountedChanged(player: Player)
	if isMounted(player) then
		if player == localPlayer then
			setOwn(true)
			refreshButton()
		end
		addRider(player)
	else
		if player == localPlayer then
			setOwn(false)
			refreshButton()
		end
		local r = riders[player]
		if r and r.State ~= "out" then
			burstAt(r, false)
			r.State, r.Since = "out", os.clock()
		end
	end
end

local function watchPlayer(player: Player)
	player:GetAttributeChangedSignal("Mounted"):Connect(function()
		onMountedChanged(player)
	end)
	player.CharacterRemoving:Connect(function()
		removeRider(player)
		if player == localPlayer then
			setOwn(false)
		end
	end)
	player.CharacterAdded:Connect(function(character)
		character:WaitForChild("HumanoidRootPart", 10)
		if isMounted(player) then
			onMountedChanged(player)
		end
	end)
	if isMounted(player) and player.Character then
		task.spawn(onMountedChanged, player)
	end
end

function MountController.Init()
	folder = Instance.new("Folder")
	folder.Name = "Mounts"
	folder.Parent = workspace

	-- Botão no menu do HUD (canto direito), com o selo da tecla e um anel girando quando montado.
	local b = HudController.addMenuButton("Mount", "BranchArcane", "Z", 30, MountController.toggle)
	button = b
	local ring = Build.new("ImageLabel", {
		Name = "ActiveRing", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1.45, 1.45), BackgroundTransparency = 1, Image = PFX.ring,
		ImageColor3 = Theme.Gold, ImageTransparency = 0.15, ZIndex = 2, Visible = false, Parent = b,
	}) :: ImageLabel
	buttonRing = ring
	-- Some na luta junto com o resto do menu? O menu já some; aqui só garantimos o estado visual.
	b:SetAttribute("TooltipKey", "mount.button")

	local inputs = ReplicatedStorage:FindFirstChild("Inputs") or Build.new("Folder", { Name = "Inputs", Parent = ReplicatedStorage })
	local context = Build.new("InputContext", { Name = "MountContext", Priority = 100, Parent = inputs })
	local action = Build.new("InputAction", { Name = "Mount", Parent = context })
	Build.new("InputBinding", { Name = "Keyboard", KeyCode = Enum.KeyCode.Z, Parent = action })
	Build.new("InputBinding", { Name = "Gamepad", KeyCode = Enum.KeyCode.DPadDown, Parent = action })
	action.Pressed:Connect(function()
		if game:GetService("UserInputService"):GetFocusedTextBox() then
			return
		end
		MountController.toggle()
	end)
end

function MountController.Start()
	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	Players.PlayerRemoving:Connect(removeRider)

	-- Cenas (ovo, portal) e desmaio: desce do disco.
	localPlayer:GetAttributeChangedSignal("Cinema"):Connect(function()
		if localPlayer:GetAttribute("Cinema") and isMounted(localPlayer) then
			Commands.mount(false)
		end
	end)

	RunService.PreAnimation:Connect(function()
		for _, r in riders do MountPose.restore(r.Rig) end
	end)
	RunService.PreSimulation:Connect(function()
		local now = os.clock()
		for _, r in riders do
			local age = now - r.Since
			local weight = math.clamp(if r.State == "out" then 1 - age / 0.18 else age / 0.22, 0, 1)
			local summon = if r.State == "in" then math.sin(math.pi * math.min(age / SUMMON_TIME, 1)) else 0
			MountPose.apply(r.Rig, weight, r.Pitch, r.Roll, r.Speed, r.Boost, r.Drive,
				r.Air, r.Impact + summon, now)
		end
	end)

	local last = os.clock()
	RunService.PreRender:Connect(function()
		local now = os.clock()
		local dt = math.min(now - last, 0.1)
		last = now
		for player, r in riders do
			if not step(r, now, dt) then
				removeRider(player)
			end
		end
		if buttonRing and buttonRing.Visible then
			buttonRing.Rotation = (now * 70) % 360
		end
		local state = own
		if state and state.Hum then
			local root = state.Humanoid.RootPart
			local speed = if root then (root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)).Magnitude else 0
			local fast = math.clamp(speed / Mount.BoostSpeed, 0, 1)
			state.Hum.PlaybackSpeed = 0.45 + fast * 0.45
			state.Hum.Volume = if Audio.enabled then 0.05 + fast * 0.07 else 0
		end
	end)
end

return MountController
