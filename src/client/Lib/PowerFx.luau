--!strict
-- Efeitos dos poderes das espécies (docs/PODERES.md): raio, erupção, maldição, chuva, zona, invocação,
-- cura no tempo e os status do selvagem (atributos St* do modelo, escritos pelo CombatService).
-- Só visual: o servidor decide dano, status e tempos. Os tempos dos contatos vêm de SkillLaunch.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local Locale = require(game:GetService("ReplicatedStorage").Shared.Locale)
local Juice = require(script.Parent.Juice)
local Audio = require(script.Parent.Audio)
local Fx = require(script.Parent.CombatParticles)
local EntranceFx = require(script.Parent.EntranceFx)
local Glyph = require(script.Parent.Parent.UI.SkillGlyph)
local Rx = require(script.Parent.ReactionFx)
local Art = require(script.Parent.Parent.UI.Art)
local Classes = require(game:GetService("ReplicatedStorage").Shared.Config.Classes)
local Styles = require(game:GetService("ReplicatedStorage").Shared.Config.CombatStyles)
local Shape = require(script.Parent.ShotShape)
local Skills = require(game:GetService("ReplicatedStorage").Shared.Config.Skills)
-- Os detalhes do visual vêm dos dados do poder (Drain, Ramp, Root, Mark, Detonate, Poison), não do id:
-- assim o mesmo poder serve a vários bichos e um poder novo não precisa de código aqui.
local function def(p: any): any
	return Skills.ById[p.Skill] or {}
end

local PowerFx = {}

local rgb = Color3.fromRGB
local white = Color3.new(1, 1, 1)
local ink = rgb(14, 22, 38)
local up = Vector3.yAxis
local key = NumberSequenceKeypoint.new
local seq = NumberSequence.new
local range = NumberRange.new

local POISON = rgb(150, 235, 90)
local SLOW = rgb(130, 200, 255)
local ROOT = rgb(160, 210, 80)
local VULN = rgb(190, 110, 255)
local MARK = rgb(255, 214, 92)
local HEAL = rgb(110, 255, 150)

-- Contexto montado pelo WorldFxController a cada evento.
export type Ctx = {
	Creature: Model?, -- criatura que lançou
	Height: number,
	Ground: Vector3?, -- chão sob a criatura
	From: Vector3?, -- onde o poder sai (meio do corpo)
	Wild: Model?,
	Base: Vector3?, -- chão sob o selvagem
	Radius: number,
	Target: Vector3?, -- centro do selvagem
	TargetHeight: number,
	Color: Color3,
	Mine: boolean,
	Follower: (id: string) -> (Vector3?, number), -- chão e altura de uma criatura pelo id
	Team: { { Pos: Vector3, Height: number } }, -- criaturas do dono do poder
}

local function near(pos: Vector3?): boolean
	local camera = workspace.CurrentCamera
	return pos ~= nil and (not camera or (camera.CFrame.Position - pos).Magnitude < 160)
end

