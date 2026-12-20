-- Studio Edit. Rasterize the actual visible road surfaces, including non-queryable art.
local h=workspace.World.Hub
local stride=512
local floor={}
local function id(x,z) return (z+3100)*stride+x+180 end
local function raster(p)
	local s=p.Size/2
	local cf=p.CFrame
	local round=p:IsA("Part") and p.Shape==Enum.PartType.Cylinder
	local dx=math.abs(cf.RightVector.X)*s.X+math.abs(cf.UpVector.X)*s.Y+math.abs(cf.LookVector.X)*s.Z
	local dz=math.abs(cf.RightVector.Z)*s.X+math.abs(cf.UpVector.Z)*s.Y+math.abs(cf.LookVector.Z)*s.Z
	for z=math.ceil(cf.Z-dz),math.floor(cf.Z+dz) do
		for x=math.ceil(cf.X-dx),math.floor(cf.X+dx) do
			local q=cf:PointToObjectSpace(Vector3.new(x,cf.Y,z))
			if (round and (q.Y/s.Y)^2+(q.Z/s.Z)^2<=1)
				or (not round and math.abs(q.X)<=s.X and math.abs(q.Z)<=s.Z) then
				floor[id(x,z)]=Vector3.new(x,6,z)
			end
		end
	end
end
for _,p in h:GetDescendants() do
	if not p:IsA("BasePart") or p.Transparency>=1 then continue end
	local k=p.Name
	if (p:IsDescendantOf(h.Roads) and (k=="Lane" or k=="Roundel" or k=="Paving"))
		or (p.Parent==h.Plaza and (k=="Plaza" or k=="Border"))
		or (p.Parent==h.Landscape and k=="Foundation")
		or (p:IsDescendantOf(h.Village) and k=="Inlay" and p.Size.X>=1)
		or (p:IsDescendantOf(h.FusionSanctum) and (k=="Walk" or k=="Paving" or k=="Step"))
		or (p:IsDescendantOf(h.TrainingYard) and k=="Pad")
		or (p:IsDescendantOf(h.Portals) and (k=="Base" or k=="Step" or k=="Rune"))
		or (p.Parent==h.Hospital and (k=="Step" or k=="Floor")) then raster(p) end
end
local ray=RaycastParams.new()
ray.RespectCanCollide=true
local free={}
for index,origin in floor do
	local hit=workspace:Raycast(origin,-Vector3.yAxis*10,ray)
	if hit and (hit.Position.Y<=1.31 or (hit.Instance:IsDescendantOf(h.Portals) and hit.Position.Y<1.9)) then free[index]=hit.Position.Y end
end
local moves={1,-1,stride,-stride}
local open={}
for index,y in free do
	local clear=true
	for _,d in moves do
		if not free[index+d] or math.abs(free[index+d]-y)>.96 then clear=false break end
	end
	if clear then open[index]=true end
end
local start=id(0,-3000)
assert(open[start],"Plaza blocked")
local queue={start}
local reached={[start]=true}
local i=1
while i<=#queue do
	local k=queue[i]
	i+=1
	for _,d in moves do
		local n=k+d
		if open[n] and not reached[n] then
			reached[n]=true
			table.insert(queue,n)
		end
	end
end
local goals={
	{"Hospital",0,-2865},{"Fonte",9,-2924},{"Casa NE",23,-2900},{"Casa NO",-23,-2900},
	{"Jardim E",40,-2938},{"Jardim O",-36,-2934},{"Casa rural",-99,-3028},
	{"Estabulo",-71,-3030},{"Curral",-78,-3006},{"Tratador",-58,-3027},
	{"Ovos",-53,-2966},{"Fusao",-104,-2911},{"Mercado",73,-3000},
	{"Feira",65,-3014},{"Treino",134,-2910},
	{"Portal E",42,-3050},{"Portal O",-42,-3050},{"Portal central",0,-3065},
}
local failures={}
for _,goal in goals do
	local best=math.huge
	for _,index in queue do
		local p=floor[index]
		best=math.min(best,((p.X-goal[2])^2+(p.Z-goal[3])^2)^.5)
	end
	if best>2 then table.insert(failures,string.format("%s %.1f",goal[1],best)) end
end
return {destinations=#goals,unreachable=failures,connectedCells=#queue}
