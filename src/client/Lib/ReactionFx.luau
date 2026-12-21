--!strict
-- Geometria efêmera compartilhada pelas magias e reações. Nenhuma peça pertence ao alvo.
local Tween = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local Juice = require(script.Parent.Juice)
local Fx = require(script.Parent.CombatParticles)
local Audio = require(script.Parent.Audio)
local Locale = require(game.ReplicatedStorage.Shared.Locale)
local Rx = {}
local up = Vector3.yAxis
local rgb = Color3.fromRGB
local white = Color3.new(1,1,1)
local ice = rgb(120,225,255)
local fire = rgb(255,99,24)
local green = rgb(146,255,49)
local violet = rgb(236,104,255)

local function piece(parent: Instance, cf: CFrame, size: Vector3, tint: Color3, alpha: number): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Material = Enum.Material.Neon
	p.Color, p.Transparency, p.Size, p.CFrame = tint, alpha, size, cf
	p.Parent = parent
	return p
end

local function life(name: string, duration: number): Model
	local group = Instance.new("Model")
	group.Name = name
	group.Parent = Juice.folder()
	Debris:AddItem(group, duration)
	return group
end

local function radial(angle: number): Vector3
	return Vector3.new(math.cos(angle),0,math.sin(angle))
end

function Rx.arc(a: Vector3, b: Vector3, width: number, tint: Color3, duration: number?)
	local length = (b-a).Magnitude
	if length < .05 then return end
	local n = math.clamp(math.ceil(length*1.4),3,10)
	local seconds = duration or .17
	local group = life("Arc",seconds+.025)
	local prev = a
	for j=1,n do
		local tip = if j==n then b else a:Lerp(b,j/n) + radial(math.random()*6.28)*length/n*.52
		local span = (tip-prev).Magnitude
		if span > .01 then
			local cf = CFrame.lookAt((tip+prev)*.5,tip)
			local p = piece(group,cf,Vector3.new(width,width,span+width),if j%3==0 then white else tint,.04)
			Tween:Create(p,TweenInfo.new(seconds,Enum.EasingStyle.Quad,Enum.EasingDirection.In),
				{Transparency=1,Size=Vector3.new(.02,.02,span)}):Play()
		end
		prev = tip
	end
end

-- A casca persiste até StFrozen expirar. As faces laterais brotam do chão.
function Rx.shell(model: Model): Model
	local cf, size = model:GetBoundingBox()
	local group = Instance.new("Model")
	group.Name = "FrostShell"
	group.Parent = Juice.folder()
	-- Uma única massa de gelo, com veios claros nas arestas e lascas inclinadas na base.
	local foot = cf.Position-up*size.Y*.5
	local width = math.max(size.X,size.Z)*1.11
	local h = math.max(size.Y*1.12,width*.76)
	local root = CFrame.new(foot)*CFrame.Angles(0,select(2,cf:ToOrientation()),0)
	local function grow(target: CFrame, extent: Vector3, color: Color3, alpha: number, crystal: boolean)
		local start = target-up*(target.Position.Y-foot.Y)*.96
		local p = piece(group,start,extent*Vector3.new(1,.04,1),color,1)
		if crystal then
			p.Material = Enum.Material.Ice
			p.Reflectance = .09
		end
		Tween:Create(p,TweenInfo.new(.24,Enum.EasingStyle.Back,Enum.EasingDirection.Out),
			{Size=extent,CFrame=target,Transparency=alpha}):Play()
	end
	grow(root*CFrame.new(0,h*.5,0),Vector3.new(width,h,width),rgb(51,173,242),.56,true)
	local rim = math.clamp(width*.024,.05,.21)
	for i=0,3 do
		local side = root*CFrame.Angles(0,i*math.pi*.5,0)*CFrame.new(0,0,width*.5)
		grow(side*CFrame.new(width*.5,h*.5,0),Vector3.new(rim,h,rim),ice,.38,false)
		for _,y in {rim,h-rim} do
			grow(side*CFrame.new(0,y,0),Vector3.new(width,rim,rim),white,.43,false)
		end
		for j=1,2 do
			local length = width*(if j==1 then .39 else .2)
			grow(side*CFrame.new(width*(.1+j*.084),h*.71,rim*.3)*CFrame.Angles(0,0,-.55),
				Vector3.new(rim,length,rim*.5),white,.38,false)
			local height = h*(if j==1 then .34 else .21)
			local target = side*CFrame.new((j-1.5)*width*.57,height*.5,0)*CFrame.Angles(.35,.65,.16)
			grow(target,Vector3.new(width*.17,height,width*.17),ice,.21,true)
		end
	end
	Juice.burst(foot+up*.4,ice,12,"shards",.68)
	return group
