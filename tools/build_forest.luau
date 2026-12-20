-- Executar em Edit com o Rojo conectado. Reconstrução determinística da Floresta.
local w=workspace.World
local f=w.Biomes.Forest
local terrain=workspace.Terrain
local storage=game.ServerStorage
local art=storage.ArtLibrary
local History=game:GetService("ChangeHistoryService")
local V,CF,A=Vector3.new,CFrame.new,CFrame.Angles
local rgb=Color3.fromRGB
local pi=math.pi
local M=Enum.Material
local rng=Random.new(191226)
local function rand(lo,hi) return rng:NextNumber(lo,hi) end
local function folder(parent,name)
	local v=Instance.new("Folder")
	v.Name=name v.Parent=parent
	return v
end
local corner=Vector3int16.new(-72,-3,-32)
local cells=Region3int16.new(corner,Vector3int16.new(71,4,103))
local region=Region3.new(V(-288,-12,-128),V(288,20,416))
local history=History:TryBeginRecording("ForestHabitats")
assert(not game:GetService("RunService"):IsRunning(),"Feche o Play antes de construir")
local backup=storage.Archive:FindFirstChild("ForestBeforeHabitats")
local oldNames={"Landscape","Trees","SpawnPoints","Decor"}
local previous
local function save()
	if not backup then
		backup=folder(storage.Archive,"ForestBeforeHabitats")
		local snapshot=terrain:CopyRegion(cells)
		snapshot.Name="Terrain" snapshot.Parent=backup
		for _,name in oldNames do
			local o=f:FindFirstChild(name)
			if o then o.Parent=backup end
		end
		w.Meadow.Parent=backup
		w.Camp.Decor.Name="CampDecor"
		w.Camp.CampDecor.Parent=backup
	else
		assert(backup:FindFirstChild("Terrain"))
		previous=Instance.new("Folder")
		local snapshot=terrain:CopyRegion(cells)
		snapshot.Name="Terrain" snapshot.Parent=previous
		for _,name in oldNames do
			local o=f:FindFirstChild(name)
			if o then assert(o:GetAttribute("ForestBuild")) o.Parent=previous end
		end
		if w:FindFirstChild("Meadow") then assert(w.Meadow:GetAttribute("ForestBuild")) w.Meadow.Parent=previous end
		if not w:FindFirstChild("Wildlands") then terrain:PasteRegion(backup.Terrain,corner,true) end
	end
end
local function recover()
	if previous then backup=previous end
	if not backup then return end
	for _,name in oldNames do
		local o=f:FindFirstChild(name)
		if o and o:GetAttribute("ForestBuild") then o:Destroy() end
		local original=backup:FindFirstChild(name)
		if original then original.Parent=f end
	end
	if w:FindFirstChild("Meadow") and w.Meadow:GetAttribute("ForestBuild") then w.Meadow:Destroy() end
	if backup:FindFirstChild("Meadow") then backup.Meadow.Parent=w end
	local camp=backup:FindFirstChild("CampDecor")
	if camp then camp.Parent=w.Camp camp.Name="Decor" end
	if backup:FindFirstChild("Terrain") then terrain:PasteRegion(backup.Terrain,corner,true) end
	if previous then return end
	f:SetAttribute("AuthoredHabitats",nil)
	backup.Name="ForestRecovery_"..os.time()
end
local function build()
save()
local land=folder(f,"Landscape")
local decor=folder(f,"Decor")
local points=folder(f,"SpawnPoints")
local meadow=folder(w,"Meadow")
for _,o in {land,decor,points,meadow} do o:SetAttribute("ForestBuild",true) end
local arena=folder(decor,"Crown")
local crossing=folder(decor,"Brook")
local trails=folder(decor,"Trails")
local gardens=folder(decor,"Understory")
local Zones=require(game.ReplicatedStorage.Shared.Config.ForestZones:Clone())
assert(w:FindFirstChild("Wildlands") and w.Wildlands:FindFirstChild("Roots"),"Execute build_wildlands antes de build_forest")
local params=RaycastParams.new()
params.FilterType=Enum.RaycastFilterType.Include
params.FilterDescendantsInstances={terrain}
local function ground(x,z)
	local h=workspace:Raycast(V(x,170,z),V(0,-320,0),params)
	if not h or h.Material==M.Water then return nil end
	return h.Position.Y,h.Normal.Y