local function part(shape: Enum.PartType, size: Vector3, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Shape = shape
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.Neon
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	return p
end

-- Disco no chão com textura (círculo mágico, sombra, nuvem).
local function disc(pos: Vector3, radius: number, texture: string, color: Color3, transparency: number?): (Part, Decal)
	local d = part(Enum.PartType.Cylinder, Vector3.new(0.1, radius * 2, radius * 2), color)
	d.Transparency = 1
	d.CFrame = CFrame.new(pos + up * 0.14) * CFrame.Angles(0, 0, math.rad(90))
	local decal = Instance.new("Decal")
	decal.Texture = texture
	decal.Face = Enum.NormalId.Right
	decal.Color3 = color
	decal.Transparency = transparency or 0
	decal.Parent = d
	d.Parent = Juice.folder()
	return d, decal
end

local function emitter(parent: Instance, texture: string, color: Color3): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Texture = texture
	e.Color = ColorSequence.new(color)
	e.LightEmission = 0.6
	e.LightInfluence = 0
	e.Rate = 0
	e.Rotation = range(0, 360)
	e.RotSpeed = range(-90, 90)
	e.Transparency = seq({ key(0, 1), key(0.15, 0.25), key(0.7, 0.45), key(1, 1) })
	e.Parent = parent
	return e
end

local function say(pos: Vector3, text: string, color: Color3, size: number?)
	Juice.worldText(pos, text, color, size)
end

-- Laço único de quadros para tudo que anda (raios, rochas, sementes, status).
local steps: { (now: number, dt: number) -> boolean } = {}
local loop: RBXScriptConnection? = nil
local function addStep(fn: (now: number, dt: number) -> boolean)
	table.insert(steps, fn)
	if loop then
		return
	end
	loop = RunService.Heartbeat:Connect(function(dt)
		local now = os.clock()
		for i = #steps, 1, -1 do
			local ok, finished = pcall(steps[i], now, dt)
			if not ok or finished then
				table.remove(steps, i)
			end
		end
	end)
end

-- Bolinha com rastro em arco de A até B (sementes, esporos, gotas de dreno).
local function lob(from: Vector3, to: () -> Vector3, color: Color3, size: number, duration: number, arc: number, onLand: (() -> ())?)
	local ball = part(Enum.PartType.Ball, Vector3.one * size, color:Lerp(white, 0.45))
	ball.Position = from
	local a0 = Instance.new("Attachment")
	a0.Position = up * size * 0.4
	a0.Parent = ball
	local a1 = Instance.new("Attachment")
	a1.Position = -up * size * 0.4
	a1.Parent = ball
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = a0, a1
	trail.Lifetime = 0.2
	trail.LightEmission = 1
	trail.FaceCamera = true
	trail.Color = ColorSequence.new(white, color)
	trail.Transparency = seq(0, 1)
	trail.Parent = ball
	ball.Parent = Juice.folder()
	local start = os.clock()
	addStep(function(now)
		local a = math.clamp((now - start) / duration, 0, 1)
		local goal = to()
		local p = from:Lerp(goal, a) + up * (math.sin(a * math.pi) * arc)
		ball.Position = p
		if a >= 1 then
			ball.Transparency = 1
			Debris:AddItem(ball, 0.25)
			if onLand then
				onLand()
			end
			return true
		end
		return false
	end)
end

-- ===================== Raio (Beam) =====================
type BeamFx = { Stop: (broken: boolean) -> (), Pulse: () -> (), To: () -> Vector3, From: () -> Vector3 }
local beams: { [string]: BeamFx } = {}

local function beam(p: any, ctx: Ctx)
	local creature, wild = ctx.Creature, ctx.Wild
	if not creature or not wild then
		return
	end
	local old = beams[p.CreatureId]
	if old then
		old.Stop(false)
	end
	local drain = (def(p).Drain or 0) > 0
	local color = if drain then rgb(176, 84, 255) else ctx.Color:Lerp(rgb(255, 244, 190), 0.35)
	local duration = if p.Surface then .35 else (p.Travel or 0) + ((p.Hits or 1) - 1) * (p.Interval or 0) + 0.25
	if p.Surface then
		require(script.Parent.SpellFx).surface(p.Surface,p.Normal,color,"Beam",false)
	end
	local grows = (def(p).Ramp or 0) > 0
	local a0 = Instance.new("Attachment")
	a0.Parent = workspace.Terrain
	local a1 = Instance.new("Attachment")
	a1.Parent = workspace.Terrain
	local function strand(colors: ColorSequence, transparency: number, segments: number): Beam
		local b = Instance.new("Beam")
		b.Attachment0, b.Attachment1 = a0, a1
		b.FaceCamera = true
		b.LightEmission = 1
		b.LightInfluence = 0
		b.Segments = segments
		b.Width0, b.Width1 = 0, 0
		b.Color = colors
		b.Transparency = seq(transparency)
		b.Parent = a0
		return b
	end
	local core = strand(ColorSequence.new(white, color:Lerp(white, 0.55)), 0, 1)
	local glow = strand(ColorSequence.new(color), 0.5, 12)
	local wisp = strand(ColorSequence.new(color:Lerp(white, 0.35), color), 0.2, 24)
	local wisp2 = strand(ColorSequence.new(color, color:Lerp(white, 0.35)), 0.3, 24)
	local orb = part(Enum.PartType.Ball, Vector3.one * 0.6, color:Lerp(white, 0.6))
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 16
	light.Brightness = 3
	light.Parent = orb
	orb.Parent = Juice.folder()
	local sparks = emitter(a1, Juice.PFX.sparkle, color:Lerp(white, 0.4))
	sparks.LightEmission = 1
	sparks.Rate = 50
	sparks.Lifetime = range(0.25, 0.45)
	sparks.Speed = range(8, 18)
	sparks.SpreadAngle = Vector2.new(80, 80)
	sparks.Size = seq({ key(0, 0.55), key(1, 0) })
	sparks.Transparency = seq(0, 1)
	local flare = emitter(a1, Juice.PFX.glow, color)
	flare.LightEmission = 1
	flare.Rate = 18
	flare.Lifetime = range(0.15, 0.22)
	flare.Size = seq({ key(0, 2.5), key(1, 4) })
	flare.Transparency = seq({ key(0, 0.3), key(1, 1) })
	local hitLight = Instance.new("PointLight")
	hitLight.Color = color
	hitLight.Range = 12
	hitLight.Brightness = 2.5
	hitLight.Parent = a1
	local owner = Players:GetPlayerByUserId(p.UserId)
	local targetOffset = if ctx.Target then ctx.Target-wild:GetPivot().Position else up*ctx.TargetHeight*.5
	local thickness = math.clamp(ctx.Height*.22,1,1.95)
	local start = os.clock()
	local boost = 0
	local done = false
	local fx: BeamFx
	local function stop(broken: boolean)
		if done then
			return
		end
		done = true
		if beams[p.CreatureId] == fx then
			beams[p.CreatureId] = nil
		end
		sparks.Enabled = false
		flare.Enabled = false
		light.Enabled = false
		hitLight.Enabled = false
		local w = core.Width0
		local fade = os.clock()
		addStep(function(now)
			local a = math.clamp((now - fade) / (if broken then 0.12 else 0.22), 0, 1)
			local k = (1 - a) * w
			core.Width0, core.Width1 = k, k * 0.8
			glow.Width0, glow.Width1 = k * 2.6, k * 2.2
			wisp.Width0, wisp.Width1 = 0, 0
			wisp2.Width0, wisp2.Width1 = 0, 0
			orb.Size = Vector3.one * math.max(0.05, k * 2)
			if a >= 1 then
				a0:Destroy()
				a1:Destroy()
				orb:Destroy()
				return true
			end
			return false
		end)
		if ctx.Mine then
			Juice.fovOffset("PowerBeam", nil)
		end
	end
	fx = {
		Stop = stop,
		Pulse = function()
			boost = 1
		end,
		To = function()
			return a1.WorldPosition
		end,
		From = function()
			return a0.WorldPosition
		end,
	}
	beams[p.CreatureId] = fx
	if ctx.Mine then
		Juice.fovOffset("PowerBeam", if grows then 5 else 3.5)
	end
	Audio.playAt("CaptureStart", ctx.From or wild:GetPivot().Position, { volume = 0.55, pitch = if drain then 0.7 else 1.35 })
	addStep(function(now, dt)
		if done then
			return true
		end
		local age = now - start
		if age > duration or not creature.Parent or not wild.Parent or wild:GetAttribute("Stunned")
			or (owner and owner:GetAttribute("ActiveCreature") ~= p.CreatureId) then
			stop(false)
			return true
		end
		local to = p.Surface or wild:GetPivot().Position + targetOffset
		local body = creature:GetPivot().Position + up * (ctx.Height * 0.55)
		local dir = to - body
		local from = body + (if dir.Magnitude > 0.1 then dir.Unit * math.min(ctx.Height*.42,dir.Magnitude*.34) else Vector3.zero)
		a0.WorldPosition, a1.WorldPosition = from, to
		orb.Position = from
		local grow = math.clamp(age / 0.15, 0, 1)
		local progress = math.clamp(age / duration, 0, 1)
		local w = thickness*(0.55 + (if grows then progress * 1.25 else 0.35)) * grow * (1 + boost * 0.7) * (1 + 0.08 * math.sin(now * 42))
		core.Width0, core.Width1 = w * 0.9, w * 0.7
		glow.Width0, glow.Width1 = w * 2.8, w * 2.3
		wisp.Width0, wisp.Width1 = w * 0.5, w * 0.4
		wisp2.Width0, wisp2.Width1 = w * 0.45, w * 0.35
		wisp.CurveSize0, wisp.CurveSize1 = math.sin(now * 13) * 2.4, -math.cos(now * 11) * 2.4
		wisp2.CurveSize0, wisp2.CurveSize1 = -math.sin(now * 9 + 1) * 2.2, math.cos(now * 15) * 2.2
		orb.Size = Vector3.one * (w * 2 + 0.5)
		light.Brightness = 3 + boost * 4
		boost = math.max(0, boost - dt * 5)
		return false
	end)
end

-- ===================== Lançamentos =====================

-- Círculo de aviso sob o selvagem até o contato (erupção, maldição).
local function sigil(ctx: Ctx, texture: string, color: Color3, duration: number, spin: number)
	if not ctx.Base then
		return
	end
	local radius = ctx.Radius + 3
	local d, decal = disc(ctx.Base, radius, texture, color, 1)
	decal.Color3 = Color3.new(color.R * 1.5, color.G * 1.5, color.B * 1.5)
	local start = os.clock()
	addStep(function(now)
		local a = (now - start) / math.max(duration, 0.05)
		if a >= 1.35 then
			d:Destroy()
			return true
		end
		local open = math.clamp(a, 0, 1)
		local size = radius * 2 * (0.35 + 0.65 * (1 - (1 - open) ^ 3))
		d.Size = Vector3.new(0.1, size, size)
		d.CFrame = CFrame.new(ctx.Base :: Vector3 + up * 0.14) * CFrame.Angles(0, now * spin, math.rad(90))
		decal.Transparency = if a <= 1 then 0.1 + 0.25 * math.sin(now * 20) ^ 2 else math.clamp((a - 1) / 0.35, 0, 1)
		return false
	end)
end

local function rain(p: any, ctx: Ctx)
	local base = ctx.Base
	if not base then
		return
	end
	local hits, travel, interval = p.Hits or 1, p.Travel or 0, p.Interval or 0
	local rng = Random.new()
	local lunar = Styles.species(p.Species).Shot=="Moon"
	local stone = if lunar then ctx.Color:Lerp(white,.36) else rgb(128,116,104)
	local mass = math.clamp(ctx.Height*.42,2.7,6.2)
	for i = 1, hits do
		local final = i == hits
		local arrive = travel + (i - 1) * interval
		local fall = 0.42
		local angle = rng:NextNumber(0, math.pi * 2)
		local spot = base + Vector3.new(math.cos(angle), 0, math.sin(angle)) * (if final then 0 else rng:NextNumber(0.3, 1) * (ctx.Radius + 1.5))
		local size = if final then mass*1.22 else mass*rng:NextNumber(.64,.84)
		-- Sombra cresce no chão até a pedra chegar.
		local shadow, decal = disc(spot, size * 0.9, Juice.PFX.circle, rgb(20, 16, 24), 0.95)
		TweenService:Create(decal, TweenInfo.new(arrive, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 0.35 }):Play()
		task.delay(math.max(0, arrive - fall), function()
			local rock,core = Shape.make(if lunar then "Moon" else "Rock",size,stone,not final)
			local spinAxis = Vector3.new(rng:NextNumber(-1, 1), 1, rng:NextNumber(-1, 1)).Unit
			rock:PivotTo(CFrame.new(spot + up * 30))
			rock.Parent = Juice.folder()
			local fire = emitter(core, if lunar then Juice.PFX.sparkle else Juice.PFX.smoke, stone)
			fire.Rate = if final then 22 else 12
			fire.Lifetime = range(0.3, 0.5)
			fire.Size = seq({ key(0, size * 0.6), key(1, size * 1.3) })
			local start = os.clock()
			addStep(function(now)
				local a = math.clamp((now - start) / fall, 0, 1)
				local spin = if lunar then CFrame.Angles(0,a*2.5,math.pi*.5) else CFrame.fromAxisAngle(spinAxis,a*4)
				rock:PivotTo(CFrame.new(spot + up*(30*(1-a*a)+size*.21))*spin)
				if a < 1 then
					return false
				end
				fire.Enabled = false
				shadow:Destroy()
				-- A queda só encerra a trajetória. SkillUsed confirma o choque.
				for _,piece in rock:GetChildren() do
					if piece:IsA("BasePart") and piece~=core then
						TweenService:Create(piece,TweenInfo.new(.23,Enum.EasingStyle.Quad,Enum.EasingDirection.In),{
							Size=piece.Size*.25, Transparency=1, CFrame=piece.CFrame-up*size*.36,
						}):Play()
					end
				end
				Debris:AddItem(rock, 0.6)
				return true
			end)
		end)
	end
end

local function zone(p: any, ctx: Ctx)
	local base, from = ctx.Base, ctx.From
	if not base or not from then
		return
	end
	local web = def(p).Root ~= nil
	local poison = def(p).Poison ~= nil -- zona de veneno puxa para o verde; as outras ficam na cor do bicho
	local color = if poison then ctx.Color:Lerp(POISON, 0.45) else ctx.Color
	local travel = p.Travel or 0
	local life = ((p.Hits or 1) - 1) * (p.Interval or 0) + 0.7
	local radius = ctx.Radius + 5
	lob(from, function()
		return base + up * 0.5
	end, color, math.clamp(ctx.Height*.32,1.5,3.4), travel, 4, function()
		if not near(base) then
			return
		end
		Juice.burst(base + up, color, 16, "smoke", 1.4)
		Audio.playAt("Foliage", base, { volume = 0.6, pitch = 0.7 })
		local d, decal = disc(base, radius, if web then Juice.PFX.hexagon elseif poison then Juice.PFX.circle else Juice.PFX.ritual, color, 0.4)
		decal.Color3 = Color3.new(color.R * 1.3, color.G * 1.3, color.B * 1.3)
		local cloud = part(Enum.PartType.Block, Vector3.new(radius * 1.7, 1, radius * 1.7), color)
		cloud.Transparency = 1
		cloud.CFrame = CFrame.new(base + up * 0.6)
		cloud.Parent = Juice.folder()
		local fumes = emitter(cloud, Juice.PFX.fumes, color)
		fumes.Rate = if poison then 13 else 3
		fumes.Lifetime = range(1.2, 1.8)
		fumes.Speed = range(1.5, 3.5)
		fumes.EmissionDirection = Enum.NormalId.Top
		fumes.Size = seq({ key(0, 2), key(0.5, 4.5), key(1, 6) })
		local bubbles = emitter(cloud, if web then Juice.PFX.hexagon elseif poison then Juice.PFX.bubble else Juice.PFX.sparkle, if poison then POISON else color:Lerp(Color3.new(1, 1, 1), 0.4))
		bubbles.Rate = 10
		bubbles.Lifetime = range(0.6, 1)
		bubbles.Speed = range(2, 5)
		bubbles.EmissionDirection = Enum.NormalId.Top
		bubbles.Size = seq({ key(0, 0.3), key(1, 0.7) })
		local start = os.clock()
		addStep(function(now)
			local a = (now - start) / life
			d.CFrame = CFrame.new(base + up * 0.14) * CFrame.Angles(0, now * 0.6, math.rad(90))
			if a >= 1 then
				fumes.Enabled, bubbles.Enabled = false, false
				TweenService:Create(decal, TweenInfo.new(0.5), { Transparency = 1 }):Play()
				Debris:AddItem(d, 0.6)
				Debris:AddItem(cloud, 2)
				return true
			end
			decal.Transparency = 0.35 + 0.15 * math.sin(now * 5)
			return false
		end)
	end)
end

-- Jardim: uma flor brota ao lado da criatura e atira sementes no selvagem em cada pulso.
local function garden(p: any, ctx: Ctx)
	local ground, wild = ctx.Ground, ctx.Wild
	if not ground or not wild or not ctx.Base then
		return
	end
	local toWild = (ctx.Base - ground) * Vector3.new(1, 0, 1)
	local forward = if toWild.Magnitude > 0.1 then toWild.Unit else Vector3.zAxis
	local side = forward:Cross(up)
	local targetOffset = if ctx.Target then ctx.Target-wild:GetPivot().Position else up*ctx.TargetHeight*.5
	local spot = ground + side*math.max(3.6,ctx.Height*.62) + forward
	local leaf = rgb(88, 190, 70)
	local petal = rgb(255, 140, 190)
	local plant = Instance.new("Model")
	plant.Name = "GardenPlant"
	local stem = part(Enum.PartType.Cylinder, Vector3.new(3.2, 0.45, 0.45), rgb(70, 150, 60), Enum.Material.SmoothPlastic)
	stem.CFrame = CFrame.new(spot + up * 1.6) * CFrame.Angles(0, 0, math.rad(90))
	stem.Parent = plant
	for s = -1, 1, 2 do
		local l = part(Enum.PartType.Ball, Vector3.new(1.6, 0.25, 0.8), leaf, Enum.Material.SmoothPlastic)
		l.CFrame = CFrame.new(spot + up * 1 + side * 0.7 * s) * CFrame.Angles(0, 0, math.rad(25 * s))
		l.Parent = plant
	end
	local headPos = spot + up * 3.4
	local face = CFrame.lookAt(headPos, headPos + forward)
	local center = part(Enum.PartType.Ball, Vector3.one * 0.9, rgb(255, 225, 90))
	center.CFrame = face
	center.Parent = plant
	for i = 1, 6 do
		local angle = i * math.pi / 3
		local pl = part(Enum.PartType.Ball, Vector3.new(0.85, 0.85, 0.3), petal, Enum.Material.SmoothPlastic)
		pl.CFrame = face * CFrame.new(math.cos(angle) * 0.75, math.sin(angle) * 0.75, 0.1)
		pl.Parent = plant
	end
	plant.PrimaryPart = stem
	plant.Parent = Juice.folder()
	plant:ScaleTo(0.05)
	local grow0 = os.clock()
	local alive = true
	Juice.burst(spot + up * 0.5, leaf, 14, "dust", 0.9)
	EntranceFx.roots("Thorns", spot, 2.5)
	if near(spot) then
		Audio.playAt("Foliage", spot, { volume = 0.8, pitch = 1.1 })
	end
	-- Cresce (Back) a partir do chão.
	addStep(function(now)
		local a = math.clamp((now - grow0) / 0.4, 0, 1)
		local k = math.max(0.05, TweenService:GetValue(a, Enum.EasingStyle.Back, Enum.EasingDirection.Out))
		if alive then
			plant:ScaleTo(k)
			local pivot = plant:GetPivot()
			plant:PivotTo(pivot + (spot + up * 1.6 * k - pivot.Position))
		end
		return a >= 1
	end)
	local hits, travel, interval = p.Hits or 1, p.Travel or 0, p.Interval or 0
	local flight = 0.28
	for i = 1, hits do
		task.delay(math.max(0.42, travel + (i - 1) * interval - flight), function()
			if not alive or not wild.Parent or wild:GetAttribute("Stunned") then
				return
			end
			local mouth = center.Position + forward * 0.6
			Juice.burst(mouth, petal, 4, "specs", 0.6)
			plant:ScaleTo(1.12)
			task.delay(0.08, function()
				if alive then
					plant:ScaleTo(1)
					local pivot = plant:GetPivot()
					plant:PivotTo(pivot + (spot + up * 1.6 - pivot.Position))
				end
			end)
			local pivot = plant:GetPivot()
			plant:PivotTo(pivot + (spot + up * 1.6 * 1.12 - pivot.Position))
			if near(mouth) then
				Audio.playAt("LassoThrow", mouth, { volume = 0.25, pitch = 1.7 })
			end
			lob(mouth, function()
				return wild:GetPivot().Position + targetOffset
			end, leaf, math.clamp(ctx.Height*.21,.9,2.1), flight, 1.5, nil)
		end)
	end
	task.delay(travel + (hits - 1) * interval + 0.45, function()
		alive = false
		Juice.burst(spot + up * 2, leaf, 12, "dust", 0.8)
		Juice.burst(center.Position, petal, 10, "specs", 0.8)
		local wilt = os.clock()
		addStep(function(now)
			local a = math.clamp((now - wilt) / 0.3, 0, 1)
			if not plant.Parent then
				return true
			end
			plant:ScaleTo(math.max(0.05, 1 - a))
			local pivot = plant:GetPivot()
			plant:PivotTo(pivot + (spot + up * 1.6 * math.max(0.05, 1 - a) - pivot.Position))
			if a >= 1 then
				plant:Destroy()
				return true
			end
			return false
		end)
	end)
end

local function regen(p: any, ctx: Ctx)
	for _, member in ctx.Team do
		if near(member.Pos) then
			Fx.heal(member.Pos, member.Height)
			local ring, decal = disc(member.Pos, 3.2, Juice.PFX.ritual, HEAL, 0.2)
			decal.Color3 = Color3.new(HEAL.R * 1.4, HEAL.G * 1.4, HEAL.B * 1.4)
			TweenService:Create(decal, TweenInfo.new(((p.Hits or 1) - 1) * (p.Interval or 0) + 0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 1 }):Play()
			Debris:AddItem(ring, ((p.Hits or 1) - 1) * (p.Interval or 0) + 0.7)
			Juice.burst(member.Pos + up, HEAL, 10, "specs", 0.9)
		end
	end
	if ctx.From then
		Audio.playAt("Sparkle", ctx.From, { volume = 0.7, pitch = 1.25 })
		Audio.playAt("Foliage", ctx.From, { volume = 0.5, pitch = 1.3 })
	end
	if ctx.Mine then
		Juice.flash(HEAL, 0.12)
	end
end

local LAUNCH: { [string]: (p: any, ctx: Ctx) -> () } = {
	Beam = beam,
	Rain = rain,
	Zone = zone,
	Summon = garden,
	Regen = regen,
	Erupt = function(p, ctx)
		local color = if def(p).Root then ROOT else ctx.Color
		sigil(ctx, Juice.PFX.ritual, color, p.Travel or 0.3, 2)
		if ctx.Base and def(p).Detonate then
			Juice.burst(ctx.Base + up * 0.5, color, 12, "smoke", 1.1)
		end
	end,
	Hex = function(p, ctx)
		local color = if def(p).Mark then MARK else VULN
		sigil(ctx, Juice.PFX.hexagon, color, p.Travel or 0.3, -3)
		if ctx.From and ctx.Target then
			local target = ctx.Target
			lob(ctx.From, function()
				return target
			end, color, math.clamp(ctx.Height*.26,1.2,2.8), p.Travel or 0.3, 2, nil)
		end
	end,
}

-- Lança o visual das entregas novas. true = tratado aqui (o controlador não faz o padrão).
-- Um único anexo acompanha o corpo. O controlador o destrói na saída do campo.
local gold = rgb(255,214,110)
function PowerFx.ready(body: BasePart, height: number, mine: boolean): Attachment
	local a = Instance.new("Attachment")
	a.Name = "RunicAura"
	a.Parent = body
	local rune = emitter(a,Juice.PFX.ritual,gold)
	rune.LockedToPart = true
	rune.Speed = range(.02)
	rune.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
	rune.EmissionDirection = Enum.NormalId.Top
	rune.RotSpeed = range(42)
	rune.Size = seq(height*1.52)
	rune.Lifetime = range(1.6)
	rune.Rate = .85
	rune:Emit(1)
	if mine then
		local dust = emitter(a,Juice.PFX.sparkle,gold)
		dust.Size = seq(.32,0)
		dust.Speed = range(height*.6,height)
		dust.SpreadAngle = Vector2.new(58,58)
		dust.Lifetime = range(.62,1)
		dust.Rate = 7
	end
	return a
end

-- Cada assinatura combina a entrega com a forma do disparo da espécie.
-- Os traços nascem na soltura. O impacto continua exclusivo de SkillUsed.
local art = Juice.PFX
local signatures = {
	Shield = { Rock=art.hexagon, Thorn=art.leaf },
	Area = { Rock=art.groundBreak, Fire=art.lightning },
	Zone = { Spore=art.fumes, Note=art.ring },
	Hex = { Silk=art.hexagon }, Regen = { Seed=art.leaf },
	Dash = { Wind=art.halfCircle }, Projectile = { Water=art.bubble },
	Erupt = { Shadow=art.vortex }, Rain = { Moon=art.semiCircle },
} :: {[string]: {[string]: string}}

function PowerFx.awaken(p: any, ctx: Ctx, shot: string)
	local d = def(p)
	local family = signatures[p.Kind]
	local texture = if d.Thorns then art.slash[1] elseif family then family[shot] else nil
	local origin = ctx.From
	if not origin then return end
	local selfCast = p.Kind=="Shield" or p.Kind=="Regen"
	local at = if selfCast then origin else ctx.Target or origin
	local travel = math.max(.28,p.Travel or 0)
	local radius = if selfCast then math.clamp(ctx.Height*.78,2,5) else ctx.Radius+2
	local inward = d.Root or d.Drain
	local count = if d.Inspire then 3 elseif d.Thorns then 8 else 6
	local anchor = Instance.new("Attachment")
	anchor.Parent = workspace.Terrain
	anchor.WorldPosition = at
	Debris:AddItem(anchor,travel+.6)
	for i=1,count do
		local angle = 2*math.pi*i/count
		local dir = Vector3.new(math.cos(angle),0,math.sin(angle))
		local a = Instance.new("Attachment")
		a.Parent = anchor
		local start = if inward then dir*radius elseif p.Kind=="Rain" then dir*radius+up*radius
			elseif d.Inspire then up*(i-2)*.45 elseif selfCast then dir*radius*.75 else Vector3.zero
		local finish = if inward or p.Kind=="Rain" then Vector3.zero elseif selfCast then start+up*radius
			elseif d.Inspire then start else dir*radius
		local path = finish-start
		a.Position = start
		if path.Magnitude>.01 then a.CFrame = CFrame.lookAlong(start,path) end
		local e = emitter(a,texture or art.ritual,if i%2==0 then gold else ctx.Color)
		e.EmissionDirection = Enum.NormalId.Front
		e.Speed = range(path.Magnitude/travel)
		e.Rotation = range(math.deg(angle))
		e.RotSpeed = range(if inward then -180 else 120)
		e.Lifetime = range(travel)
		e.Size = if d.Inspire then seq(.1,radius*(.7+i*.44)) else seq(.1,radius*.68)
		e:Emit(1)
	end
end

function PowerFx.launch(p: any, ctx: Ctx): boolean
	local fn = LAUNCH[p.Kind]
	if not fn then
		return false
	end
	fn(p, ctx)
	return true
end

-- ===================== Contatos =====================

-- Visual do contato das entregas novas. Devolve a escala do impacto (nil = sem impacto padrão).
function PowerFx.contact(p: any, ctx: Ctx): number?
	local final = p.Index == p.Hits
	local kind = p.Kind
	if kind == "Beam" then
		local b = beams[p.CreatureId]
		if b then
			b.Pulse()
			if (def(p).Drain or 0) > 0 then
				for i = 1, 4 do
					task.delay(i * 0.05, function()
						lob(b.To(), b.From, rgb(200, 120, 255), 0.4, 0.32, 0.8, nil)
					end)
				end
			end
		end
		return if final then 1.6 else 0.45
	elseif kind == "Erupt" and ctx.Base then
		if def(p).Root then
			EntranceFx.roots("Thorns", ctx.Base, ctx.Radius + 4)
			Juice.burst(ctx.Base + up * 0.5, ROOT, 12, "dust", 1)
			Audio.playAt("Foliage", ctx.Base, { volume = 0.8, pitch = 0.75 })
			return 0.9
		end
		if def(p).Drain and not final then
			Juice.burst(ctx.Base+up,ctx.Color,5,"energy",.8)
			return .8
		end
		local stacks = p.Detonated or 0
		local color = ctx.Color
		Fx.groundBreak(ctx.Base, color, ctx.Radius + 7)
		Juice.burst(ctx.Base + up, color, 22, "smoke", 1.6)
		task.delay(0.1, function()
			Fx.shockwave(ctx.Base :: Vector3, color:Lerp(white, 0.4), ctx.Radius + 10)
		end)
		for i = 1, stacks do
			task.delay(0.07 * i, function()
				local offset = Vector3.new(math.random() - 0.5, math.random() * 0.6, math.random() - 0.5) * (ctx.Radius + 2) * 1.4
				local at = (ctx.Target or ctx.Base :: Vector3) + offset
				Juice.burst(at, POISON, 10, "smoke", 1.1)
				Fx.impact(at, POISON, 0.5)
			end)
		end
		Audio.playAt("CollectBig", ctx.Base, { volume = 0.8, pitch = 0.6 })
		if ctx.Mine then
			Juice.flash(color, 0.2 + 0.04 * stacks)
		end
		return 2.2 + 0.15 * stacks
	elseif kind == "Hex" and ctx.Target then
		local color = if def(p).Mark then MARK else VULN
		Juice.burst(ctx.Target, color, 16, if def(p).Mark then "star" else "shards", 1.1)
		Fx.shockwave(ctx.Base or ctx.Target, color, ctx.Radius + 6)
		local mark = def(p).Mark ~= nil
		Audio.playAt(if mark then "EggShimmer" else "EggCrack", ctx.Target, { volume = 0.8, pitch = if mark then 1.2 else 0.8 })
		return 0.6
	elseif kind == "Rain" then
		if ctx.Base then
			local lunar = Styles.species(p.Species).Shot=="Moon"
			local tint = if lunar then ctx.Color else rgb(190,170,140)
			Juice.burst(ctx.Base+up,tint,if final then 12 else 4,if lunar then "star" else "rocks",1)
			if final then
				if lunar then Fx.shockwave(ctx.Base,tint,ctx.Radius+6)
				else Fx.groundBreak(ctx.Base,tint,ctx.Radius+5) end
			end
		end
		return if final then 2.2 else 0.7
	elseif kind == "Zone" then
		if ctx.Target then
			Juice.burst(ctx.Target, if def(p).Poison then POISON else ctx.Color, 6, "smoke", 0.8)
		end
		return if final then 0.8 else 0.5
	elseif kind == "Summon" then
		return if final then 0.9 else 0.55
	elseif kind == "Regen" then
		return nil
	end
	return nil
end

-- Extras de qualquer contato: status que pegaram, cura do time, dreno, detonar, crítico da marca.
function PowerFx.used(p: any, ctx: Ctx)
	local target = ctx.Target
	if target and near(target) then
		local top = target + up * (ctx.TargetHeight * 0.5 + 3.2)
		local lines: { { any } } = {}
		if p.MarkUsed and p.Index == 1 then
			table.insert(lines, { Locale.t("st.markUsed"), MARK, 40 })
		end
		if p.Detonated and p.Detonated > 0 then
			table.insert(lines, { Locale.t("st.detonate", { n = p.Detonated }), POISON, 46 })
		end
		local applied = p.Applied
		if applied then
			if applied.Interrupted then
				table.insert(lines, { Locale.t("st.interrupt"), MARK, 46 })
			elseif applied.Resisted then
				table.insert(lines, { Locale.t("st.resist"), rgb(200, 200, 210), 34 })
			end
			if applied.Root then
				table.insert(lines, { Locale.t("st.root"), ROOT, 38 })
			end
			if applied.Poison then
				table.insert(lines, { Locale.t("st.poison", { n = applied.Poison }), POISON, 32 })
			end
			if applied.Slow then
				table.insert(lines, { Locale.t("st.slow"), SLOW, 34 })
			end
			if applied.Vulnerable then
				table.insert(lines, { Locale.t("st.vuln"), VULN, 40 })
			end
			if applied.Mark then
				table.insert(lines, { Locale.t("st.mark"), MARK, 40 })
			end
			-- Efeitos de classe (Config/Classes).
			for _, id in Classes.WildOrder do
				if applied[id] then
					table.insert(lines, { Locale.t("fx.pop." .. id), Classes.Effects[id].Color, if id == "Stun" then 46 else 40 })
				end
			end
			if applied.Stun then
				Juice.burst(target, Classes.Effects.Stun.Color, 16, "star", 1.2)
				Audio.playAt("CaptureHit", target, { volume = 0.7, pitch = 1.3 })
				if ctx.Mine then
					Juice.shake(0.16)
				end
			end
			if applied.Interrupted then
				Juice.burst(target, MARK, 18, "star", 1.2)
				Audio.playAt("CaptureHit", target, { volume = 0.8, pitch = 0.6 })
				if ctx.Mine then
					Juice.shake(0.2)
					Juice.fovPunch(-5, 0.3)
				end
			end
		end
		for i, line in lines do
			task.delay((i - 1) * 0.12, function()
				say(top + up * ((i - 1) * 1.3), line[1], line[2], line[3])
			end)
		end
	end
	if p.Drained and p.Drained > 0 then
		local pos, height = ctx.Follower(p.CreatureId)
		if pos then
			say(pos + up * (height + 1.2), `+{p.Drained}`, rgb(220, 150, 255), 32)
		end
	end
	local healed = p.TeamHealed
	if healed then
		local any = false
		for id, amount in healed do
			local pos, height = ctx.Follower(id)
			if pos and near(pos) then
				any = true
				say(pos + up * (height + 1.4), `+{amount}`, HEAL, 30)
				Juice.burst(pos + up * (height * 0.5), HEAL, 6, "specs", 0.7)
			end
		end
		if any and ctx.Mine then
			Audio.play("Sparkle", { volume = 0.35, pitch = 1.5 })
		end
	end
end

-- O golpe avisado acertou a criatura no meio do raio.
function PowerFx.beamBroken(creatureId: string, pos: Vector3?, height: number, mine: boolean)
	local b = beams[creatureId]
	if b then
		b.Stop(true)
	end
	if pos then
		say(pos + up * (height + 2), Locale.t("st.beamBroken"), rgb(255, 120, 110), 38)
		Juice.burst(pos + up * height * 0.6, rgb(210, 210, 220), 12, "smoke", 1)
		Audio.playAt("CaptureMiss", pos, { volume = 0.6, pitch = 1.1 })
	end
	if mine then
		Juice.shake(0.15)
	end
end

-- O dono soltou o botão: o raio se apaga sem o aviso de "quebrado".
function PowerFx.beamReleased(creatureId: string, pos: Vector3?, height: number)
	local b = beams[creatureId]
	if b then
		b.Stop(false)
	end
	if pos then
		Juice.burst(pos + up * height * 0.6, rgb(220, 225, 255), 6, "specs", 0.7)
	end
end

-- Raiz Prisão cortou o golpe avisado do selvagem.
function PowerFx.slamInterrupted(pos: Vector3)
	Juice.burst(pos, ROOT, 14, "dust", 1.2)
end

-- Pulso de veneno.
function PowerFx.statusTick(p: any, target: Vector3?, height: number)
	if not target or not near(target) then
		return
	end
	local right = if workspace.CurrentCamera then workspace.CurrentCamera.CFrame.RightVector else Vector3.xAxis
	local color = if p.Kind == "Burn" then rgb(255, 120, 50) else POISON
	say(target + up * (height * 0.5 + 1.2) - right * 1.6, tostring(p.Damage), color, 30)
	if p.Kind == "Burn" then
		Juice.burst(target, color, 9, "comet", .55)
		Juice.burst(target, rgb(255,206,67), 6, "spark", .52)
	else
		Juice.burst(target, color, 4 + (p.Stacks or 1), "smoke", 0.7)
	end
	if p.UserId == Players.LocalPlayer.UserId then
		Audio.playAt(if p.Kind=="Burn" then "EggCrack" else "Foliage", target, { volume = 0.3, pitch = 1.6 })
	end
end

-- ===================== Status no selvagem =====================
-- Lê os atributos St* do modelo: ícones sobre o nome e efeitos no corpo enquanto durarem.

type Track = {
	Model: Model,
	Base: () -> (Vector3, number),
	Gui: BillboardGui,
	Row: Frame,
	Chips: { [string]: Frame },
	Fx: { [string]: { Instance } },
	Conns: { RBXScriptConnection },
	Spin: number,
}
local tracked: { [Model]: Track } = {}

local STATUS = {
	{ Id = "Poison", Attr = "StPoison", Color = POISON, Glyph = "StPoison" },
	{ Id = "Slow", Attr = "StSlow", Color = SLOW, Glyph = "StSlow" },
	{ Id = "Root", Attr = "StRoot", Color = ROOT, Glyph = "RootSnare" },
	{ Id = "Vuln", Attr = "StVuln", Color = VULN, Glyph = "StVuln" },
	{ Id = "Mark", Attr = "StMark", Color = MARK, Glyph = "HunterMark" },
	{ Id = "Burn", Attr = "StBurn", Color = rgb(255, 120, 50), Glyph = "StBurn" },
	{ Id = "Wet", Attr = "StWet", Color = rgb(70, 160, 255), Glyph = "StWet" },
	{ Id = "Shock", Attr = "StShock", Color = rgb(236, 104, 255), Glyph = "StShock" },
	{ Id = "Frozen", Attr = "StFrozen", Color = rgb(175, 235, 255), Glyph = "StFrozen" },
	-- Efeitos de classe (Config/Classes): ícone da arte do lote 7 em vez do traço.
	{ Id = "Stun", Attr = "StStun", Color = Classes.Effects.Stun.Color, Art = "Fx_Stun" },
	{ Id = "Taunt", Attr = "StTaunt", Color = Classes.Effects.Taunt.Color, Art = "Fx_Taunt" },
	{ Id = "Weaken", Attr = "StWeaken", Color = Classes.Effects.Weaken.Color, Art = "Fx_Weaken" },
}

local function bodyPart(model: Model): BasePart?
	return model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
end

local function active(model: Model, attr: string): (boolean, number)
	local v = model:GetAttribute(attr)
	if attr == "StPoison" then
		return type(v) == "number" and v > 0, (v :: number?) or 0
	end
	return type(v) == "number" and v > workspace:GetServerTimeNow(), 0
end

local function chip(tr: Track, def: any): Frame
	local frame = Instance.new("Frame")
	frame.Name = def.Id
	frame.Size = UDim2.fromOffset(26, 26)
	frame.BackgroundColor3 = ink:Lerp(def.Color, 0.25)
	frame.BackgroundTransparency = 0.08
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Color = def.Color
	stroke.Thickness = 2
	stroke.Parent = frame
	local icon = Instance.new("Frame")
	icon.BackgroundTransparency = 1
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.5)
	icon.Size = UDim2.fromOffset(40, 40)
	icon.Parent = frame
	local scale = Instance.new("UIScale")
	scale.Scale = 0.58
	scale.Parent = icon
	if def.Art then
		frame.BackgroundTransparency = 1
		stroke.Enabled = false
		local img = Art.icon(def.Art, { Size = UDim2.fromScale(1.25, 1.25), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) })
		img.Parent = frame
	else
		Glyph.set(icon, def.Glyph, {Color=def.Color:Lerp(white,.57), Thickness=3})
	end
	if def.Id == "Poison" then
		local count = Instance.new("TextLabel")
		count.Name = "Count"
		count.BackgroundColor3 = def.Color
		count.AnchorPoint = Vector2.new(0.5, 0.5)
		count.Position = UDim2.new(1, -2, 1, -2)
		count.Size = UDim2.fromOffset(15, 15)
		count.Font = Enum.Font.FredokaOne
		count.TextScaled = true
		count.TextColor3 = ink
		count.Text = "1"
		count.ZIndex = 3
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(1, 0)
		c.Parent = count
		count.Parent = frame
	end
	local pop = Instance.new("UIScale")
	pop.Scale = 0.2
	pop.Parent = frame
	frame.Parent = tr.Row
	TweenService:Create(pop, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	return frame
end

local function worldFx(tr: Track, id: string): { Instance }
	local model = tr.Model
	local body = bodyPart(model)
	local out: { Instance } = {}
	if not body then
		return out
	end
	local size = model:GetExtentsSize()
	if id == "Frozen" then
		table.insert(out, Rx.shell(model))
	elseif id == "Burn" or id == "Wet" or id == "Shock" then
		local cf = model:GetBoundingBox()
		local wet = id == "Wet"
		local h = math.clamp(size.Y, 2, 8)
		for i=1,4 do
			local angle = i*math.pi*.5
			local a = Instance.new("Attachment")
			a.Parent = body
			local reach = if id=="Shock" then .61 else .51
			a.WorldPosition = cf:PointToWorldSpace(Vector3.new(math.cos(angle)*size.X*reach,
				if wet then h*.23 else h*.065, math.sin(angle)*size.Z*reach))
			table.insert(out,a)
			if id == "Burn" then
				-- As labaredas maiores ficam nos flancos, sem cobrir o rosto.
				if i%2==0 then
					local fire = Instance.new("Fire")
					fire.Color, fire.SecondaryColor = rgb(255,170,31), rgb(255,48,6)
					fire.Size, fire.Heat = h*1.22, h*2.5
					fire.Parent = a
					if i==2 then
						local light = Instance.new("PointLight")
						light.Color, light.Range, light.Brightness = rgb(255,104,25), h*1.8, 1.45
						light.Parent = a
						TweenService:Create(light,TweenInfo.new(.16,Enum.EasingStyle.Sine,Enum.EasingDirection.InOut,-1,true),{Brightness=.61}):Play()
					end
				end
				local flame = emitter(a,"rbxasset://textures/particles/fire_main.dds",rgb(255,123,30))
				flame.Color = ColorSequence.new(rgb(255,218,60),rgb(255,49,8))
				flame.Rate, flame.Lifetime, flame.Speed = 12, range(.36,.61), range(h*.5,h)
				flame.Rotation, flame.RotSpeed = range(-15,15), range(-20,20)
				flame.Size = seq(h*.89,0)
				flame.LightEmission, flame.ZOffset = .46,.32
				flame.Transparency = seq({key(0,.3),key(.27,.06),key(1,1)})
				flame.Acceleration = up*5
				local ash = emitter(a,Juice.PFX.sparkle,rgb(255,164,46))
				ash.Rate, ash.Lifetime, ash.Speed = 5, range(.45,.9), range(h,h*1.7)
				ash.Size, ash.SpreadAngle = seq(.48,0), Vector2.one*28
			elseif wet then
				local drop = emitter(a,Juice.PFX.bubble,rgb(114,217,255))
				drop.Rate, drop.Lifetime, drop.Speed = 5, range(.34,.6), range(.3,1)
				drop.Size, drop.Squash = seq(.46,.19), seq(-.63)
				drop.LightEmission = .34
				drop.Rotation, drop.RotSpeed = range(0), range(0)
				drop.Acceleration = -up*h*5
				drop.SpreadAngle = Vector2.one*75
			else
				local zap = emitter(a,Juice.PFX.lightning,rgb(243,74,255))
				zap.Size, zap.Lifetime, zap.Rate = seq(h*.52,0), range(.11,.22), 4
				zap.Speed, zap.SpreadAngle = range(2,6), Vector2.one*100
			end
		end
		if wet then
			local base, radius = tr.Base()
			local ripple, decal = disc(base,math.clamp(radius*.79,1,6),Juice.PFX.ring,rgb(70,202,255),.21)
			ripple.Name = "WetRipple"
			table.insert(out,ripple)
			TweenService:Create(decal,TweenInfo.new(1,Enum.EasingStyle.Sine,Enum.EasingDirection.Out,-1),{Transparency=1}):Play()
			local rain = Instance.new("Model")
			rain.Name = "Runoff"
			for i=1,8 do
				local bead = part(Enum.PartType.Ball,Vector3.one*.18,rgb(88,212,255))
				bead.Transparency = 1
				bead.Position = base
				bead.Parent = rain
			end
			rain.Parent = Juice.folder()
			table.insert(out,rain)
			local sheen = Instance.new("Highlight")
			sheen.Adornee = model
			sheen.DepthMode = Enum.HighlightDepthMode.Occluded
			sheen.FillColor, sheen.OutlineColor = rgb(35,149,255), rgb(155,240,255)
			sheen.FillTransparency, sheen.OutlineTransparency = .84,.39
			sheen.Parent = Juice.folder()
			TweenService:Create(sheen,TweenInfo.new(.78,Enum.EasingStyle.Sine,Enum.EasingDirection.InOut,-1,true),
				{FillTransparency=.64,OutlineTransparency=.78}):Play()
			table.insert(out,sheen)
		end
	elseif id == "Poison" or id == "Slow" or id == "Vuln" then
		local a = Instance.new("Attachment")
		a.Parent = body
		a.WorldPosition = model:GetPivot().Position + up * size.Y * 0.5
		local e: ParticleEmitter
		if id == "Poison" then
			e = emitter(a, Juice.PFX.bubble, POISON)
			e.Rate = 6
			e.Lifetime = range(0.7, 1.2)
			e.Speed = range(2, 4)
			e.SpreadAngle = Vector2.new(180, 180)
			e.Acceleration = up * 4
			e.Size = seq({ key(0, 0.35), key(1, 0.7) })
		elseif id == "Slow" then
			e = emitter(a, Juice.PFX.smoke, SLOW)
			e.Rate = 9
			e.Lifetime = range(0.8, 1.2)
			e.Speed = range(0.5, 1.5)
			e.SpreadAngle = Vector2.new(180, 180)
			e.Acceleration = -up * 5
			e.Size = seq({ key(0, size.Y * 0.25), key(1, size.Y * 0.45) })
		else
			e = emitter(a, Juice.PFX.sparkle, VULN)
			e.LightEmission = 1
			e.Rate = 14
			e.Lifetime = range(0.5, 0.8)
			e.Speed = range(1, 3)
			e.SpreadAngle = Vector2.new(180, 180)
			e.Acceleration = -up * 6
			e.Size = seq({ key(0, 0.5), key(1, 0) })
		end
		table.insert(out, a)
		if id == "Vuln" then
			local base, radius = tr.Base()
			local ring, decal = disc(base, radius + 2.5, Juice.PFX.hexagon, VULN, 0.25)
			decal.Color3 = Color3.new(VULN.R * 1.5, VULN.G * 1.5, VULN.B * 1.5)
			ring.Name = "VulnRing"
			table.insert(out, ring)
		end
	elseif id == "Stun" then
		-- Três estrelas girando sobre a cabeça (o laço de status gira; ver STUN_SPIN).
		local stars = Instance.new("Model")
		stars.Name = "StunStars"
		local color = Classes.Effects.Stun.Color
		for i = 1, 3 do
			local star = part(Enum.PartType.Ball, Vector3.one * 0.55, color)
			star.Name = "Star" .. i
			star.Position = model:GetPivot().Position + up * (size.Y + 0.8)
			local a = Instance.new("Attachment")
			a.Parent = star
			local glow = emitter(a, Juice.PFX.sparkle, color)
			glow.LightEmission, glow.Rate = 1, 10
			glow.Lifetime, glow.Speed = range(0.25, 0.4), range(0, 0.5)
			glow.Size = seq(0.6, 0)
			star.Parent = stars
		end
		stars.Parent = Juice.folder()
		table.insert(out, stars)
	elseif id == "Taunt" then
		-- Contorno pulsando: o selvagem só tem olhos para o Runan em campo.
		local color = Classes.Effects.Taunt.Color
		local glare = Instance.new("Highlight")
		glare.Adornee = model
		glare.DepthMode = Enum.HighlightDepthMode.Occluded
		glare.FillColor, glare.OutlineColor = color, color:Lerp(white, 0.35)
		glare.FillTransparency, glare.OutlineTransparency = 0.88, 0.15
		glare.Parent = Juice.folder()
		TweenService:Create(glare, TweenInfo.new(0.45, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ FillTransparency = 0.72, OutlineTransparency = 0.55 }):Play()
		table.insert(out, glare)
	elseif id == "Weaken" then
		-- Fumaça pesada escorrendo para baixo: a força saindo do corpo.
		local a = Instance.new("Attachment")
		a.Parent = body
		a.WorldPosition = model:GetPivot().Position + up * size.Y * 0.6
		local color = Classes.Effects.Weaken.Color
		local e = emitter(a, Juice.PFX.smoke, color)
		e.Rate, e.Lifetime, e.Speed = 8, range(0.9, 1.4), range(0.3, 1)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Acceleration = -up * 6
		e.Size = seq({ key(0, size.Y * 0.2), key(1, size.Y * 0.38) })
		e.Transparency = seq({ key(0, 1), key(0.2, 0.45), key(1, 1) })
		local motes = emitter(a, Juice.PFX.sparkle, color:Lerp(rgb(60, 40, 80), 0.4))
		motes.Rate, motes.Lifetime, motes.Speed = 6, range(0.6, 0.9), range(1, 2)
		motes.Acceleration = -up * 9
		motes.Size = seq(0.35, 0)
		table.insert(out, a)
	elseif id == "Root" then
		local base = tr.Base()
		local radius = math.clamp(math.max(size.X,size.Z)*.5,1,7)
		table.insert(out,Rx.vines(base,size.Y,radius,5,"Root"))
	elseif id == "Mark" then
		local gui = Instance.new("BillboardGui")
		gui.Name = "MarkReticle"
		local span = math.clamp(math.max(size.X, size.Y) * 0.9, 4, 14)
		gui.Size = UDim2.fromScale(span, span)
		gui.AlwaysOnTop = true
		gui.LightInfluence = 0
		gui.MaxDistance = 160
		gui.Adornee = body
		gui.StudsOffsetWorldSpace = (model:GetPivot().Position + up * size.Y * 0.5) - body.Position
		local diamond = Instance.new("Frame")
		diamond.Name = "Diamond"
		diamond.AnchorPoint = Vector2.new(0.5, 0.5)
		diamond.Position = UDim2.fromScale(0.5, 0.5)
		diamond.Size = UDim2.fromScale(0.6, 0.6)
		diamond.Rotation = 45
		diamond.BackgroundTransparency = 1
		local stroke = Instance.new("UIStroke")
		stroke.Color = MARK
		stroke.Thickness = 3
		stroke.Parent = diamond
		diamond.Parent = gui
		for i = 0, 3 do
			local tick = Instance.new("Frame")
			tick.AnchorPoint = Vector2.new(0.5, 0.5)
			tick.BackgroundColor3 = MARK
			tick.BorderSizePixel = 0
			local vertical = i % 2 == 0
			tick.Size = if vertical then UDim2.new(0, 4, 0.16, 0) else UDim2.new(0.16, 0, 0, 4)
			local offset = if i < 2 then 0.08 else 0.92
			tick.Position = if vertical then UDim2.fromScale(0.5, offset) else UDim2.fromScale(offset, 0.5)
			tick.Parent = gui
		end
		local pop = Instance.new("UIScale")
		pop.Scale = 2
		pop.Parent = diamond
		gui.Parent = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
		TweenService:Create(pop, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		table.insert(out, gui)
	end
	return out
end

local function dropFx(list: { Instance }, id: string)
	for _, item in list do
		if item:IsA("Attachment") then
			for _, e in item:GetChildren() do
				if e:IsA("ParticleEmitter") or e:IsA("Fire") then
					e.Enabled = false
				elseif e:IsA("PointLight") then
					e:Destroy()
				end
			end
			Debris:AddItem(item, 1.3)
		elseif item:IsA("Model") then
			for _, p in item:GetChildren() do
				if p:IsA("BasePart") then
					TweenService:Create(p, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = p.Size * 0.1, Transparency = 1 }):Play()
				end
			end
			Debris:AddItem(item, 0.3)
		elseif item:IsA("BasePart") then
			local decal = item:FindFirstChildOfClass("Decal")
			if decal then
				TweenService:Create(decal, TweenInfo.new(0.3), { Transparency = 1 }):Play()
			end
			Debris:AddItem(item, 0.35)
		else
			item:Destroy()
		end
	end
end

local function refresh(tr: Track)
	local model = tr.Model
	for _, def in STATUS do
		local on, count = active(model, def.Attr)
		local c = tr.Chips[def.Id]
		if on and not c then
			tr.Chips[def.Id] = chip(tr, def)
			tr.Fx[def.Id] = worldFx(tr, def.Id)
		elseif not on and c then
			tr.Chips[def.Id] = nil
			local pop = c:FindFirstChildOfClass("UIScale")
			if pop then
				TweenService:Create(pop, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Scale = 0 }):Play()
			end
			Debris:AddItem(c, 0.2)
			dropFx(tr.Fx[def.Id] or {}, def.Id)
			tr.Fx[def.Id] = nil
		end
		local current = tr.Chips[def.Id]
		if current and def.Id == "Poison" then
			local label = current:FindFirstChild("Count") :: TextLabel?
			if label and label.Text ~= tostring(count) then
				label.Text = tostring(count)
				local pop = current:FindFirstChildOfClass("UIScale")
				if pop then
					pop.Scale = 1.3
					TweenService:Create(pop, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
				end
			end
			local list = tr.Fx.Poison
			local a = list and list[1]
			local e = a and a:FindFirstChildOfClass("ParticleEmitter")
			if e then
				e.Rate = 4 + 3 * count
			end
		end
	end
	-- A placa da luta já traz as etiquetas. Mantém os efeitos no corpo.
	tr.Gui.Enabled = next(tr.Chips) ~= nil and not tr.Model:GetAttribute("HasEnemyPlate")
end

function PowerFx.track(model: Model, base: () -> (Vector3, number))
	if tracked[model] then
		return
	end
	local body = bodyPart(model)
	local gui = Instance.new("BillboardGui")
	gui.Name = "StatusChips"
	gui.Size = UDim2.fromOffset(278, 28)
	gui.SizeOffset = Vector2.new(0, 1.7)
	gui.LightInfluence = 0
	gui.MaxDistance = 120
	gui.Enabled = false
	gui.Adornee = body
	if body then
		local cf, size = model:GetBoundingBox()
		gui.StudsOffsetWorldSpace = cf.Position + up * (size.Y*.5 + 1.6) - body.Position
	end
	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.Size = UDim2.fromScale(1, 1)
	row.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 4)
	layout.Parent = row
	gui.Parent = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local tr: Track = { Model = model, Base = base, Gui = gui, Row = row, Chips = {}, Fx = {}, Conns = {}, Spin = 0 }
	tracked[model] = tr
	table.insert(tr.Conns, model:GetAttributeChangedSignal("HasEnemyPlate"):Connect(function()
		refresh(tr)
	end))
	for _, def in STATUS do
		table.insert(tr.Conns, model:GetAttributeChangedSignal(def.Attr):Connect(function()
			refresh(tr)
		end))
	end
	refresh(tr)