end

-- Hélices segmentadas; a ponta de cada ramo se fecha em volta do alvo.
function Rx.vines(base: Vector3, h: number, radius: number, count: number, mode: string): Model
	local held = mode=="Root"
	local group = if held then Instance.new("Model") else life(mode,1)
	if held then
		group.Name = "RootVines"
		group.Parent = Juice.folder()
	end
	local wilt, burn = mode=="Wither", mode=="Wildfire"
	for i=1,count do
		local angle = i*2*math.pi/count
		local prev = base + radial(angle)*radius*1.22
		for j=1,4 do
			local f = j/4
			local tip = base + radial(angle+f*1.55)*radius*(1.2-f*.48) + up*h*f*(.52+.15*(i%2))
			local cf = CFrame.lookAt((prev+tip)*.5,tip)
			local w = math.clamp(h*.08,.18,.55)*(1.2-.5*f)
			local extent = Vector3.new(w,w,(tip-prev).Magnitude+w*.6)
			local p = piece(group,CFrame.new(prev)*cf.Rotation,extent*.08,rgb(67,144,44),0)
			p.Material = Enum.Material.SmoothPlastic
			local delayTime = if wilt or burn then 0 else j*.041
			Tween:Create(p,TweenInfo.new(.13,Enum.EasingStyle.Back,Enum.EasingDirection.Out,0,false,delayTime),
				{CFrame=cf,Size=extent,Color=if burn then fire elseif wilt then rgb(43,19,56) else green:Lerp(rgb(26,121,52),1-f)}):Play()
			if burn or wilt then
				Juice.burst(tip,if burn then fire else rgb(73,26,94),3,if burn then "comet" else "smoke",.48)
			end
			if held then
				if j>=3 then
					local leaf = piece(group,cf*CFrame.Angles(.67,0,.6),Vector3.one*.04,green,0)
					leaf.Shape, leaf.Material = Enum.PartType.Ball, Enum.Material.SmoothPlastic
					Tween:Create(leaf,TweenInfo.new(.19,Enum.EasingStyle.Back,Enum.EasingDirection.Out,0,false,delayTime+.1),
						{Position=tip+up*w,Size=Vector3.new(w*1.67,w*.55,w*3.6)}):Play()
				end
				prev = tip
				continue
			end
			task.delay(if burn then .17 else .51,function()
				if not p.Parent then return end
				Tween:Create(p,TweenInfo.new(.34,Enum.EasingStyle.Quad,Enum.EasingDirection.In),
					{Transparency=1,Size=extent*.18,Position=if wilt then tip-up*(tip.Y-base.Y) else tip}):Play()
			end)
			prev = tip
		end
	end
	return group
end

local function shatter(pos: Vector3, radius: number)
	local group = life("IceShards",.66)
	for i=1,18 do
		local dir = radial(i*2.4)
		local cf = CFrame.new(pos+dir*radius*.5)*CFrame.Angles(i,i*.7,0)
		local size = Vector3.new(.21,.55+math.random(),.29)
		local p = piece(group,cf,size,ice:Lerp(white,math.random()*.72),.16)
		local delta = dir*(radius+math.random()*4)+up*(math.random()-.34)*radius*2
		Tween:Create(p,TweenInfo.new(.6,Enum.EasingStyle.Quart,Enum.EasingDirection.Out),
			{CFrame=(cf+delta)*CFrame.Angles(3,1,2),Size=size*.07,Transparency=1}):Play()
	end
end