end
local function distance(x,z,u,v) return math.sqrt((x-u)^2+(z-v)^2) end
local function crossingX(z)
	return 12*math.sin(math.clamp((z-116)/108,0,1)*pi*1.6)
end
local function brook(x,z)
	local channel=math.max(math.abs(z-52-math.sin(x/27)*6)-8,math.abs(x)-73)
	local pond=distance(x*.8,z*1.14,-68*.8,50*1.14)-23
	local pool=distance(x*.9,z*1.2,65*.9,61*1.2)-17
	local creek=math.max(math.abs(x+59+10*math.sin((z-48)/21))-6,math.abs(z-109)-63)
	local lagoon=distance((x+10)*.78,z,0,169)-41+math.noise(x/32,z/32)*6
	local inlet=distance((x-31)*.87,z,0,157)-26
	return math.min(channel,pond,pool,creek,lagoon,inlet)
end
local function route(x,z)
	local d=math.huge
	if z>=-15 and z<106 then d=math.abs(x)-8 end
	if z>=90 and z<270 then
		local t=math.clamp((z-92)/173,0,1)
		local lobe=math.sin(pi*t)
		local west=-119*lobe-9*math.sin(4*pi*t)
		local east=92*lobe+24*math.sin(2*pi*t)+12*math.sin(5*pi*t)
		d=math.min(d,math.abs(x-west)*.66-6,math.abs(x-east)*.7-7)
	end
	if z>78 and z<129 then d=math.min(d,math.abs(x)-8) end
	if z>118 and z<223 then d=math.min(d,math.abs(x-crossingX(z))-9) end
	if z>=219 and z<365 then d=math.min(d,math.abs(x+12*math.clamp((265-z)/41,0,1))-8) end
	local r=distance(x,z,0,144)
	if r>98 and (z>70 or r>144) and (z<144 or math.abs(x)>r*.36) then
		local a=math.atan2(z-144,x)+.077*math.sin((r-200)/76)
		d=math.min(d,math.abs(math.sin(a*4))*r/4-7)
	end
	return math.min(d,distance(x,z,0,96)-16)
end
-- O centro encontra as trilhas da expansão na cota zero.
local materials,occ=terrain:ReadVoxels(region,4)
for i,col in ipairs(materials) do
	for k=1,#col[1] do
		local x,z=-290+i*4,-130+k*4
		local r=distance(x,z,0,144)
		if r>211 then continue end
		local water=brook(x,z)
		local path=route(x,z)
		local n=math.noise(x/34,z/34,.4)
		local mat=if n>.06 then M.LeafyGrass else M.Grass
		if z>119+n*16 and n>.14 then mat=if x<0 then M.Slate else M.Ground end
		if path<n*3 then mat=if z<110 then M.Ground elseif x<0 then M.Cobblestone else M.Sandstone end
		if distance(x,z,0,0)<24 then mat=M.Ground end
		local shoulder=math.clamp(path/26,0,1)*math.clamp((209-r)/30,0,1)
		local y=shoulder*math.clamp((z-79)/45,0,1)*math.clamp((water-6)/23,0,1)*(6+7*n)
		if water<6 then
			mat=if x<0 and z>110 then M.Rock else M.Sand
			y=if water<0 then -5 else -math.clamp((6-water)*.39,0,2)
		end
		for j=1,8 do
			local level=-12+(j-1)*4
			local amount=math.clamp((y-level)/4-.5,0,1)
			if amount>0 then
				col[j][k]=mat occ[i][j][k]=amount
			elseif level<0 and water<0 then
				col[j][k]=M.Water occ[i][j][k]=.68
			else
				col[j][k]=M.Air occ[i][j][k]=0
			end
		end
	end
end
-- Água não substitui voxels sólidos preexistentes. Limpa apenas o leito antes de escrever.
local basin=Region3.new(V(-104,-12,20),V(100,16,220))
terrain:FillBlock(basin.CFrame,basin.Size,M.Air)
terrain:WriteVoxels(region,4,materials,occ)
-- Aguarda a atualização da geometria antes dos raycasts nas margens.
task.wait(1)
local occupied={}
local function reserve(x,z,r) table.insert(occupied,{x,z,r}) end
local function open(x,z,r)
	for _,p in occupied do if (x-p[1])^2+(z-p[2])^2<(r+p[3])^2 then return false end end
	return true
