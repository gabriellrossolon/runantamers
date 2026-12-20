--!nocheck
-- Executar uma vez na barra de comando em Edit. Reexecutar refaz só o cenário gerado.
local h = workspace.World.Hub
local lib = game.ServerStorage.ArtLibrary
local old = h:FindFirstChild("Village")
local root = Instance.new("Folder")
root.Name = "Village"
local V, CF, rgb = Vector3.new, CFrame.new, Color3.fromRGB
local M = Enum.Material
local gold, ink, cream = rgb(235,175,76),rgb(51,67,98),rgb(247,223,174)
local mint, lilac, red = rgb(65,196,179),rgb(179,122,235),rgb(214,72,59)
local wood, stone = rgb(111,66,50),rgb(184,165,141)
local function yaw(d) return CFrame.Angles(0,math.rad(d),0) end
local function at(x,y,z) return CF(x,y,z-3000) end
local function district(name)
	local f = Instance.new("Folder")
	f.Name, f.Parent = name,root
	return f
end
local function part(f,name,c,size,color,mat,solid,shape)
	local p = Instance.new("Part")
	p.Name,p.Anchored = name,true
	p.Shape,p.Size,p.CFrame = shape or Enum.PartType.Block,size,c
	p.Color,p.Material = color,mat or M.SmoothPlastic
	p.CanCollide,p.CanQuery,p.CanTouch = solid == true,solid == true,false
	p.CastShadow = size.Y > 0.25
	p.Parent = f
	return p
end
local function disk(f,x,z,diam,top,color,mat,solid)
	local depth = solid and 2 or 0.1
	local p = part(f,"Inlay",at(x,top-depth/2,z)*CFrame.Angles(0,0,math.pi/2),V(depth,diam,diam),color,mat,solid,Enum.PartType.Cylinder)
	p.CastShadow = false
	return p
end
local function prop(f,src,c,scale)
	local m = (if type(src)=="string" then lib[src] else src):Clone()
	if scale then m:ScaleTo(scale) end
	for _,p in m:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored,p.CanCollide,p.CanTouch,p.CanQuery = true,false,false,false
		end
	end
	m:PivotTo(c)
	local box,size = m:GetBoundingBox()
	m:PivotTo(c+V(0,c.Y-box.Y+size.Y/2,0))
	m.Parent = f
	return m
end
local function lane(f,x,z,u,w,width,top,color)
	local a,b = at(x,top-1,z).Position,at(u,top-1,w).Position
	local c = CFrame.lookAt((a+b)/2,b)
	local len = (a-b).Magnitude
	part(f,"Curb",c-Vector3.yAxis*0.05,V(width+1.3,2,len),ink,M.Slate,true)
	part(f,"Walk",c,V(width,2,len),stone,M.Cobblestone,true)
	for _,side in {-1,1} do
		part(f,"Trim",c*CF(side*(width/2-0.34),0.98,0),V(0.27,0.08,len),color)
	end
end
local function standard(f,c,color)
	part(f,"Post",c*CF(0,6,0),V(.38,12,.38),wood,M.Wood)
	part(f,"Finial",c*CF(0,12,0)*yaw(45),V(.8,.8,.8),gold,M.Metal)
	part(f,"Rail",c*CF(1.6,11,0),V(4.2,.24,.24),gold)
	part(f,"Banner",c*CF(1.8,8.3,0),V(2.7,5.3,.13),color,M.Fabric)
	part(f,"Emblem",c*CF(1.8,8.6,0)*CFrame.Angles(0,0,math.pi/4),V(1.35,1.35,.18),cream)
	part(f,"Hem",c*CF(1.8,6,0),V(2.72,.22,.17),gold)
end

-- A rosa dos ventos é plana para manter a vista e a passagem de quem chega.
local plaza = district("CompassSquare")
disk(plaza,0,0,28,.525,ink,M.Slate)
disk(plaza,0,0,24,.55,gold)
disk(plaza,0,0,23,.575,rgb(69,111,128),M.Marble)
for i=0,7 do
	local c = at(0,.61,0)*yaw(i*45)
	local long = i%2==0
	local len = long and 8 or 5
	part(plaza,"Ray",c*CF(0,0,-len/2-1),V(1,.08,len),long and cream or mint)
	part(plaza,"Point",c*CF(0,.01,-len-1)*yaw(45),V(2,.09,2),long and gold or mint)
	part(plaza,"Paving",c*CF(0,-.61,-13)*yaw(45),V(1.4,1.12,1.4),cream)
end
disk(plaza,0,0,6,.68,gold)
disk(plaza,0,0,5,.71,mint)
part(plaza,"NorthStar",at(0,.72,0)*yaw(45),V(2.6,.08,2.6),cream)
for _,s in {-1,1} do
	for _,z in {-23,19} do
		local x = s*(z<0 and 12 or 21)
		disk(plaza,x,z,10,.75,ink,M.Slate,true)
		disk(plaza,x,z,9.5,.85,gold)
		disk(plaza,x,z,9,1,rgb(91,150,91),M.Grass,true)
		prop(plaza,z<0 and "TreePine" or "TreeMagic",at(x,1,z),z<0 and .84 or .93)
		for i=0,4 do
			prop(plaza,"BushFlower",at(x,1,z)*yaw(i*72)*CF(0,0,3),.72)
		end
	end