type SoundPair = { string | number }
local sounds: {[string]: SoundPair} = {
	Electrocute={"CaptureHit",1.55,"EggCrack",1.65},
	Wildfire={"Foliage",.82,"CaptureHit",.61},
	Steam={"DodgeWhoosh",.72,"LassoThrow",1.24},
	Freeze={"EggShimmer",1.42,"EggCrack",.72},
	Shatter={"EggCrack",1.32,"Sparkle",1.62},
	Toxic={"Chomp",.68,"CaptureHit",.83},
	Wither={"Foliage",.59,"CaptureMiss",.8},
}

function Rx.play(model: Model, base: Vector3, msg: {Id:string?, Damage:number?, Stacks:number?, Resisted:boolean?, State:string?}, tint: Color3, mine: boolean)
	local cf, size = model:GetBoundingBox()
	local pos = cf.Position
	local camera = workspace.CurrentCamera
	if camera and (camera.CFrame.Position-pos).Magnitude>155 then return end
	local labelAt = pos+up*(size.Y*.5+1)
	local r = math.clamp(math.max(size.X,size.Z)*.5,1,7)
	local id = msg.Id
	if not id then
		Juice.worldText(labelAt+up*1.5,Locale.t("st."..tostring(msg.State)),tint,31)
		Juice.burst(pos,tint,12,"spark",.84)
		Fx.shockwave(base,tint,r+2)
		Audio.playAt("Sparkle",pos,{volume=.34,pitch=1.36})
		return
	end
	local pair = sounds[id]
	if not pair then return end
	if msg.Resisted then
		Juice.worldText(labelAt,Locale.t("st.resist"),rgb(255,213,110),39)
		Juice.burst(pos,white,7,"slash",.72)
		Fx.shockwave(base,white,r+2)
		Audio.playAt("DodgeLand",pos,{volume=.64,pitch=.74})
		return
	end
	local suffix = if msg.Damage then "  "..msg.Damage elseif msg.Stacks then "  ×"..msg.Stacks else ""
	Juice.worldText(labelAt+up*2.6,Locale.t("rx."..id)..suffix,tint:Lerp(white,.24),44,460)
	Audio.playAt(pair[1] :: string,pos,{pitch=pair[2] :: number,volume=.76})
	task.delay(if id=="Wildfire" then .18 else .075,function()
		Audio.playAt(pair[3] :: string,pos,{pitch=pair[4] :: number,volume=.49})
	end)
	if mine then
		Juice.shake(.21)
		Juice.flash(tint,.12)
	end
	Juice.burst(pos,tint,1,"flash",1.36)
	Fx.shockwave(base,tint,r+5)
	if id=="Electrocute" then
		Rx.arc(pos+up*17,pos,.48,violet)
		Juice.burst(pos,ice,11,"lightning",1.2)
		for i=1,5 do
			task.delay(i*.048,function()
				local nextPos = pos+radial(i*2.4)*(r+1.7)+up*math.sin(i)*r
				Rx.arc(pos,nextPos,.23,if i%2==0 then ice else violet)
				Rx.arc(nextPos,pos+radial((i+1)*2.4)*(r+1.7)+up*math.sin(i+1)*r,.12,white)
			end)
		end
	elseif id=="Wildfire" or id=="Wither" then
		Rx.vines(base,size.Y,r,6,id)
		task.delay(.18,function()
			if id=="Wildfire" then
				Juice.burst(pos,fire,29,"comet",1.3)
				Juice.burst(pos,rgb(255,205,55),24,"spark",1.2)
			else
				Juice.burst(base+up*.6,rgb(61,21,80),16,"smoke",1.1)
				Juice.burst(pos,green,9,"specs",.75)
			end
		end)
	elseif id=="Steam" then
		Juice.burst(pos,white,21,"smoke",1.42)
		Juice.burst(pos,ice,8,"wind",1.2)
	elseif id=="Freeze" then
		Juice.burst(pos,ice,18,"star",.86)
		Juice.burst(base+up*.5,white,9,"smoke",.8)
	elseif id=="Shatter" then
		shatter(pos,r)
		Juice.burst(pos,ice,22,"shards",1.2)
	elseif id=="Toxic" then
		Juice.burst(pos,green,25,"comet",1.52)
		Juice.burst(pos,fire,12,"spark",1.3)
		Juice.burst(pos,rgb(68,174,21),12,"smoke",.91)
	end
end
return Rx