end
local function part(parent,name,size,cf,mat,color,solid)
	local p=Instance.new("Part")
	p.Name=name p.Anchored=true p.Size=size p.CFrame=cf p.Color=color p.Material=mat
	p.CanCollide=solid p.CanQuery=solid p.CanTouch=false
	p.CastShadow=mat~=M.Neon
	p.Parent=parent
	return p
end
local function disk(parent,name,x,y,z,r,h,mat,color,solid)
	local p=part(parent,name,V(h,2*r,2*r),CF(x,y-h/2,z)*A(0,0,pi/2),mat,color,solid)
	p.Shape=Enum.PartType.Cylinder
	return p
end
local function collider(parent,cf,size,clear)
	local p=part(parent,"Collision",size,cf,M.SmoothPlastic,rgb(70,70,70),true)
	p.CastShadow=false p.Transparency=1
	p:SetAttribute("AvoidRadius",clear)
	return p
end
local function model(parent,name,x,z,h,yaw,sink)
	local proto=assert(art:FindFirstChild(name,true),name)
	local m=proto:Clone()
	local y=assert(ground(x,z),name.." sem chão "..x.." "..z)
	local pivot=m:GetPivot()
	m:PivotTo(CF(x,0,z)*A(0,yaw or rand(0,pi*2),0)*pivot.Rotation)
	m:ScaleTo(m:GetScale()*h/m:GetExtentsSize().Y)
	local box,size=m:GetBoundingBox()
	local dy=math.abs(box.RightVector.Y)*size.X+math.abs(box.UpVector.Y)*size.Y+math.abs(box.LookVector.Y)*size.Z
	m:PivotTo(m:GetPivot()+V(x-box.X,y-box.Y+dy/2-(sink or .09),z-box.Z))
	for _,p in m:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored=true p.CanQuery=false p.CanTouch=false p.CanCollide=false
		end
	end
	m:SetAttribute("SeatY",y)
	m:SetAttribute("Sink",sink or .09)
	m.Parent=parent
	return m,y
end
local gold=rgb(255,181,70)
local mint=rgb(90,251,196)
local lilac=rgb(175,109,255)
local stone=rgb(59,57,82)
local dark=rgb(34,30,52)
local wood=rgb(106,63,40)
local function light(p,c,d)
	local l=Instance.new("PointLight") l.Brightness=.85 l.Range=d l.Color=c l.Parent=p
end
local function motes(parent,pos,c,r)
	local a=part(parent,"Pollen",V(r,3,r),CF(pos),M.SmoothPlastic,c,false)
	a.Transparency=1 a.CastShadow=false
	local e=Instance.new("ParticleEmitter")
	e.Texture="rbxassetid://17087151546"
	e.Rate=3 e.Lifetime=NumberRange.new(2,4) e.Speed=NumberRange.new(.5,1.6)
	e.SpreadAngle=Vector2.new(38,38) e.LightEmission=.92 e.LightInfluence=0
	e.Color=ColorSequence.new(c) e.RotSpeed=NumberRange.new(-50,50)
	e.Size=NumberSequence.new({NumberSequenceKeypoint.new(0,0),NumberSequenceKeypoint.new(.45,.38,.16),NumberSequenceKeypoint.new(1,0)})
	e.Parent=a
end
local function tree(x,z,h,kind)
	local custom=kind=="Amber" or kind=="Moon" or kind=="Crown"
	local name=if kind=="Amber" then "RF_Tree_Birch_01" elseif kind=="Crown" or kind=="Moon" then "RF_Tree_Broadleaf_01" else kind
	local m,y=model(land,name,x,z,h,nil,.18)
	local r=h*.077
	local cx,cz=x,z
	if custom then
		m.Name="Tree"..kind
		local trunk=m:FindFirstChild("Trunk",true)
		cx,cz=trunk.Position.X,trunk.Position.Z
		r=h*.046
		for _,p in m:GetDescendants() do
			if not p:IsA("MeshPart") then continue end
			if p.Name:find("Foliage") then
				p.TextureID=""
				local palette=if kind=="Amber" then {rgb(255,170,49),rgb(237,99,38),rgb(255,210,70)}
					elseif kind=="Moon" then {rgb(68,63,157),rgb(109,71,184),rgb(46,126,157)}
					else {rgb(54,131,63),rgb(148,197,43),rgb(86,153,48)}
				p.Color=palette[if p.Name=="Foliage" then 1 elseif p.Name=="Foliage_2" then 2 else 3]:Lerp(dark,rand(0,.14))
				p.Material=M.SmoothPlastic
			end
		end
	end
	local hit=collider(m,CF(cx,y+h*.25,cz),V(r*2,h*.52,r*2),r+4.8)
	hit.Name="TrunkHit"
	reserve(x,z,math.max(5,h*.21))
	return m
