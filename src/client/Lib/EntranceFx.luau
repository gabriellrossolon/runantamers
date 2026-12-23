--!strict
-- Os tempos de preparação e contato vêm de SkillLaunch e SkillUsed.
local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")
local Fx = require(script.Parent.CombatParticles)
local Entrance = {}
local up = Vector3.yAxis
local rgb = Color3.fromRGB
local white = Color3.new(1,1,1)
local key = NumberSequenceKeypoint.new
local seq = NumberSequence.new
local range = NumberRange.new
local leaf = "rbxassetid://91438805053805"
local rim = "rbxassetid://16953324078"
local wind = "rbxassetid://16669505937"
local smoke = "rbxassetid://14595543880"
local star = "rbxassetid://17087151546"
local dark = "rbxassetid://135612297166754"
local rock = "rbxassetid://12111686783"
local violet = rgb(157,67,255)
local function visible(p: Vector3): boolean
	local camera = workspace.CurrentCamera
	return not camera or (camera.CFrame.Position-p).Magnitude < 120
end
local function anchor(pos: Vector3): Attachment
	local a = Instance.new("Attachment")
	a.Name = "EntranceFX"
	a.Parent = workspace.Terrain
	a.WorldPosition = pos
	Debris:AddItem(a,1.65)
	return a
end
local function emitter(a: Attachment, image: string, color: Color3, life: number, size: NumberSequence): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Enabled, e.Rate = false,0
	e.Texture = image
	e.Color = ColorSequence.new(color)
	e.Size, e.Lifetime = size,range(life)
	e.Speed = range(0)
	e.LightEmission, e.LightInfluence = .64,0
	e.Transparency = seq({key(0,0),key(.55,.08),key(1,1)})
	e.Parent = a
	return e
end

local function leaves(a: Attachment, color: Color3, count: number)
	local e = emitter(a,leaf,color,1.16,seq({key(0,.08),key(.17,1.14,.33),key(1,.15)}))
	e.Color = ColorSequence.new(rgb(251,255,150),color)
	e.Speed, e.SpreadAngle = range(11,24),Vector2.new(68,68)
	e.Acceleration, e.Drag = -up*15,2
	e.Rotation, e.RotSpeed = range(-180,180),range(-460,460)
	e.LightEmission = .2
	e:Emit(count)
end

-- Feixes curvos surgem do solo, estreitam em direção à ponta e recolhem.
local function root(base: Vector3, dir: Vector3, height: number, color: Color3)
	local a,b = anchor(base),anchor(base)
	a.WorldAxis = (dir*.64+up).Unit
	b.WorldAxis = (up-dir*1.4).Unit
	local beam = Instance.new("Beam")
	beam.Attachment0,beam.Attachment1 = a,b
	beam.FaceCamera,beam.Segments = true,12
	beam.Width0,beam.Width1 = .1,.03
	beam.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0,rgb(86,48,30)),
		ColorSequenceKeypoint.new(.52,rgb(170,112,53)),
		ColorSequenceKeypoint.new(1,color),
	})
	beam.Transparency = seq(0)
	beam.LightEmission,beam.LightInfluence = .07,0
	beam.Parent = a
	local tip = base+up*height-dir*.6
	local rise = TweenInfo.new(.21,Enum.EasingStyle.Quart,Enum.EasingDirection.Out)
	TweenService:Create(b,rise,{Position=tip}):Play()
	TweenService:Create(beam,rise,{CurveSize0=height*.78,CurveSize1=height*.44,Width0=1.65}):Play()
	task.delay(.19,function()
		if not b.Parent then return end
		leaves(b,color,4)
		TweenService:Create(beam,TweenInfo.new(.34),{Width0=0,Width1=0}):Play()
		TweenService:Create(b,TweenInfo.new(.39,Enum.EasingStyle.Quad,Enum.EasingDirection.In),{Position=base}):Play()
	end)
end

