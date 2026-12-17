-- Rodar no Studio em Edit após reshape_ground. Mantém os modelos interativos existentes.
local w=workspace.World
assert(w:GetAttribute("GroundV2") and not w:GetAttribute("LandscapeV2"))
local hub,camp,forest=w.Hub,w.Camp,w.Biomes.Forest
local art=game.ServerStorage.ArtLibrary
local history=game:GetService("ChangeHistoryService")
local token=history:TryBeginRecording("SparkLandscape")
local rng=Random.new(74193)
local function rand(a,b) return rng:NextNumber(a,b) end
local function folder(parent)
	local f=Instance.new("Folder")
	f.Name="Landscape"
	f.Parent=parent
	return f
end
local village,woods=folder(hub),folder(forest)
local params=RaycastParams.new()
params.FilterType=Enum.RaycastFilterType.Include
params.FilterDescendantsInstances={workspace.Terrain}
local function ground(x,z)
	local r=workspace:Raycast(Vector3.new(x,160,z),Vector3.new(0,-320,0),params)
	if r and r.Material~=Enum.Material.Water then return r.Position.Y,r.Normal.Y,r.Material end
end
local function bottom(m)
	local y=math.huge
	for _,b in m:GetDescendants() do
		if b:IsA("BasePart") and b.Transparency<1 then
			local f,s=b.CFrame,b.Size
			y=math.min(y,b.Position.Y-.5*(math.abs(f.RightVector.Y)*s.X+math.abs(f.UpVector.Y)*s.Y+math.abs(f.LookVector.Y)*s.Z))
		end
	end
	return y
end
local function seat(m,x,z,height,sink)
	if height then m:ScaleTo(m:GetScale()*height/m:GetExtentsSize().Y) end
	local y=ground(x,z)
	assert(y,m.Name)
	local cf=m:GetPivot()
	m:PivotTo(cf+Vector3.new(x-cf.X,y-bottom(m)-(sink or 0),z-cf.Z))
end
local function place(name,parent,x,z,h,angle,sink)
	local m=art:FindFirstChild(name,true):Clone()
	m:PivotTo(CFrame.new(x,0,z)*CFrame.Angles(0,angle or rand(0,6.28),0)*m:GetPivot().Rotation)
	seat(m,x,z,h,sink)
	for _,b in m:GetDescendants() do
		if b:IsA("BasePart") then
			b.Anchored=true
			b.CanCollide=false
			b.CanTouch=false
			b.CanQuery=false
		end
	end
	m.Parent=parent
	return m
end
local function disk(parent,x,z,r,top,mat,col)
	local p=Instance.new("Part")
	p.Name="Foundation"
	p.Shape=Enum.PartType.Cylinder
	p.Anchored=true
	p.Material=mat
	p.Color=col
	p.Size=Vector3.new(5,2*r,2*r)
	p.CFrame=CFrame.new(x,top-2.5,z)*CFrame.Angles(0,0,math.pi/2)
	p.Parent=parent
end
local stone=Color3.fromRGB(137,131,120)
disk(woods,0,-14,15,-.05,Enum.Material.Cobblestone,stone)
disk(woods,0,1,16,.06,Enum.Material.Cobblestone,stone)
disk(woods,0,-14,14,.11,Enum.Material.Limestone,Color3.fromRGB(180,166,143))
disk(village,0,-2924,14,.12,Enum.Material.Cobblestone,stone)
disk(village,-62,-3000,10,.17,Enum.Material.Cobblestone,stone)
disk(village,-61,-3027,11,.12,Enum.Material.Cobblestone,stone)
disk(village,65,-2999,11,.14,Enum.Material.Cobblestone,stone)
for _,portal in hub.Portals:GetChildren() do
	local p=portal:GetPivot().Position
	disk(village,p.X,p.Z,14,.12,Enum.Material.Cobblestone,stone)
end
local link=hub.Plaza.Path:Clone()
link.Name="StableWalk"
link.Size=Vector3.new(8,4,27)
link.CFrame=CFrame.new(-61,-1.84,-3014)
link.Parent=village
local treeList={}
local props={}
for _,group in {hub.Decor,camp.Decor,forest.Decor,forest.Trees,w.Meadow} do
	for _,m in group:GetChildren() do
		local p=m:GetPivot().Position
		if string.sub(m.Name,1,4)=="Tree" then
			table.insert(treeList,m)
		elseif m.Name=="Lamp" then
			seat(m,p.X,p.Z,if group==hub.Decor then 10 else 9,.06)
		elseif m.Name=="Stable" then
			seat(m,-81,-3036,22,.12)
		elseif m.Name=="Market" then
			seat(m,87,-3000,23,.15)
		elseif m.Name=="Signboard" then
			seat(m,70,-3012,6,.04)
		elseif m.Name=="Fountain" then
			seat(m,0,-2924,14,-.12)
		elseif m.Name=="Arch" then
			seat(m,0,68,22,.25)
		else
			table.insert(props,m)
		end
	end