end
local function rock(x,z,h,kind)
	local name=kind or "RF_Rock_Boulder_03"
	local m,y=model(decor,name,x,z,h,nil,.2)
	for _,b in m:GetDescendants() do
		if b:IsA("BasePart") and b.Name~="Moss" then
			b.CanQuery=true b.CanCollide=true b:SetAttribute("AvoidRadius",h*.53+4)
		end
	end
	reserve(x,z,h*.52)
	return m
end
local function lamp(x,z,h)
	local m,y=model(trails,"Lamp",x,z,h,0)
	collider(m,CF(x,y+h*.44,z),V(1.12,h*.91,1.12),4)
	reserve(x,z,2)
end
local function gate(x,z,h,turn)
	local m,y=model(trails,"Arch",x,z,h,turn)
	local base=CF(x,y,z)*A(0,turn,0)
	for _,s in {-1,1} do
		collider(m,base*CF(s*h*.44,h*.36,0),V(h*.21,h*.74,h*.23),h*.15+4)
	end
	collider(m,base*CF(0,h*.88,0),V(h,.2*h,h*.22),.1)
	reserve(x,z,h*.56)
end
-- Chegada e travessia.
disk(trails,"PortalWalk",0,.05,1,16,1,M.Cobblestone,rgb(129,119,102),true)
disk(trails,"PortalWalk",0,.06,-14,15,1,M.Limestone,rgb(192,171,145),true)
reserve(0,0,24)
for _,s in {-1,1} do
	lamp(12*s,20,9)
	tree(25*s,19,31,"TreeOak")
	tree(35*s,-14,45,"TreePine")
	tree(20*s,-31,35,"TreeOak")
	lamp(s*10,32,8)
	lamp(s*10,72,8)
	for i=0,4 do
		local z=34+9*i
		part(crossing,"OakPost",V(1.05,10,1.05),CF(s*8,-1.45,z),M.Wood,wood,true)
		part(crossing,"Brass",V(1.19,.34,1.19),CF(s*8,3.18,z),M.Metal,gold,false)
		if i<4 then
			part(crossing,"Handrail",V(.64,.58,9),CF(s*8,2.9,z+4.5),M.WoodPlanks,rgb(141,82,40),true)
		end
	end
	for i=1,4 do
		local x,z=s*(20+i*11),if s==1 then 43 else 61
		if ground(x,z) then rock(x,z,rand(3,6)) end
	end
end
for i=0,17 do
	local z=35+2*i
	local y=.17+.86*math.sin(pi*(i+.5)/18)
	part(crossing,"Cedar",V(16,.81,1.98),CF(0,y-.405,z),M.WoodPlanks,if i%2==0 then rgb(163,100,55) else rgb(186,123,70),true)
end
reserve(0,52,19)
-- Passarela no lago e ponte no afluente da Mata Lunar.
local function boardwalk(steps,point,width)
	for i=0,steps-1 do
		local a,b=point(i/steps),point((i+1)/steps)
		local c=CFrame.lookAt((a+b)/2,b)
		part(crossing,"Plank",V(width,.64,(b-a).Magnitude+.23),c,M.WoodPlanks,
			if i%3==0 then rgb(158,95,55) else rgb(183,117,65),true)
		if i%4==0 then
			for _,side in {-1,1} do
				local pos=(c*CF(side*(width/2-.36),0,0)).Position
				local post=CF(pos.X,pos.Y,pos.Z)
				part(crossing,"Pier",V(.86,10,.86),post*CF(0,-3.45,0),M.Wood,wood,true)
				part(crossing,"Band",V(.98,.24,.98),post*CF(0,1.31,0),M.Metal,gold,false)
				if i%12==4 then
					local gem=part(crossing,"Lantern",V(.69,.93,.69),post*CF(0,2,0),M.Neon,if side<0 then lilac else gold,false)
					light(gem,gem.Color,10)
				end
			end
		end
		reserve(a.X,a.Z,width*.5+1)
	end