end

function PowerFx.untrack(model: Model)
	local tr = tracked[model]
	if not tr then
		return
	end
	tracked[model] = nil
	for _, c in tr.Conns do
		c:Disconnect()
	end
	for id, list in tr.Fx do
		dropFx(list, id)
	end
	tr.Gui:Destroy()
end

-- Expiração (os tempos vêm do servidor) e animações contínuas dos status.
local nextRefresh = 0
addStep(function(now)
	local check = now >= nextRefresh
	if check then
		nextRefresh = now + 0.2
	end
	for model, tr in tracked do
		if not model.Parent then
			PowerFx.untrack(model)
			continue
		end
		if check then
			refresh(tr)
		end
		-- Estrelas do atordoamento: órbita sobre a cabeça.
		local stun = tr.Fx.Stun
		local ring = stun and stun[1]
		if ring and ring:IsA("Model") then
			local cf, size = model:GetBoundingBox()
			local center = cf.Position + up * (size.Y * 0.5 + 0.9)
			local r = math.clamp(math.max(size.X, size.Z) * 0.35, 0.9, 3)
			for i, star in ring:GetChildren() do
				if star:IsA("BasePart") then
					local a = now * 4 + i * math.pi * 2 / 3
					star.Position = center + Vector3.new(math.cos(a) * r, math.sin(now * 6 + i) * 0.15, math.sin(a) * r)
				end
			end
		end
		local wet = tr.Fx.Wet
		local ripple = wet and wet[5]
		if ripple and ripple:IsA("BasePart") then
			local base,radius = tr.Base()
			local width = math.clamp(radius,1,6)*(.61+now%1)
			ripple.Size = Vector3.new(.1,width,width)
			ripple.Position = base+up*.12
			local rain = wet and wet[6]
			if rain then
				for i,bead in rain:GetChildren() do
					local source = wet and wet[(i-1)%4+1]
					if source and source:IsA("Attachment") and bead:IsA("BasePart") then
						local t = (now*1.46+i*.381966)%1
						local origin = source.WorldPosition
						local fall = math.max(0,origin.Y-base.Y-.13)
						local w = math.clamp(radius*.054,.1,.26)
						bead.Size = Vector3.new(w,w*(1.25+t*1.44),w)
						bead.Position = origin-up*fall*t*t+Vector3.new(math.cos(i*4),0,math.sin(i*4))*w*1.6
						bead.Transparency = .08+.92*(1-math.sin(t*math.pi))^3
					end
				end
			end
		end
		local shock = tr.Fx.Shock
		if shock and check and near(model:GetPivot().Position) then
			local start = math.random(1,4)
			for offset=0,2,2 do
				local i = (start+offset-1)%4+1
				local a,b = shock[i],shock[i%4+1]
				if a and b and a:IsA("Attachment") and b:IsA("Attachment") then
					local tip = b.WorldPosition+up*math.random(7,17)*.1
					Rx.arc(a.WorldPosition,tip,.16,rgb(236,104,255),.25)
					Juice.burst(tip,rgb(251,160,255),3,"spark",.37)
				end
			end
		end
		local mark = tr.Fx.Mark
		local reticle = mark and mark[1]
		if reticle then
			local diamond = reticle:FindFirstChild("Diamond") :: Frame?
			if diamond then
				diamond.Rotation = 45 + now * 90
				local stroke = diamond:FindFirstChildOfClass("UIStroke")
				if stroke then
					stroke.Transparency = 0.15 + 0.25 * math.sin(now * 8) ^ 2
				end
			end
		end
		local vuln = tr.Fx.Vuln
		local ring = vuln and vuln[2]
		if ring and ring:IsA("BasePart") then
			local base = tr.Base()
			ring.CFrame = CFrame.new(base + up * 0.14) * CFrame.Angles(0, now * 1.4, math.rad(90))
		end
	end
	return false
end)

return PowerFx