local function eclipse(a: Attachment, duration: number, opening: boolean)
	-- O disco fica acima do chão mesmo nas criaturas pequenas.
	a.WorldPosition += up*1.95
	local size = if opening then seq(.5,5.5) else seq({key(0,5.5),key(.19,6),key(.54,.4),key(1,0)})
	local core = emitter(a,dark,rgb(36,10,66),duration,size)
	core.LightEmission,core.ZOffset = 0,1.2
	core.RotSpeed = range(-310)
	core.Transparency = seq(.18,.48)
	core:Emit(1)
	local halo = emitter(a,rim,violet,duration,size)
	halo.ZOffset,halo.LightEmission = 1.34,1
	halo.Transparency = seq(.04,.12)
	halo:Emit(1)
	local arc = emitter(a,wind,rgb(237,133,255),duration,size)
	arc.RotSpeed,arc.ZOffset = range(535),1.5
	arc.Rotation = range(0)
	arc:Emit(1)
	local counter = emitter(a,wind,rgb(133,98,255),duration,size)
	counter.RotSpeed,counter.ZOffset = range(-370),1.54
	counter.Rotation = range(180)
	counter:Emit(1)
	if opening then
		local haloStars = emitter(a,star,rgb(229,176,255),duration,seq(.7,0))
		haloStars.Speed = range(7,16)
		haloStars.SpreadAngle = Vector2.new(180,180)
		haloStars:Emit(12)
	end
end

function Entrance.roots(move: string, ground: Vector3, radius: number)
	if not visible(ground) then return end
	local quake, fist = move=="Quake", move=="Crush"
	local color = if fist then rgb(255,171,51) else rgb(159,248,63)
	local n = if quake then 16 elseif fist then 6 else 8
	Fx.shockwave(ground,color,radius)
	leaves(anchor(ground+up*.5),color,if quake then 35 else 16)
	for i=1,n do
		local angle = i*math.pi*2/n
		local dir = Vector3.new(math.cos(angle),0,math.sin(angle))
		local offset = radius*(if quake then .87 elseif fist then .55 elseif i%2==1 then .38 else .8)
		local h = if quake then 7+i%4 elseif fist then 8 else 4+i%3
		root(ground+dir*offset,dir,h,color)
		if quake then
			Fx.groundBreak(ground+dir*offset,color,2)
		end
	end
end

function Entrance.launch(d: any, point: Vector3, travel: number, color: Color3)
	if not visible(point) then return end
	if d.Entry == "Meteor" then
		-- A rocha ganha velocidade durante a queda e alcança o alvo no contato.
		local a = anchor(point+up*11)
		local stone = emitter(a,if d.Slow then rock else star,color,travel,seq(2.5,5.6))
		if d.Slow then stone.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid2x2 end
		stone.FlipbookMode = Enum.ParticleFlipbookMode.Random
		stone.RotSpeed,stone.LightEmission = range(165),0
		stone.Transparency = seq(0)
		stone.Acceleration = -up*(22/(travel*travel))
		stone:Emit(1)
		local lines = emitter(a,"rbxassetid://16953209220",rgb(255,174,75),travel,seq(2,7))
		lines.EmissionDirection = Enum.NormalId.Bottom
		lines.Speed = range(30,40)
		lines.SpreadAngle = Vector2.new(12,12)
		lines:Emit(8)
	elseif d.Entry == "Rift" then
		eclipse(anchor(point),travel,true)
	elseif d.Entry == "Slam" or d.Entry == "Sprout" then
		local e = emitter(anchor(point),wind,color,travel,seq(9,1))
		e.RotSpeed = range(-320)
		e:Emit(2)
	end
end

