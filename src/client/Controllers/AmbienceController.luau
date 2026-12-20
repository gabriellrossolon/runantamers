--!strict
-- Vida ambiente local. As posições são do mundo, com renovação ao deixar a área.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Storage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local UserInputService = game:GetService("UserInputService")
local Forest = require(Storage.Shared.Config.ForestZones)
local Juice = require(script.Parent.Parent.Lib.Juice)
local player = Players.LocalPlayer
local Controller = {}
local V, CF, A, rgb = Vector3.new, CFrame.new, CFrame.Angles, Color3.fromRGB
local sin, cos, pi = math.sin, math.cos, math.pi
local rng = Random.new()
local function rand(lo: number, hi: number): number
	return rng:NextNumber(lo,hi)
end

local function bead(parent: Instance, name: string, size: Vector3, color: Color3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false,false,false,false
	p.Material = Enum.Material.SmoothPlastic
	p.Size, p.Color = size, color
	local shape = Instance.new("SpecialMesh")
	shape.MeshType = Enum.MeshType.Sphere
	shape.Parent = p
	p.Parent = parent
	return p
end

local butterflies = {rgb(255,157,43),rgb(71,222,244),rgb(210,141,251),rgb(255,117,94)}
local ink = rgb(42,34,65)
local function butterfly(parent: Instance, index: number)
	local color = butterflies[(index-1)%#butterflies+1]
	local body = bead(parent,"Butterfly",V(.07,.08,.39),ink)
	local wings = {}
	for _,sign in {-1,1} do
		local upper = bead(parent,"Forewing",V(.43,.048,.32),color)
		local lower = bead(parent,"Hindwing",V(.28,.044,.25),color:Lerp(ink,.27))
		local edge = bead(parent,"Edge",V(.48,.034,.37),ink)
		local dot = bead(parent,"Eyespot",V(.087,.055,.083),rgb(255,244,185))
		table.insert(wings,{sign=sign,upper=upper,lower=lower,edge=edge,dot=dot})
	end
	return function(pos: Vector3, t: number, fade: number)
		-- O corpo segue a tangente do voo, as duas asas dobram no tórax.
		local u = t*1.36
		local path = V(1.6*sin(u),.46*sin(2*u)+.18*cos(4*u),1.1*sin(1.5*u))
		local c = CFrame.lookAlong(pos+path,V(1.6*cos(u),.34*cos(2*u),1.65*cos(1.5*u)))
		body.CFrame,body.Transparency = c,fade
		local flap = .34 + .93*sin(t*32+sin(t*3.5)*1.8)
		for _,w in wings do
			local sign = w.sign
			local hinge = c*A(0,0,sign*flap)
			local upper = hinge*CF(sign*.23,0,-.115)*A(0,sign*.47,0)
			w.upper.CFrame,w.edge.CFrame = upper,upper
			w.lower.CFrame = hinge*CF(sign*.18,0,.1)*A(0,-sign*.44,0)
			w.dot.CFrame = upper*CF(sign*.095,0,0)
			w.upper.Transparency,w.lower.Transparency,w.edge.Transparency,w.dot.Transparency = fade,fade,fade,fade
		end
	end
end

local function firefly(parent: Instance)
	local p = bead(parent,"Firefly",V(.094,.094,.094),rgb(255,244,145))
	p.Material = Enum.Material.Neon
	local light = Instance.new("BillboardGui")
	light.Size = UDim2.fromScale(1.28,1.28)
	light.LightInfluence = 0
	light.MaxDistance = 65
	light.Parent = p
	local glow = Instance.new("ImageLabel")
	glow.Image = Juice.PFX.glow
	glow.ImageColor3 = rgb(210,255,93)
	glow.BackgroundTransparency = 1
	glow.Size = UDim2.fromScale(1,1)
	glow.Parent = light
	return function(pos: Vector3, t: number, fade: number)
		p.Position = pos+V(1.6*sin(t*.95),.62*sin(t*1.7)+.18*cos(t*3),1.3*cos(t*.71))
		local pulse = (.5+.5*sin(t*2.47+sin(t)))^2
		p.Transparency = 1-(1-fade)*(.23+.77*pulse)
		glow.ImageTransparency = 1-(1-fade)*(.08+.74*pulse)
	end
end

local function petal(parent: Instance)
	local p = bead(parent,"Petal",V(.21,.044,.38)*rand(.72,1.24),Color3.new(1,1,1))
	local speed = rand(.85,1.3)
	return function(pos: Vector3,t: number,fade: number,age: number,wind: Vector3,color: Color3)
		local drift = wind*(age*speed) + V(sin(t*2)*1.15,-age*2.5+.5*cos(t*2.7),1.25*cos(t*1.67))
		p.CFrame = CF(pos+drift)*A(t*1.85,t*.9,sin(t*2.9)*1.2)
		p.Transparency,p.Color = fade,color
	end
end

-- Objetos distantes têm paralaxe suave. A altura do horizonte não segue os saltos.
local function skyline(parent: Instance)
	local assets = Storage:FindFirstChild("Assets")
	local templates = assets and assets:FindFirstChild("RunanSky")
	local update = {} :: { (Vector3,number)->() }
	if not templates then return update end
	local function add(name: string, angle: number, distance: number, altitude: number, height: number)
		local source = templates:FindFirstChild(name)
		if not source or not source:IsA("MeshPart") then return end
		local mesh = source:Clone()
		mesh.Size *= height/mesh.Size.Y
		mesh.Parent = parent
		local floating = name=="balloon"
		local bearing = math.rad(angle)
		table.insert(update,function(center,t)
			local a = bearing + (if floating then t*.011 else 0)
			local direction = V(sin(a),0,-cos(a))
			local rise = sin(.29*t+bearing)*(if floating then 4 else 1.6)
			local location = center+direction*distance+V(0,altitude+rise,0)
			mesh.CFrame = CFrame.lookAlong(location,-direction)*A(0,bearing*.35,if floating then sin(t*.6)*.04 else 0)
		end)
	end
	add("island",-28,485,133,74)
	add("island",109,660,174,61)
	add("island",201,570,122,53)
	add("balloon",21,262,83,22)
	return update
end

type Mote = {
	kind: string, index: number, age: number, life: number, phase: number,
	pos: Vector3, color: Color3, visible: boolean,
	move: (Vector3,number,number,number,Vector3,Color3)->(),
}

local function flowers(center: Vector3): {Vector3}
	local nearby = {}
	for _,p in CollectionService:GetTagged("RunanFlowers") do
		if p:IsA("BasePart") and p:IsDescendantOf(workspace) and (p.Position-center).Magnitude<53 then
			table.insert(nearby,p.Position+Vector3.yAxis*(p.Size.Y*.5+.9))
		end
	end
	return nearby
end

function Controller.Start()
	local mobile = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	local scene = Instance.new("Folder")
	scene.Name = "RunanAir"
	scene.Parent = workspace
	local horizon = skyline(scene)
	local pool = {} :: {Mote}
	local function add(kind: string, count: number, make: any)
		for i=1,count do
			table.insert(pool,{
				kind=kind,index=i,age=0,life=0,phase=rand(0,27),pos=Vector3.zero,
				color=Color3.new(1,1,1),visible=true,move=make(scene,i),
			})
		end
	end
	add("wing",if mobile then 3 else 5,butterfly)
	add("light",if mobile then 12 else 22,firefly)
	add("petal",if mobile then 20 else 36,petal)
	local ground = RaycastParams.new()
	ground.FilterType = Enum.RaycastFilterType.Include
	ground.FilterDescendantsInstances = {workspace.Terrain}
	local last = Vector3.new(0,-5000,0)
	local blooms = {} :: {Vector3}
	local elapsed,refresh = 0,0
	local time = 0
	local nilWind = V(1.5,0,-.65)
	local skyCenter = Vector3.zero

	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < (if mobile then 1/24 else 1/40) then return end
		local step = math.min(elapsed,.15)
		elapsed = 0
		time += step
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local camera = workspace.CurrentCamera
		if not camera or not root or not root:IsA("BasePart") or player:GetAttribute("Cinema") then
			scene.Parent = nil
			refresh = 0
			return
		end
		scene.Parent = workspace
		local center = root.Position
		local distance = (center-last).Magnitude
		local jump = distance > 70
		if jump then
			skyCenter = center
		else
			skyCenter = skyCenter:Lerp(center,1-math.exp(-step*.28))
		end
		for _,move in horizon do move(skyCenter,time) end
		refresh -= step
		if jump or refresh<=0 then
			blooms = flowers(center)
			refresh = 2
		end
		last = center
		local zone = Forest.at(center)
		local dusk = zone=="Moon" or zone=="Hollow" or zone=="Fen" or zone=="Caps"
		local flowering = zone=="Bloom" or zone=="Amber" or zone==nil
		local combat = player:GetAttribute("BattleTarget")~=nil
		local wind = workspace.GlobalWind*V(.18,0,.18)
		if wind.Magnitude < .1 then wind = nilWind end
		local gust = wind*(1+.32*sin(time*.57))
		local function start(m: Mote)
			local angle = rand(0,2*pi)
			local dir = V(sin(angle),0,cos(angle))
			local origin = center+dir*rand(9,35)
			local hit = workspace:Raycast(origin+V(0,20,0),V(0,-52,0),ground)
			local base = if hit then hit.Position else origin-V(0,3,0)
			if m.kind=="wing" then
				m.life = rand(6,11)
				m.pos = if #blooms>0 and m.index%3~=0 then blooms[rng:NextInteger(1,#blooms)] else base+V(0,rand(2,4.5),0)
			elseif m.kind=="light" then
				m.life = rand(4,9)
				m.pos = base+V(0,rand(1.8,6),0)
			else
				m.life = rand(4.2,7)
				m.pos = base+V(0,m.life*2.5+1,0)-wind*m.life*.5
				m.color = if zone=="Amber" then rgb(255,171,57)
					elseif dusk then rgb(162,184,255)
					elseif zone=="Bloom" or zone==nil then rgb(255,rng:NextInteger(139,211),203)
					else rgb(206,227,101)
			end
			m.age = if jump or not m.visible then rand(.08,.88)*m.life else 0
		end
		for _,m in pool do
			local active = if m.kind=="wing" then not combat and (not dusk or m.index<=2)
				elseif m.kind=="light" then m.index<=(if combat then 3 elseif dusk then 22 else 7)
				else m.index<=(if combat then 4 elseif flowering then 36 else 15)
			if not active then
				if m.visible then m.move(m.pos,time,1,0,gust,m.color) end
				m.visible = false
				continue
			end
			m.age += step
			if jump or not m.visible or m.age>=m.life or (m.pos-center).Magnitude>59 then start(m) end
			m.visible = true
			local d = (m.pos-camera.CFrame.Position).Magnitude
			local alpha = math.clamp(math.min(m.age,m.life-m.age,(d-5)/6,(55-d)/12),0,1)
			m.move(m.pos,time+m.phase,1-alpha,m.age,gust,m.color)
		end
	end)
end

return Controller
