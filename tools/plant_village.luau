-- Studio Edit. Apply after connect_village and soften_paths. Undo before rebuilding the village.
local RESTORE=false
local h=workspace.World.Hub
local lib=game.ServerStorage.ArtLibrary.RunanGrove
local history=game:GetService("ChangeHistoryService")
local terrain=workspace.Terrain
local V,C,A=Vector3.new,CFrame.new,CFrame.Angles
local M=Enum.Material
local rim=h.Plaza.Border
local roots={h.Gardens,h.Village.CloverRanch,h.Village.HarvestMarket}
local function paint(x,z,from,to)
	local region=Region3.new(V(x,-4,z),V(x+4,0,z+4))
	local mat,occ=terrain:ReadVoxels(region,4)
	if mat[1][1][1]~=from then return false end
	mat[1][1][1]=to
	terrain:WriteVoxels(region,4,mat,occ)
	return true
end
if not RESTORE then assert(lib.floret.PrimaryPart and lib.poppy.PrimaryPart) end
history:SetWaypoint("Runan | Antes dos jardins")
local store=game.ServerStorage:FindFirstChild("VillagePlantersBackup")
if store then
	assert(store:GetAttribute("RunanBeds"))
	local old=h.Gardens:FindFirstChild("FlowerBorders")
	if old and old:GetAttribute("RunanBeds") then old:Destroy() end
	for _,m in store:GetChildren() do
		local index=m:GetAttribute("FromGarden")
		m.Parent=roots[index]
		m:SetAttribute("FromGarden",nil)
	end
	for x,z in store:GetAttribute("Cells"):gmatch("(%d+),(-%d+)") do
		paint(tonumber(x),tonumber(z),M.Grass,M.Brick)
	end
	rim.Color=store:GetAttribute("RimColor")
	rim.Material=M[store:GetAttribute("RimMaterial")]
	store:Destroy()
end
if RESTORE then history:SetWaypoint("Runan | Restituir canteiros") return "Restored" end
local function group(parent,name)
	local g=Instance.new("Folder")
	g.Name=name
	g:SetAttribute("RunanBeds",true)
	g.Parent=parent
	return g
end
store=group(game.ServerStorage,"VillagePlantersBackup")
store:SetAttribute("RimColor",rim.Color)
store:SetAttribute("RimMaterial",rim.Material.Name)
store:SetAttribute("Cells","")
rim.Material=h.Plaza.Plaza.Material
rim.Color=h.Plaza.Plaza.Color
for index,root in roots do
	for _,m in root:GetChildren() do
		if m.Name=="GardenBed" and m:IsA("Model") then
			m:SetAttribute("FromGarden",index)
			m.Parent=store
		end
	end
end
-- Only the remnants of the old brick street in the surface layer of the market.
local cells={}
for x=36,72,4 do
	for z=-3036,-2968,4 do
		if paint(x,z,M.Brick,M.Grass) then table.insert(cells,x..","..z) end
	end
end
store:SetAttribute("Cells",table.concat(cells,";"))
local garden=group(h.Gardens,"FlowerBorders")
local rng=Random.new(7213)
local function rand(a,b) return rng:NextNumber(a,b) end
local stone={"B8906A","D9BA8E","CFA77B","CAB293"}
local count=0
local function place(parent,p,cf,size)
	p.Anchored=true
	p.CanCollide,p.CanTouch,p.CanQuery=false,false,false
	p.Size,p.CFrame=size,cf
	p.CastShadow=size.Y>.8
	p.Parent=parent
end
local function base(parent,cf,size,soil)
	local p=Instance.new("Part")
	p.Name=if soil then "Loam" else "Limestone"
	p.Shape=if soil then Enum.PartType.Cylinder else Enum.PartType.Ball
	p.Material=if soil then M.Ground else M.Limestone
	p.Color=Color3.fromHex(if soil then "604232" else stone[rng:NextInteger(1,4)])
	place(parent,p,cf,size)
end
local function flowers(parent,key,cf,width,height)
	local p=lib[key].PrimaryPart:Clone()
	p:ClearAllChildren()
	p.Name=key
	p.Color=Color3.fromRGB(175,175,175)
	p:AddTag("RunanFlowers")
	place(parent,p,cf*C(0,.21+height*.5,0)*A(0,rand(-3,3),0),V(width,height,width*.95))
	count+=1
end
-- Place successive planting pockets along a circular arc, with staggered heights.
local function border(name,center,length,radius)
	local bed=group(garden,name)
	local function point(d)
		local angle=d/radius
		return center*C(math.sin(angle)*radius,0,(math.cos(angle)-1)*radius)*A(0,angle,0)
	end
	local n=math.ceil(length/2.6)
	for i=0,n do
		local t=i/n
		local cf=point((t-.5)*length)
		local w=3.6+.85*math.sin(math.pi*t)
		base(bed,cf*C(0,.08,0)*A(0,0,math.pi/2),V(.54,w,w),true)
		flowers(bed,"poppy",cf*C(0,0,.36),w*.77,rand(.86,1.38))
		if i<n then flowers(bed,"floret",cf*C(1.24,0,-.42),rand(3.1,3.85),rand(2.3,3.15)) end
	end
	local function rock(cf)
		base(bed,cf*C(0,.16,0)*A(0,rand(-.1,.1),0),V(rand(1.55,1.88),rand(.71,.95),rand(.85,1.14)),false)
	end
	local m=math.ceil(length/1.42)
	for _,s in {-1,1} do
		for i=0,m do
			local t=i/m
			rock(point((t-.5)*length)*C(0,0,s*(1.67+.41*math.sin(t*math.pi))))
		end
		for i=1,3 do
			local angle=i*math.pi/4
			rock(point(s*length*.5)*A(0,s*angle,0)*C(0,0,1.65))
		end
	end
end
for i,deg in {22,63,117,158,201,249,291,339} do
	local angle=math.rad(deg)
	local ray=V(math.cos(angle),0,math.sin(angle))
	local center=V(0,.31,-3000)+ray*43.15
	border("Plaza"..i,CFrame.lookAt(center,center-ray),if i==2 or i==3 then 7.6 else 10.4,43.15)
end
border("Ranch",C(-82,0,-2994.4),13,90)
border("MarketWest",C(53,0,-3016)*A(0,1.25,0),7,18)
border("MarketEast",C(73.5,0,-3018)*A(0,-1.32,0),8,22)
border("MarketNorth",C(71,0,-2975)*A(0,.48,0),9,17)
border("MarketSouth",C(51,0,-2983)*A(0,-.76,0),7,20)
history:SetWaypoint("Runan | Bordas de flores")
return {old=#store:GetChildren(),beds=#garden:GetChildren(),flowers=count,brick=#cells}