end
boardwalk(54,function(t)
	local z=116+t*108
	return V(crossingX(z),.08+1.14*math.sin(t*pi),z)
end,14)
boardwalk(17,function(t)
	return V(-40-32*t,.09+.68*math.sin(t*pi),116+11*t)
end,12)
for _,s in {-1,1} do
	tree(s*24,88,rand(32,41),"TreeOak")
	lamp(s*12,106,8)
end
for i=1,52 do
	local a=i*2.4
	local x,z=-8+66*math.cos(a),169+48*math.sin(a)
	if brook(x,z)>0 and brook(x,z)<11 and route(x,z)>3 and open(x,z,2) and ground(x,z) then
		model(gardens,if i%3==0 then "RF_Plant_Cattails_01" else "RF_Plant_BroadLeaf_01",x,z,rand(2.4,5))
	end
end
for _,x in {-32,34} do motes(crossing,V(x,1,166),if x<0 then lilac else gold,30) end
local function crystal(parent,x,z,h,color)
	local m,y=model(parent,"Crystal",x,z,h,nil,.24)
	local p=m.Mesh
	p.TextureID="" p.Color=color p.Material=M.Glass p.Transparency=.09
	p.CanQuery=true p.CanCollide=true p:SetAttribute("AvoidRadius",h*.3+4)
	local core=p:Clone()
	core.Name="Heart" core.Size*=.65 core.Material=M.Neon core.Transparency=.23 core.CanCollide=false core.CanQuery=false
	core:SetAttribute("AvoidRadius",nil)
	core.Parent=m
	if h>=9 then light(core,color,math.min(18,h*1.2)) end
	reserve(x,z,h*.31)
end
for _,c in {{-80,151},{-176,181},{-138,243},{-82,214},{-203,115},{-71,267}} do
	for i=1,3 do
		local x,z=c[1]+(i-2)*5,c[2]+rand(-3,3)
		local y=ground(x,z)
		if y and y<4 and route(x,z)>2 then crystal(decor,x,z,if i==2 then 15 else 7,if i==2 then lilac else mint) end
	end
	motes(decor,V(c[1],4,c[2]),lilac,17)
end
-- Faróis dourados e vegetação baixa na rota de âmbar.
for _,c in {{70,139},{160,174},{71,193},{126,250},{183,122},{88,255}} do
	local x,z=c[1],c[2]
	if ground(x,z) and route(x,z)>4 and brook(x,z)>6 then
		tree(x,z,rand(34,44),"Amber")
		local y=ground(x,z)
		motes(decor,V(x,y+4,z),gold,18)
		for i=1,3 do
			local dx,dz=x+rand(-7,7),z+rand(-7,7)
			if ground(dx,dz) then model(gardens,"BushFlower",dx,dz,rand(2.5,4)) end
		end
	end
end
-- Coração das Raízes. O leito central é plano, as raízes sólidas ficam nas bordas.
local cz=Zones.Arena.Z
local rune=rgb(192,255,100)
local copper=rgb(184,105,55)
local marker=part(arena,"MinibossSpawn",V(1,1,1),CF(0,1.02,cz),M.SmoothPlastic,stone,false)
marker.Transparency=1 marker.CastShadow=false marker:SetAttribute("ArenaRadius",38)
marker:SetAttribute("Subbiome","Crown")
arena:SetAttribute("ReservedForMiniboss",true)
do
local bark=rgb(95,48,30)
local umber=rgb(69,36,27)
local moss=rgb(76,136,47)
local fern=rgb(134,197,54)
local honey=rgb(255,200,57)
local heart=V(0,14,cz+42)
local function pod(name,cf,size,mat,col,solid)
	local p=part(arena,name,size,cf,mat,col,solid)
	if size.X==size.Y and size.X==size.Z then
		p.Shape=Enum.PartType.Ball
	else
		local mesh=Instance.new("SpecialMesh")
		mesh.MeshType=Enum.MeshType.Sphere
		mesh.Parent=p
	end
	return p
end
local function leaf(pos,angle,tilt,h,col)
	local cf=CF(pos)*A(0,angle,0)*A(tilt,0,0)*CF(0,0,-h*.42)
	pod("Leaf",cf,V(h*.41,h*.105,h),M.Grass,col,false)
