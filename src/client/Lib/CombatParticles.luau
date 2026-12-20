--!strict
-- VFX PACK 112672322113504. Texturas isoladas, sem importar modelos ou scripts.
local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")
local Fx = {}
local white = Color3.new(1,1,1)
local up = Vector3.yAxis
local rgb = Color3.fromRGB
local range = NumberRange.new
local key = NumberSequenceKeypoint.new
local seq = NumberSequence.new
local fade = seq({key(0,0), key(.38,.07), key(1,1)})
local grid = Enum.ParticleFlipbookLayout.Grid4x4
local tex = {
	rim = 16951115765, shock = 16954602535, vortex = 17086022111, hit = 16937107174,
	streak = 16953209220, wind = 16669505937, bolt = 16676262776, curl = 16939611858,
	smoke = 14595543880, rocks = 12111686783, glow = 12082081459, shard = 12130244331,
	blast = 16954586568, star = 17087151546, wave = 11536435403, flare = 17086409913,
	leaf = 91438805053805, crack = 96459287799600, dark = 135612297166754,
}
function Fx.preload()
	local assets = {}
	for _, id in tex do table.insert(assets,"rbxassetid://"..id) end
	for _, id in {16953324078,17086075673,126941874734351,11589526610,15041986621} do
		table.insert(assets,"rbxassetid://"..id)
	end
	pcall(function() game:GetService("ContentProvider"):PreloadAsync(assets) end)
end

local function near(pos: Vector3): boolean
	local cam = workspace.CurrentCamera
	return not cam or (cam.CFrame.Position-pos).Magnitude < 125
end

local function at(pos: Vector3, lifetime: number): Attachment
	local a = Instance.new("Attachment")
	a.Name = "CombatFX"
	a.Parent = workspace.Terrain
	a.WorldPosition = pos
	Debris:AddItem(a,lifetime)
	return a
end

-- Todas as camadas de uma batida compartilham a mesma origem e limpeza.
local function layer(a: Instance, texture: number, color: Color3, life: number, size: NumberSequence): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Enabled, e.Rate = false, 0
	e.Texture = "rbxassetid://" .. texture
	e.LightInfluence, e.LightEmission = 0, .78
	e.Color = ColorSequence.new(color)
	e.Lifetime, e.Size, e.Speed = range(life), size, range(0)
	e.Rotation = range(-180,180)
	e.Transparency = fade
	e.Parent = a
	return e
end

local function expand(d: number): NumberSequence
	return seq({key(0,d*.16),key(.24,d*.75),key(.6,d*.95),key(1,d)})
end

local function flat(e: ParticleEmitter)
	e.Speed, e.EmissionDirection = range(.02), Enum.NormalId.Top
	e.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
end

local function animate(e: ParticleEmitter)
	e.FlipbookLayout = grid
	e.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
end

function Fx.focus(part: BasePart, color: Color3, width: number, duration: number)
	local origin = Instance.new("Attachment")
	origin.Parent = part
	for sign = -1,1,2 do
		local swirl = layer(origin,tex.wind,color,duration,seq(width,1))
		swirl.LockedToPart = true
		swirl.Rotation, swirl.RotSpeed = range(90*sign),range(sign*315)
		swirl.Transparency = seq({key(0,.93),key(.58,.34),key(1,.12)})
		swirl:Emit(1)
	end
	Debris:AddItem(origin,duration+.1)
end

local function flare(a: Attachment, color: Color3, k: number)
	local glow = layer(a,tex.glow,color,.21,seq(4.2*k,.65*k))
	glow.ZOffset = 1
	glow.Transparency = seq(.24,1)
	glow:Emit(1)
	local flash = layer(a,tex.flare,color:Lerp(white,.65),.115,seq(1.5*k,6.4*k))
	flash.Transparency = seq(.32,1)
	flash.Squash = seq(-.65)
	flash.Rotation = range(-6,6)
	flash.ZOffset = 1.6
	flash:Emit(1)
	local light = Instance.new("PointLight")
	light.Range, light.Color, light.Brightness = 5+k*2, color, 1.2*k
	light.Parent = a
	TweenService:Create(light,TweenInfo.new(.24),{Brightness=0}):Play()
end