end
for _,m in hub.NPCs:GetChildren() do
	local p=m:GetPivot().Position
	seat(m,p.X,p.Z,nil,if m.Name=="Tratador" then -.12 else -.14)
end
local occupied={}
local function free(x,z,d)
	for _,p in occupied do
		if (p.X-x)^2+(p.Z-z)^2<(p.Y+d)^2 then return false end
	end
	return true
end
local function reserve(x,z,d) table.insert(occupied,Vector3.new(x,d,z)) end
for _,p in forest.SpawnPoints:GetChildren() do reserve(p.Position.X,p.Position.Z,5) end
local function valid(x,z,d)
	local y,n,mat=ground(x,z)
	if not y or n<.91 or mat==Enum.Material.Ground or not free(x,z,d) then return false end
	if z< -1000 then
		local r=math.sqrt(x*x+(z+3000)^2)
		if r<87 or (math.abs(x)<108 and math.abs(z+3000)<56) or (math.abs(x)<27 and z< -3070) then return false end
	else
		if x*x+z*z<42^2 or (math.abs(x)<22 and z>0 and z<96) then return false end
	end
	return true
end
local function grow(m,x,z,h)
	local y,n=ground(x,z)
	seat(m,x,z,h,.24+(1-n)*11)
	for _,b in m:GetDescendants() do
		if b:IsA("BasePart") then b.CanCollide=false b.CanQuery=false b.CanTouch=false end
	end
	-- Apenas o tronco é sólido. A copa não recebe jogadores, pets ou golpes.
	local trunk=Instance.new("Part")
	trunk.Name="Trunk"
	trunk.Anchored=true
	trunk.Transparency=1
	trunk.CanTouch=false
	trunk.Size=Vector3.new(h*.115,h*.42,h*.115)
	trunk.Position=Vector3.new(x,y+h*.2,z)
	trunk:SetAttribute("AvoidRadius",h*.115+5)
	trunk.Parent=m
	reserve(x,z,h*.24)
end
local function sample(v)
	local a=rand(0,math.pi*2)
	local r=if v then rand(100,202) else rand(63,321)
	return r*math.cos(a),(if v then -3000 else 153)+r*math.sin(a)
end
for _,m in treeList do
	local v=m.Parent==hub.Decor
	local x,z
	for j=1,150 do
		x,z=sample(v)
		if valid(x,z,7) then break end
	end
	grow(m,x,z,if v then rand(24,39) else rand(29,49))
end
-- Bosques com clareiras para os combates.
for i=1,62 do
	local x,z=sample(false)
	if not valid(x,z,12) then continue end
	for j=1,4 do
		local xx,zz=x+rand(-21,21),z+rand(-21,21)
		if valid(xx,zz,7) then
			local name=if i%3==0 then "TreeMagic" elseif i%3==1 then "TreePine" else "TreeOak"
			local h=rand(26,47)
			grow(place(name,woods,xx,zz,h),xx,zz,h)
		end
	end
end
for _,m in props do
	local v=m.Parent==hub.Decor
	local x,z
	for i=1,180 do
		if v then
			local a=rand(0,math.pi*2)
			local r=rand(55,143)
			x,z=r*math.cos(a),-3000+r*math.sin(a)
			if math.abs(x)<103 and math.abs(z+3000)<44 then continue end
			if math.abs(x)<65 and z< -3020 then continue end
			if math.abs(x)<18 and z> -3010 then continue end
		else
			x,z=rand(-182,182),rand(28,286)
			if math.abs(x)<22 and z<92 then continue end
		end
		local y,n,mat=ground(x,z)
		if y and n>.97 and mat~=Enum.Material.Ground and free(x,z,3) then break end
	end
	reserve(x,z,3)
	local h=if m.Name=="BushFlower" then rand(2,3.1) elseif m.Name=="Rocks" then rand(2.2,3.4) else nil
	seat(m,x,z,h,.09)
	for _,p in m:GetDescendants() do if p:IsA("BasePart") then p.CanCollide=false p.CanQuery=false end end
end
w:SetAttribute("LandscapeV2",true)
if token then history:FinishRecording(token,Enum.FinishRecordingOperation.Commit) end
return {#treeList,#props,#occupied}