end
-- Cada nó contém posição e diâmetro. Juntas arredondadas cobrem as curvas da casca.
local function root(nodes,color)
	for i,n in nodes do
		local p,w=n[1],n[2]
		pod("Knot",CF(p),V(w,w,w),M.Wood,color,true)
		local nextNode=nodes[i+1]
		if not nextNode then break end
		local q=nextNode[1]
		local d=math.min(w,nextNode[2])*.99
		local cf=CF((p+q)/2,q)*A(0,pi/2,0)
		local stem=part(arena,"Root",V((q-p).Magnitude+d*.14,d,d),cf,M.Wood,color,true)
		stem.Shape=Enum.PartType.Cylinder
		if d>3 and math.abs((q-p).Unit.Y)<.72 then
			pod("Moss",cf+V(0,d*.42,0),V(stem.Size.X*1.19,d*.24,d*.74),M.Grass,moss,false)
		end
	end
end
local function vine(p,h)
	local endPos=p-V(0,h,0)
	part(arena,"Tendril",V(.13,h,.13),CF((p+endPos)/2),M.Grass,moss,false)
	for i=1,3 do leaf(p:Lerp(endPos,i*.29),i*2.5,-.68,1.6,fern) end
	pod("Sap",CF(endPos),V(.53,1,.53),M.Neon,rune,false)
end
disk(arena,"MossBank",0,.28,cz,45,1.6,M.LeafyGrass,moss,true)
disk(arena,"Loam",0,.52,cz,39,1.1,M.Ground,rgb(142,100,61),true)
-- Nervuras ramificadas afloram na terra, sem ressaltos para as esquivas.
local function vein(a,b,w,c,glow)
	local p=part(arena,"Vein",V(w,.05,(a-b).Magnitude+w*.45),CF((a+b)/2,b),if glow then M.Neon else M.Wood,c,false)
	p.CastShadow=false
end
for i=1,9 do
	local cf=CF(0,.54,cz)*A(0,i*2*pi/9,0)
	local bend=if i%2==0 then 1 else -1
	local a,b,c,d=cf*V(0,0,39),cf*V(bend*3,0,30),cf*V(bend*-1,0,24),cf*V(bend,0,17+i%4)
	vein(a,b,1.9,bark) vein(b,c,1.1,bark) vein(c,d,.55,bark)
	vein(b,cf*V(8*bend,0,25),.58,umber)
	local lift=V(0,.032,0)
	vein(a+lift,b+lift,.26,rune,true) vein(b+lift,c+lift,.16,rune,true)
end
for i=1,6 do
	local cf=CF(0,.55,cz)*A(0,i*pi/3,0)
	for _,s in {-1,1} do
		local b=cf*V(s*2.1,0,6)
		vein(cf*V(0,0,1),b,.36,rune,true)
		vein(b,cf*V(0,0,12),.24,rune,true)
	end
end
disk(arena,"Bud",0,.59,cz,1.3,.08,M.Neon,honey,false)
-- O coração de seiva fica aninhado no tronco ancestral.
pod("Heartwood",CF(0,14,cz+48),V(25,39,16),M.Wood,umber,true)
pod("Seed",CF(heart),V(9,14,6),M.Neon,honey,true)
local seed=pod("Kernel",CF(heart-V(0,0,2.5)),V(5,10,2.3),M.Neon,rune,false)
light(seed,rune,24)
for _,s in {-1,1} do
	local function pt(x,y,z,w) return {V(s*x,y,z),w} end
	root({pt(3,35,cz+50,12),pt(3,26,cz+45,10),pt(9,18,cz+42,8),pt(9,10,cz+41,8),pt(4,4,cz+42,7),pt(-3,1,cz+42,5)},bark)
	root({pt(5,22,cz+48,11),pt(16,12,cz+45,9),pt(22,5,cz+41,8),pt(30,4,cz+34,7),pt(34,0,cz+28,4)},umber)
	root({pt(2,1,cz+42,5),pt(7,6,cz+41,4),pt(6,12,cz+39,2.5),pt(3,17,cz+38,1.2),pt(4,21,cz+40,.36)},rgb(143,78,36))
	root({pt(1,32,cz+50,12),pt(2,41,cz+51,9),pt(6,50,cz+52,5)},bark)
	root({pt(3,34,cz+51,9),pt(9,37,cz+51,7),pt(16,42,cz+52,4),pt(20,47,cz+52,2)},umber)
	for j=1,5 do
		leaf(V(0,22,cz+41),s*(.4+j*.45),.36+j*.18,8+j,if j%2==1 then fern else moss)
	end
	for j=1,3 do
		local function at(a,y,w,r)
			local angle=(a+(j-1)*.7+.31)*s
			return {V(math.sin(angle)*(r or 46),y,cz+math.cos(angle)*(r or 46)),w}
		end
		local h=({17,10,14})[j]+s*1.4
		local nodes={at(0,-1,8),at(.14,4,7),at(.25,h*.82,6),at(.39,h,5),at(.52,h*.89,4),at(.63,3,3),at(.74,-1,2)}
		root(nodes,if j==2 then umber else bark)
		root({at(.04,1,5,44),at(.23,3,4,43),at(.4,2,3,44),at(.54,-.5,1,42)},umber)
		for k=1,3 do
			local p=nodes[3][1]:Lerp(nodes[4][1],k*.3)
			vine(p,h*(.36+.11*k))
			leaf(p+V(0,2.4,0),k*2.2,.45,4,fern)
		end
		local base=at(.14,.3,0,41)[1]
		for k=1,6 do leaf(base,k*2.4,.25+k*.17,3+k*.4,if k%2==0 then fern else moss) end
		motes(arena,base+V(0,3,0),rune,12)
	end
	root({pt(31,-1,cz-35,7),pt(23,5,cz-41,6),pt(19,12,cz-46,5),pt(13,17,cz-49,4),pt(9,19,cz-50,2),pt(5,18,cz-50,.45)},bark)
	vine(V(s*13,17,cz-49),6)