local function rays(a: Attachment, color: Color3, k: number, count: number)
	local e = layer(a,tex.streak,color,.32,seq({key(0,.6*k),key(.13,3*k),key(1,0)}))
	e.Orientation = Enum.ParticleOrientation.VelocityParallel
	e.Rotation = range(0)
	e.Speed, e.Drag = range(19*k,44*k), 5
	e.SpreadAngle = Vector2.new(180,180)
	e.Color = ColorSequence.new(white,color)
	e.Lifetime = range(.19,.39)
	e.ZOffset = .6
	e:Emit(count)
end

function Fx.impact(pos: Vector3, color: Color3, power: number?)
	local k = power or 1
	local a = at(pos,.8)
	local hit = layer(a,tex.hit,color:Lerp(white,.2),.29,seq(4.3*k,6.1*k))
	hit.Transparency = seq(.18,1)
	animate(hit)
	hit.ZOffset = 1.4
	hit:Emit(1)
	if not near(pos) then return end
	flare(a,color,k)
	rays(a,color,k,math.floor(6+6*k))
	local arc = layer(a,tex.wind,color,.29,expand(6*k))
	arc.RotSpeed = range(330)
	arc.ZOffset = 1
	arc:Emit(1)
	if k >= 1.3 then
		local blast = layer(a,tex.blast,color:Lerp(white,.45),.085,expand(3.3*k))
		blast.Transparency = seq(.3,1)
		blast.ZOffset = 1.3
		blast:Emit(1)
	end
end

function Fx.shockwave(pos: Vector3, color: Color3, radius: number)
	local a = at(pos+up*.25,.95)
	local ring = layer(a,tex.shock,color,.42,expand(radius*2.15))
	flat(ring)
	ring:Emit(1)
	if not near(pos) then return end
	local spiral = layer(a,tex.wind,color:Lerp(white,.32),.58,expand(radius*1.9))
	flat(spiral)
	spiral.RotSpeed = range(255)
	spiral.Transparency = seq(.2,1)
	spiral:Emit(1)
	local echo = layer(a,tex.rim,color,.65,expand(radius*1.58))
	flat(echo)
	echo:Emit(1)
end

function Fx.groundBreak(pos: Vector3, color: Color3, radius: number)
	Fx.shockwave(pos,color,radius)
	if not near(pos) then return end
	local a = at(pos+up*.22,1.42)
	local crack = layer(a,tex.crack,rgb(62,38,32),1.25,seq({key(0,1),key(.09,radius*1.54),key(1,radius*1.6)}))
	flat(crack)
	crack.LightEmission = 0
	crack:Emit(1)
	local smoke = layer(a,tex.smoke,rgb(210,185,150),.74,expand(radius*1.38))
	animate(smoke)
	flat(smoke)
	smoke.LightEmission = .06
	smoke.Transparency = seq(.38,1)
	smoke:Emit(1)
	local debris = layer(a,tex.rocks,white,.7,seq({key(0,.4),key(.2,.87,.36),key(1,.04)}))
	debris.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid2x2
	debris.FlipbookMode = Enum.ParticleFlipbookMode.Random
	debris.LightEmission = 0
	debris.Speed = range(14,24)
	debris.Acceleration = -up*64
	debris.SpreadAngle = Vector2.new(48,48)
	debris.RotSpeed = range(-330,330)
	debris:Emit(12)
end

-- O núcleo permanece preso ao projétil. As brasas soltam-se no espaço.
function Fx.coat(part: BasePart, color: Color3, diameter: number)
	local a = Instance.new("Attachment")
	a.Name = "Plasma"
	a.Parent = part
	local glow = layer(a,tex.glow,color,.14,seq(3.3*diameter,2.7*diameter))
	local vortex = layer(a,tex.vortex,color:Lerp(white,.25),.2,seq(1.6*diameter,2.8*diameter))
	vortex.RotSpeed = range(440)
	for _, e in {glow,vortex} do
		e.LockedToPart = true
		e.Transparency = seq(.22,1)
		e.Rate, e.Enabled = 15,true
		e:Emit(1)
	end
	local embers = layer(a,tex.shard,color,.31,seq(.7*diameter,0))
	embers.Speed = range(3,7)
	embers.SpreadAngle = Vector2.new(180,180)
	embers.RotSpeed = range(-270,270)
	embers.Rate, embers.Enabled = 35,true
	return function()
		glow.Enabled, vortex.Enabled, embers.Enabled = false,false,false
	end