function Entrance.contact(d: any, ground: Vector3, pos: Vector3, color: Color3, index: number, final: boolean)
	if not visible(pos) then return end
	if d.Root then
		Entrance.roots("Thorns",ground,4)
		Fx.shockwave(ground,color,5)
	elseif d.Entry == "Meteor" and d.Vulnerable then
		Fx.groundBreak(ground,color,6)
		Fx.spell(pos,color,true)
	elseif d.Haste then
		Fx.shockwave(ground,color,5)
		Fx.shockwave(ground+up*.6,color,8)
		if d.Entry == "Sprout" then leaves(anchor(ground),color,10) end
	elseif d.Thorns then
		Entrance.roots("Thorns",ground,5)
		Fx.shockwave(ground,color,7)
		leaves(anchor(ground+up*.45),rgb(255,137,210),22)
	elseif d.Fortify and not d.Taunt then
		Entrance.roots("Quake",ground,8)
	elseif d.TeamHeal then
		local mint = rgb(86,230,97)
		Fx.shockwave(ground,mint,7)
		leaves(anchor(ground+up*.45),mint,21)
		for i=1,7 do
			local angle = i*math.pi*2/7
			local p = ground+Vector3.new(math.cos(angle)*3,.4,math.sin(angle)*3)
			local sprout = emitter(anchor(p),leaf,mint,.64,seq({key(0,0),key(.25,2),key(1,.1)}))
			sprout.Rotation = range(-50,50)
			sprout.Speed = range(6,9)
			sprout.Drag = 3
			sprout:Emit(2)
		end
	elseif d.Taunt then
		Fx.groundBreak(ground,rgb(255,165,71),7)
		for i=1,6 do
			local angle = i*math.pi/3
			local dir = Vector3.new(math.cos(angle),0,math.sin(angle))
			task.delay(.02*i,function()
				root(ground+dir*3.6,dir,if i%2==0 then 5.2 else 3.8,rgb(128,234,55))
			end)
		end
	elseif d.Entry == "Meteor" then
		Fx.groundBreak(ground,rgb(255,178,77),9)
		local dust = emitter(anchor(ground+up*.6),smoke,rgb(212,170,121),.82,seq(3,6))
		dust.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
		dust.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
		dust.LightEmission = .08
		dust.Speed, dust.Drag = range(14,23),3
		dust.SpreadAngle = Vector2.new(78,78)
		dust:Emit(7)
	elseif d.Kind == "Dash" then
		local slash = emitter(anchor(pos),wind,rgb(130,255,238),.36,seq(4,13))
		slash.Rotation = range(if index%2==0 then 135 else 30)
		slash.RotSpeed = range(if index%2==0 then 390 else -390)
		slash.ZOffset = 2
		slash:Emit(1)
		if final then
			Fx.shockwave(ground,color,7)
			leaves(anchor(pos),rgb(96,228,174),12)
		end
	elseif d.Poison then
		local a = anchor(pos)
		local pink = rgb(255,106,174)
		local spores = emitter(a,"rbxassetid://17086075673",pink,.86,seq({key(0,.1),key(.21,.78,.4),key(1,.06)}))
		spores.Speed,spores.Drag = range(7,19),3
		spores.Acceleration,spores.SpreadAngle = up*4,Vector2.new(118,118)
		spores:Emit(6)
		if final then
			local cloud = emitter(a,smoke,rgb(218,92,248),.82,seq(4,11))
			cloud.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
			cloud.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
			cloud:Emit(1)
			Fx.shockwave(ground,pink,6)
		end
	elseif d.Entry == "Rift" then
		local a = anchor(pos)
		eclipse(a,.48,false)
		Fx.shockwave(ground,color,5)
		task.delay(.24,function()
			if not a.Parent then return end
			Fx.shockwave(ground,violet,9)
			local stars = emitter(a,star,rgb(227,152,255),.72,seq(1.36,0))
			stars.Speed,stars.SpreadAngle = range(12,29),Vector2.new(180,180)
			stars.Drag = 3
			stars:Emit(18)
			Fx.spell(a.WorldPosition,violet,false)
		end)
	else
		Fx.shockwave(ground,color,6)
	end
end
return Entrance