end
motes(arena,heart-V(0,5,6),honey,16)
motes(arena,V(0,2,cz),rune,34)
end
gate(0,cz-50,28,0)
tree(0,cz+50,73,"Crown")
for _,s in {-1,1} do
	tree(s*25,cz+44,42,"Crown")
	tree(s*48,cz+27,48,"TreePine")
	-- Preserva a sequência aleatória das demais regiões depois da troca de cristais por raízes.
	for _=1,4 do rand(0,pi*2) end
	for j=1,5 do
		local x,z=s*(52+rand(0,5)),cz-45+j*12
		if ground(x,z) then rock(x,z,rand(11,18)*.7) end
	end
	for j=1,3 do
		local x,z=s*(14+j*4.6),cz-52-j*3
		rock(x,z,rand(7,12)*.7)
		rand(6,13) rand(0,pi*2)
	end
end
reserve(0,cz,59)
motes(arena,V(0,4,cz),gold,34)
-- Composição em grupos, preservando a pista e as áreas de combate.
for i=1,1250 do
	local x,z=rand(-265,247),rand(-95,340)
	if route(x,z)<10 or brook(x,z)<6 or not open(x,z,9) then continue end
	local y,n=ground(x,z)
	if not y or y>9 or n<.88 then continue end
	local h=rand(25,45)
	local kind=if z<119 then (if i%3==0 then "TreePine" else "TreeOak")
		elseif x>0 then (if i%4==0 then "TreePine" else "Amber")
		else (if i%4==0 then "TreeMagic" else "Moon")
	tree(x,z,h,kind)
	if #land:GetChildren()>=162 then break end
end
for i=1,175 do
	local x,z=rand(-249,225),rand(-44,316)
	if route(x,z)<6 or brook(x,z)<3 or not open(x,z,4) then continue end
	local y,n=ground(x,z)
	if y and n>.94 and y<4 then
		rock(x,z,rand(3,7))
	end
end
for i=1,490 do
	local x,z=rand(-235,218),rand(-45,316)
	if route(x,z)<2 or brook(x,z)<1 or not open(x,z,.8) then continue end
	local y,n=ground(x,z)
	if not y or y>3 or n<.92 then continue end
	if i%6==0 then
		model(gardens,"RF_Bush_Flowering_0"..(if i%12==0 then 1 else 2),x,z,rand(2,3.5))
	elseif i%4==0 then
		model(gardens,"RF_Plant_BroadLeaf_01",x,z,rand(1.7,2.9))
	else
		model(gardens,"RF_Grass_LargePatch_01",x,z,rand(.9,1.75))
	end