end

function Fx.spell(pos: Vector3, color: Color3, charged: boolean)
	local k = if charged then 1.38 else .91
	Fx.impact(pos,color,k)
	if not near(pos) then return end
	local a = at(pos,.88)
	local electric = layer(a,tex.bolt,if charged then rgb(255,149,28) else rgb(99,230,255),.46,expand(10*k))
	animate(electric)
	electric.ZOffset = 1.2
	electric:Emit(if charged then 3 else 2)
	local swirl = layer(a,tex.curl,color,.45,seq(7*k,11*k))
	animate(swirl)
	swirl.RotSpeed = range(-175)
	swirl:Emit(2)
	if charged then
		task.delay(.105,function()
			if not a.Parent then return end
			local star = layer(a,tex.star,white,.43,seq(1.6,0))
			star.Speed, star.Drag = range(14,30), 4
			star.SpreadAngle = Vector2.new(180,180)
			star:Emit(14)
			rays(a,color,1.25,12)
		end)
	end
end

-- Rastro duplo de curta duração nas laterais do corpo. Não toca no rig.
function Fx.leap(model: Model, height: number, color: Color3, duration: number)
	local body = model.PrimaryPart
	if not body or not near(body.Position) then return end
	local center = model:GetPivot().Position + up*height*.48
	for side = -1,1,2 do
		local edge = center + body.CFrame.RightVector*side*height*.29
		local a,b = Instance.new("Attachment"),Instance.new("Attachment")
		a.Parent,b.Parent = body,body
		a.WorldPosition,b.WorldPosition = edge+up*.29,edge-up*.29
		local ribbon = Instance.new("Trail")
		ribbon.Attachment0,ribbon.Attachment1 = a,b
		ribbon.FaceCamera, ribbon.LightEmission = true,.93
		ribbon.Color = ColorSequence.new(white,color)
		ribbon.Lifetime = .24
		ribbon.WidthScale = seq({key(0,.25),key(.22,1),key(1,0)})
		ribbon.Transparency = seq(.06,1)
		ribbon.Parent = a
		task.delay(duration,function() ribbon.Enabled = false end)
		Debris:AddItem(a,duration+.3)
		Debris:AddItem(b,duration+.3)
	end
end

function Fx.heal(base: Vector3, height: number, tint: Color3?)
	local mint = tint or rgb(83,255,164)
	local a = at(base+up*.25,1.45)
	Fx.shockwave(base,mint,4.5)
	local stream = layer(a,tex.streak,mint,.65,seq({key(0,0),key(.24,1.8),key(1,0)}))
	stream.Rotation = range(0)
	stream.Speed = range(6,10)
	stream.SpreadAngle = Vector2.new(26,26)
	stream:Emit(14)
	for i=1,3 do
		task.delay(.1*i,function()
			if not a.Parent then return end
			local halo = layer(a,tex.rim,mint,.78,seq({key(0,3),key(.45,6),key(1,1)}))
			flat(halo)
			halo.Speed = range(height*1.45)
			halo:Emit(1)
		end)
	end
	local motes = layer(a,tex.star,white,1.04,seq({key(0,.1),key(.5,.77),key(1,0)}))
	motes.Speed,motes.SpreadAngle = range(4,9),Vector2.new(30,30)
	motes:Emit(14)
end

function Fx.guard(bubble: BasePart, color: Color3, duration: number)
	local a = Instance.new("Attachment")
	a.Parent = bubble
	local rim = layer(a,tex.rim,color,duration,seq({key(0,2),key(.06,10),key(.92,10),key(1,8)}))
	rim.LockedToPart = true
	rim.Transparency = seq({key(0,.2),key(.2,.56),key(.85,.58),key(1,1)})
	rim:Emit(1)
	local orbit = layer(a,tex.wind,color:Lerp(white,.26),duration,seq({key(0,1),key(.08,9.8),key(1,9.4)}))
	flat(orbit)
	orbit.LockedToPart = true
	orbit.RotSpeed = range(150)
	orbit.Transparency = seq(.24,.78)
	orbit:Emit(2)
end

return Fx