end

-- A área central do jardim fica desimpedida para a câmera orbital.
local garden = district("EggGarden")
local gx,gz = -60,34
lane(garden,-30,34,gx,gz,10,.31,lilac)
lane(garden,-61,3,-61,24,7,.22,lilac)
disk(garden,gx,gz,45,.32,ink,M.Slate,true)
disk(garden,gx,gz,43,.38,lilac)
disk(garden,gx,gz,41,.43,rgb(199,188,208),M.Marble,true)
disk(garden,gx,gz,28,.48,gold)
disk(garden,gx,gz,27,.51,rgb(101,90,146),M.Slate,true)
disk(garden,gx,gz,19,.59,cream,M.Marble,true)
local arch = at(-76,.43,34)*yaw(90)
prop(garden,"Arch",arch,1.58)
for _,s in {-1,1} do
	prop(garden,"TreeMagic",at(-81,0,34+s*17)*yaw(70*s),1.53)
	prop(garden,"Crystal",at(-71,.43,34+s*12),1.15)
	prop(garden,"Crystal",at(-69,.43,34+s*14),.68)
	prop(garden,"Lamp",at(-44,.43,34+s*6)*yaw(90),1.1)
	for i=0,3 do
		local c = at(gx,.43,gz)*yaw(s*(31+14*i))*CF(18,0,0)
		prop(garden,"BushFlower",c,1.04)
	end
end
-- Coroa em forma de ovo no arco do jardim.
local crest = arch*CF(0,21.8,0)
part(garden,"Shell",crest,V(5.4,7.1,5.4),cream,M.Marble,false,Enum.PartType.Ball)
for i=0,7 do
	local c = crest*yaw(i*45)
	part(garden,"Scale",c*CF(0,-.4,2.61)*CFrame.Angles(0,0,math.pi/4),V(1.3,1.3,.22),i%2==0 and mint or lilac)
	part(garden,"Nest",c*CF(0,-2.6,2)*CFrame.Angles(.64,0,0),V(1.9,3,.5),gold,M.Metal)
end

local fair = district("HarvestMarket")
lane(fair,64,-22,64,23,16,.115,red)
for _,s in {-1,1} do
	local stall = prop(fair,h.NPCs.MarketStall,at(66,.115,s*18)*yaw(s==1 and 0 or 180))
	for _,p in stall:GetChildren() do
		if p.Name=="Awning" and p.Color.G<.5 then p.Color = s==1 and mint or gold end
	end
	prop(fair,"GardenBed",at(58,.115,s*18),1.28)
	prop(fair,"GardenBed",at(71,.115,s*18),1.28)
	standard(fair,at(55,0,s*9)*yaw(-s*90),red)
end
-- Festão sobre o corredor da feira.
for _,z in {-13,13} do
	part(fair,"Mast",at(59,5.615,z),V(.4,11,.4),wood,M.Wood)
end
for i=-6,6 do
	local y = 9.4+1.6*(i/6.5)^2
	local c = at(59,y,i*2)*CFrame.Angles(-.246*i/6.5,0,0)
	part(fair,"Cord",c,V(.11,.11,2.09),wood)
	part(fair,"Bunting",c*CF(0,-.74,0),V(.08,1.45,1.42),({red,gold,mint,cream})[(i+6)%4+1],M.Fabric)
end

local ranch = district("CloverRanch")
lane(ranch,-67,-26,-79,-26,7,.105,gold)
for _,z in {-15,3} do
	for i=1,5 do prop(ranch,"Fence",at(-98+i*5,0,z),1.1) end
end
for i=1,3 do prop(ranch,"Fence",at(-96,0,-18+i*6)*yaw(90),1.3) end
for _,z in {-12,0} do prop(ranch,"Fence",at(-72.5,0,z)*yaw(90),1.3) end
for i=0,2 do
	prop(ranch,h.TrainingYard.HayBale,at(-88+(i%2)*3.3,i==2 and 2.23 or 0,-11)*yaw(4))
end
prop(ranch,"TreeOak",at(-89,0,-1),.91)
prop(ranch,"Lamp",at(-72,0,-18),1.13)
standard(ranch,at(-54,0,-15)*yaw(90),mint)
for i=0,2 do
	local c = at(-81+i*4,0,-9)
	prop(ranch,"BushFlower",c,.66)
	prop(ranch,"GardenBed",at(-79+i*4,0,6),1.32)
end