end
-- Pequenos conjuntos de cogumelos iluminados e folhas varridas pelo vento.
local function cap(x,z,h,col)
	local y,n=ground(x,z)
	if not y or n<.94 or y>1 or not open(x,z,h*.32) then return end
	local stem=disk(gardens,"Stipe",x,y+h*.76,z,h*.15,h*.86,M.SmoothPlastic,rgb(236,203,162),h>2.25)
	local function oval(w,k,dy,c,mat)
		local b=part(gardens,"Mushroom",V(w*h,k*h,w*h),CF(x,y+dy*h,z),mat,c,false)
		local mesh=Instance.new("SpecialMesh",b)
		mesh.MeshType=Enum.MeshType.Sphere
		return b
	end
	oval(1.12,.19,.73,rgb(144,219,222),M.Neon)
	oval(1.18,.59,.88,col,M.SmoothPlastic)
	if h>2.25 then
		stem:SetAttribute("AvoidRadius",4)
		collider(gardens,CF(x,y+h*.83,z),V(h*.8,h*.5,h*.8),4)
		light(stem,col,7)
		reserve(x,z,h*.46)
	end
end
local garnish=Random.new(2408)
for i=1,95 do
	local x,z=garnish:NextNumber(-206,-25),garnish:NextNumber(124,269)
	if route(x,z)>5 and open(x,z,4) then
		local c=if i%2==0 then rgb(107,77,219) else rgb(39,159,180)
		cap(x,z,3.6,c)
		cap(x+2.85,z+.4,1.91,c)
		cap(x+2.02,z-1.8,1.08,c)
	end
end
for i,m in land:GetChildren() do
	if m.Name=="TreeAmber" and i%2==0 then
		local o=m.TrunkHit
		local pos=o.Position+V(0,o.Size.Y*.41,0)
		local a=part(gardens,"Drift",V(14,.5,14),CF(pos),M.SmoothPlastic,gold,false)
		a.Transparency=1 a.CastShadow=false
		local e=Instance.new("ParticleEmitter")
		e.Texture="rbxassetid://91438805053805"
		e.Color=ColorSequence.new(gold,rgb(224,91,22))
		e.LightEmission=.21 e.Rate=.9 e.RotSpeed=NumberRange.new(-150,150)
		e.Size=NumberSequence.new(.56,.26)
		e.Speed=NumberRange.new(1.5,2.5) e.EmissionDirection=Enum.NormalId.Bottom
		e.Lifetime=NumberRange.new(2.4,3.9) e.Acceleration=V(.74,-.92,.23)
		e.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,.05),NumberSequenceKeypoint.new(.75,.1),NumberSequenceKeypoint.new(1,1)})
		e.Parent=a
	end
end
for _,s in {-1,1} do
	for i=1,20 do
		local x=(10+i*3)*s
		local z=52+math.sin(x/27)*6+(if i%2==0 then 1 else -1)*10.9
		local y=ground(x,z)
		if y and open(x,z,.55) and brook(x,z)>.1 then
			model(gardens,"RF_Plant_Cattails_01",x,z,2.6,0,.17)
		end
	end
end
-- Pontos espaçados e com folga em torno de cada obstáculo.
local counts={Dew=0,Amber=0,Moon=0}
for i=1,6400 do
	local x,z=rand(-234,216),rand(-54,297)
	local p=V(x,0,z)
	local zone=Zones.habitat(p)
	if not zone or counts[zone]>=24 or brook(x,z)<8 or not open(x,z,6) or route(x,z)<-5 then continue end
	if zone~="Dew" and (z<130 or math.abs(x)<15) then continue end
	if zone=="Dew" and z>109 then continue end
	local y,n=ground(x,z)
	if not y or n<.955 or math.abs(y)>7 then continue end
	local o=part(points,"Habitat_"..zone,V(3,1,3),CF(x,y+.5,z),M.SmoothPlastic,stone,false)
	o.CastShadow=false o.Transparency=1
	o:SetAttribute("BiomeId","Forest") o:SetAttribute("Subbiome",zone)
	o:AddTag("CreatureSpawnPoint")
	counts[zone]+=1
	reserve(x,z,15)
end
for k,n in counts do assert(n>=10,k.." com poucos pontos: "..n) end
f:SetAttribute("AuthoredHabitats",true)
return {spawns=counts,trees=#land:GetChildren(),parts=#f:GetDescendants(),arena=tostring(marker.Position)}
end
local ok,result=xpcall(build,debug.traceback)
if not ok then recover() elseif previous then previous:Destroy() end
if history then History:FinishRecording(history,Enum.FinishRecordingOperation.Commit) end
if not ok then error(result) end
return result
