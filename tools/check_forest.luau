-- Verificação em Edit, depois de construir a Floresta. Não altera o mapa.
local w = workspace.World
local f = w.Biomes.Forest
local zones = require(game.ReplicatedStorage.Shared.Config.ForestZones:Clone())
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include
params.FilterDescendantsInstances = {workspace.Terrain}
params.IgnoreWater = true
params.RespectCanCollide = true
local stats = {grounded=0, trunks=0, signs=0, hub=0, Dew=0, Amber=0, Moon=0}
local errors = {}
local function check(ok, obj)
	if not ok then table.insert(errors, obj:GetFullName()) end
end
for _,obj in f:GetDescendants() do
	local seat = obj:GetAttribute("SeatY")
	if seat then
		local p = obj:GetPivot().Position
		local hit = workspace:Raycast(Vector3.new(p.X,160,p.Z), Vector3.new(0,-300,0), params)
		check(hit and math.abs(hit.Position.Y-seat)<=.25, obj)
		stats.grounded += 1
	end
	if obj:HasTag("ForestSign") then
		check(zones.Zones[obj:GetAttribute("Zone")],obj)
		stats.signs += 1
	end
end
for _,tree in f.Landscape:GetChildren() do
	local hit = tree:FindFirstChild("TrunkHit")
	check(hit and hit.CanCollide and hit.CanQuery,tree)
	stats.trunks += 1
end
for _,obj in w.Hub:GetDescendants() do
	if (obj.Parent==w.Hub.Gardens or obj.Parent==w.Hub.Decor) and obj:IsA("Model") and (obj.Name=="Fence" or obj.Name=="Rocks" or obj.Name=="GardenBed") then
		local mesh = obj:FindFirstChild("Mesh")
		-- The garden gates deliberately replace six fence panels with open paths.
		if mesh and obj.Name=="Fence" and mesh:GetAttribute("BeforeLinkCanCollide")==true then
			check(w.Hub.Roads:FindFirstChild("VillageLinks") and mesh.Transparency==1 and not mesh.CanCollide and not mesh.CanQuery,obj)
		else
			check(mesh and mesh.CanCollide and mesh.CanQuery,obj)
		end
		stats.hub += 1
	end
end
params.IgnoreWater=false
for _,sample in {{0,52},{-62,112},{-30,162},{0,169},{30,164},{zones.LakeX,144}} do
	local hit=workspace:Raycast(Vector3.new(sample[1],90,sample[2]),-Vector3.yAxis*140,params)
	check(hit and hit.Material==Enum.Material.Water,f.Decor.Brook)
end
params.IgnoreWater=true
params.FilterDescendantsInstances = {f}
for _,spawn in f.SpawnPoints:GetChildren() do
	local zone = spawn:GetAttribute("Subbiome")
	check(spawn:HasTag("CreatureSpawnPoint") and zones.habitat(spawn.Position)==zone,spawn)
	check(not workspace:Raycast(spawn.Position+Vector3.yAxis*5,-Vector3.yAxis*5,params),spawn)
	stats[zone] += 1
end
for z=35,69,2 do
	local hit = workspace:Raycast(Vector3.new(0,6,z),Vector3.new(0,-8,0),params)
	check(hit and hit.Instance.Name=="Cedar",f.Decor.Brook)
end
local marker = f.Decor.Crown.MinibossSpawn
check((marker.Position-zones.Arena).Magnitude<2 and zones.at(marker.Position)=="Crown" and not zones.habitat(marker.Position),marker)
params.FilterDescendantsInstances={workspace.Terrain,f,w:FindFirstChild("Wildlands")}
local radius=marker:GetAttribute("ArenaRadius")
local floor=f.Decor.Crown.Loam
for x=-radius,radius,2 do
	for z=-radius,radius,2 do
		if x*x+z*z<=radius*radius then
			local hit=workspace:Raycast(zones.Arena+Vector3.new(x,8,z),-Vector3.yAxis*15,params)
			check(hit and hit.Instance==floor,marker)
		end
	end
end
check(stats.signs==0 and stats.trunks>0 and stats.Dew>=10 and stats.Amber>=10 and stats.Moon>=10,f)
local wild=w:FindFirstChild("Wildlands")
if wild then
	params.FilterDescendantsInstances={workspace.Terrain}
	params.IgnoreWater=false
	for i,id in zones.Outer do
		local a=(i-1)*math.pi/4
		local r=zones.loopRadius(a)
		local p=Vector3.new(r*math.cos(a),0,144+r*math.sin(a))
		-- All outer regions have encounters except on the reserved approach to Crown.
		local expected = id
		if p.Z>254 and math.abs(p.X)<18 then expected=nil end
		check(zones.at(p)==id and zones.habitat(p)==expected and wild:FindFirstChild(id),wild)
	end
	for _,obj in wild:GetDescendants() do
		local foot=obj:GetAttribute("Foot")
		if foot then
			check((foot*Vector3.new(1,0,1)-Vector3.new(0,0,144)).Magnitude < zones.MapRadius,obj)
			local hit=workspace:Raycast(foot+Vector3.yAxis*200,-Vector3.yAxis*300,params)
			local trunk=obj:FindFirstChild("Trunk")
			local c,size=obj:GetBoundingBox()
			local bottom=if trunk then trunk.Position.Y-trunk.Size.Y/2 else c.Y-size.Y/2
			check(hit and math.abs(hit.Position.Y-foot.Y)<.25 and math.abs(bottom-foot.Y)<.25,obj)
			stats.grounded+=1
		end
	end
end
return {counts=stats,issues=errors}