local arena = district("TrainingGrounds")
lane(arena,31,31,51,42,9,.26,red)
lane(arena,50,42,68,42,9,.19,red)
lane(arena,60,20,60,38,7,.15,red)
for _,s in {-1,1} do
	standard(arena,at(54,0,42+s*7)*yaw(s*90),red)
	standard(arena,at(87,0,42+s*10)*yaw(s*90),red)
	for i=0,3 do
		local c = at(94+i*2,0,42+s*5)
		part(arena,"Terrace",c*CF(0,.55+i*.5,0),V(2,1.1+i,9.95),wood,M.WoodPlanks,true)
		part(arena,"Seat",c*CF(0,1.2+i,0),V(2,.2,9.95),gold,M.Wood,true)
	end
	prop(arena,"TreePine",at(98,0,42+s*17),1.34)
end

local gates = district("GatewayWalk")
for _,s in {-1,1} do
	local side = s==-1 and gold or red
	standard(gates,at(s*22,0,-46)*yaw(s==1 and 0 or 180),side)
	standard(gates,at(s*9,0,-53)*yaw(s==1 and 0 or 180),mint)
	for i=0,3 do
		prop(gates,"BushFlower",at(s*(14+2*i),0,-49-i),.94)
	end
	prop(gates,"TreePine",at(s*23,0,-67),1.4)
	prop(gates,"TreeMagic",at(s*13,0,-89),1.52)
	prop(gates,s==-1 and "Mesa" or "Obsidian",at(s*57,0,-72)*yaw(s*38),1.8)
	prop(gates,s==-1 and "Cactus" or "LavaRock",at(s*47,0,-76),1.23)
	prop(gates,s==-1 and "DesertShrub" or "DeadTree",at(s*65,0,-52),1.14)
end

-- Rua residencial atrás do chafariz.
local walk = district("FountainLane")
lane(walk,-33,78,0,93,7,.23,mint)
lane(walk,0,93,35,78,7,.21,mint)
lane(walk,0,88,0,96,8,.255,mint)
disk(walk,0,93,12,.28,stone,M.Cobblestone,true)
for _,s in {-1,1} do
	local house = prop(walk,"Cottage",at(32*s,0,99)*yaw(s*33),1.63)
	house.PrimaryPart.CanCollide = true
	lane(walk,20*s,84,26*s,91,5,.18,gold)
	prop(walk,"Lamp",at(16*s,0,80),1.13)
	prop(walk,"TreeOak",at(s*21,0,71),1.07)
	for i=1,3 do
		prop(walk,"BushFlower",at(s*(17+i*2),0,74),.82)
	end
	local c = at(17*s,0,90)*yaw(s*-24)
	for _,side in {-1,1} do
		part(walk,"Support",c*CF(2.6*side,.85,0),V(.45,1.7,1.8),ink,M.Metal)
	end
	part(walk,"Bench",c*CF(0,1.85,0),V(7,.3,2),wood,M.Wood,true)
	part(walk,"Back",c*CF(0,2.74,.86),V(7,1.6,.28),wood,M.Wood)
end
prop(walk,"TreeMagic",at(0,0,111),1.8)
-- Realoca somente elementos preexistentes que cruzam as novas áreas.
local function move(m,x,y,z)
	m:PivotTo(at(x,y,z)*m:GetPivot().Rotation)
end
local n = 0
local terrain = RaycastParams.new()
terrain.FilterType = Enum.RaycastFilterType.Include
terrain.FilterDescendantsInstances = {workspace.Terrain}
for _,folder in {h.Decor,h.Gardens} do
	for _,m in folder:GetChildren() do
		local p = m:GetPivot().Position
		local x,z = p.X,p.Z+3000
		if m.Name=="Cottage" and math.abs(x+72)<1 then
			move(m,-106,0,-21)
		elseif m.Name=="Lamp" and math.abs(x+33)<1 and z>30 then
			move(m,-35,0,40)
		elseif m.Name=="Rocks" or m.Name=="BushFlower" or m.Name:find("^RF_") then
			if (z>69 and z<108 and math.abs(x)<41) or (x+60)^2+(z-34)^2<25^2 or (x>43 and x<102 and z>-22 and z<56)
				or (x<-57 and x>-96 and z>-18 and z<9) or (math.abs(z-34)<6 and x<-31 and x>-46) then
				n+=1
				local t = n*2.4
				local radius = 115+n%4*4
				local u,v = math.cos(t)*radius,math.sin(t)*radius
				local ground = workspace:Raycast(at(u,40,v).Position,V(0,-90,0),terrain)
				local box,size = m:GetBoundingBox()
				move(m,u,(ground and ground.Position.Y or 0)+p.Y-box.Y+size.Y/2,v)
			end
		end
	end
end
local altar = h.Shrine.Altar
move(h.Shrine.RuneRing,gx,.665,gz)
move(h.Shrine.RuneInner,gx,.69,gz)
move(altar,gx,.79,gz)
h.Shrine.WorldPivot = altar:GetPivot()
h.Plaza.RuneRing.Color = gold
h.Plaza.RuneRing.Material = M.Metal
h.TrainingYard.PadRim.Color = red
if old then old:Destroy() end
root.Parent = h
return #root:GetDescendants()
