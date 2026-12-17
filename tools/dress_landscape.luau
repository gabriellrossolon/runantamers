-- Rodar no Studio em Edit após reshape_ground. Mantém os modelos interativos existentes.
local w=workspace.World
assert(w:GetAttribute("GroundV2") and w:GetAttribute("LandscapeV2") and not w:GetAttribute("GardensV2"))
local hub,camp,forest=w.Hub,w.Camp,w.Biomes.Forest
local art=game.ServerStorage.ArtLibrary
local history=game:GetService("ChangeHistoryService")
local token=history:TryBeginRecording("SparkGardens")
local rng=Random.new(74193)
local function rand(a,b) return rng:NextNumber(a,b) end
local function folder(parent)
	local f=Instance.new("Folder")
	f.Name="Gardens"
	f.Parent=parent
	return f
end
local village,woods=folder(hub),folder(w.Meadow)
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

local function garden(parent,x,z,r)
	local y,n=ground(x,z)
	if not y or n<.98 then return end
	for j=1,4 do
		local a=j*math.pi/2+rand(-.4,.4)
		local xx,zz=x+math.cos(a)*r,z+math.sin(a)*r
		local level,slope=ground(xx,zz)
		if level and slope>.97 then
			local name=if j==1 then "RF_Bush_Flowering_02" elseif j==3 then "RF_Bush_Flowering_01" else "RF_Plant_BroadLeaf_01"
			place(name,parent,xx,zz,if j%2==1 then rand(2.3,3.7) else rand(1.1,1.8),nil,.12)
		end
	end
end
for _,sign in {-1,1} do
	for _,pos in {{49,13},{48,-15},{19,-52},{59,-48},{23,49},{18,72},{46,40},{72,21}} do
		garden(village,pos[1]*sign,-3000+pos[2],2.2)
	end
	for j=0,4 do
		local x,z=sign*(21+j*5.15),-2943+j*1.85
		place("Fence",village,x,z,4,-sign*.34,.13)
	end
	-- Laterais do arco. As luzes marcam a saída ao anoitecer.
	for _,z in {32,58,79} do
		place("Lamp",woods,sign*10,z,8.4,sign*math.pi/2,.08)
		garden(woods,sign*14,z,2)
	end
	for j=0,3 do
		place("Fence",woods,sign*(17+j*5.05),66-j*1.4,4,sign*.27,.12)
	end
	for j=1,4 do
		local x,z=sign*(25+j*2),75+j*2
		place("RF_Rock_Boulder_03",woods,x,z,rand(4,9),nil,.5)
	end
end
-- Canteiros alternados ao longo da praça circular, mantendo os seis acessos livres.
for _,deg in {26,58,118,151,199,248,292,341} do
	local a=math.rad(deg)
	for _,delta in {-.075,.075} do
		local x,z=math.cos(a+delta)*40,-3000+math.sin(a+delta)*40
		place("GardenBed",village,x,z,2.25,-a+math.pi/2,-.36)
	end
end
-- Casas em torno da fonte e do caminho oeste.
for _,v in {{-72,-2974,-1.95,21},{-46,-2930,-2.45,19},{51,-2933,2.3,21}} do
	local x,z,yaw,h=table.unpack(v)
	local house=place("Cottage",village,x,z,h,yaw,.18)
	house.Mesh.CanCollide=true
	house.Mesh.CanQuery=true
	for _,side in {-1,1} do
		local point=house:GetPivot()*Vector3.new(side*10,0,-10)
		garden(village,point.X,point.Z,2.1)
	end
end
-- Cristais de orientação e pedras musgosas em grupos ao redor das clareiras.
for _,p in {{-47,87},{64,156},{-132,167},{39,273},{-75,306},{153,220},{-154,60},{145,65}} do
	local x,z=p[1],p[2]
	local y,n,mat=ground(x,z)
	if not y or n<.98 or mat==Enum.Material.Ground then continue end
	for j=1,3 do
		local angle=j*2.095
		local xx,zz=x+math.cos(angle)*4,z+math.sin(angle)*4
		local m=place("RF_Rock_Boulder_03",woods,xx,zz,rand(4,8),nil,.6)
		local b=m:FindFirstChildWhichIsA("BasePart",true)
		if b then b:SetAttribute("AvoidRadius",9) end
	end
	local crystal=place("Crystal",woods,x,z,rand(10,15),nil,.55)
	local light=Instance.new("PointLight")
	light.Color=Color3.fromRGB(98,231,255)
	light.Range=19
	light.Brightness=1.45
	light.Parent=crystal.Mesh
	garden(woods,x+5,z+6,2.3)
end
-- Vegetação baixa fora do percurso, longe dos pontos de coleta.
for _,trunk in w:GetDescendants() do
	if trunk.Name~="Trunk" or not trunk:IsA("BasePart") or rng:NextNumber()>.61 then continue end
	local center=trunk.Position
	for j=1,3 do
		local a=rand(0,6.28)
		local x,z=center.X+math.cos(a)*6,center.Z+math.sin(a)*6
		local y,n,mat=ground(x,z)
		if y and n>.98 and mat~=Enum.Material.Ground then
			local parent=if z< -1000 then village else woods
			local name=if j==1 then "RF_Plant_BroadLeaf_01" else "RF_Grass_LargePatch_01"
			place(name,parent,x,z,rand(1.2,2.4),nil,.13)
		end
	end
end
w:SetAttribute("GardensV2",true)
if token then history:FinishRecording(token,Enum.FinishRecordingOperation.Commit) end
return {#village:GetChildren(),#woods:GetChildren()}