--!nocheck
-- Executar em Edit depois dos geradores de mapa. Mude RESTORE para retirar só esta camada.
local RESTORE = false
local world = workspace.World
local hub, forest, wild = world.Hub, world.Biomes.Forest, world.Wildlands
local library = game.ServerStorage.ArtLibrary.RunanGrove
local history = game:GetService("ChangeHistoryService")
local V, CF, A, rgb = Vector3.new, CFrame.new, CFrame.Angles, Color3.fromRGB
local yAxis = Vector3.yAxis
local M = Enum.Material
local brass, cedar, cream, ink = rgb(217,157,75), rgb(106,60,42), rgb(249,219,162), rgb(50,66,84)
local function yaw(t) return A(0,t,0) end
local counts = {}
local function count(name) counts[name] = (counts[name] or 0)+1 end
local function seed(p)
	return Random.new(math.floor(p.X*971+p.Z*1277+p.Y*71))
end

-- A camada mantém a geometria de colisão e os nomes usados pelo jogo.
local marker = "RunanGroveArt"
local attrs = {"Transparency","Color","Material","Saturation","Contrast"}
local grade = game.Lighting:FindFirstChild("Grade")
local function set(o,k,v)
	if o[k] == v then return end
	local key = "GroveOld"..k
	if o:GetAttribute(key)==nil then
		o:SetAttribute(key,if k=="Material" then o.Material.Name else o[k])
	end
	o[k] = v
end
local function restore(o)
	for _,k in attrs do
		local key="GroveOld"..k
		local old=o:GetAttribute(key)
		if old~=nil then
			o[k]=if k=="Material" then M[old] else old
			o:SetAttribute(key,nil)
		end
	end
end
local function clear()
	for _,o in world:GetDescendants() do
		if o:GetAttribute(marker) then o:Destroy()
		elseif o:IsA("BasePart") then restore(o) end
	end
	if grade then restore(grade) end
end
local function finish(p,parent)
	p.Anchored,p.CanCollide,p.CanTouch,p.CanQuery = true,false,false,false
	p:SetAttribute(marker,true)
	p.Parent = parent
	return p
end
local function detail(parent,name,c,size,color,material,shape)
	local p=Instance.new("Part")
	p.Name,p.CFrame,p.Size = name,c,size
	p.Color,p.Material = color,material
	p.Shape = shape or Enum.PartType.Block
	p.CastShadow = size.Y > .4
	return finish(p,parent)
end
local function plant(parent,key,base,height,angle,width,tint)
	local p=library[key].PrimaryPart:Clone()
	p.Name="Grove_"..key
	local scale=height/p.Size.Y
	p.Size=V(p.Size.X*scale*width,height,p.Size.Z*scale*width)
	p.PivotOffset=CF(0,-height/2,0)
	p.CFrame=CF(base+yAxis*height/2)*yaw(angle)
	p.Color=tint or rgb(163,162,165)
	p.CastShadow=height>1.2
	if key=="bush" then p:AddTag("RunanFlowers") end
	count(key)
	return finish(p,parent)
end
local params=RaycastParams.new()
params.FilterType=Enum.RaycastFilterType.Include
params.FilterDescendantsInstances={workspace.Terrain}
params.IgnoreWater=true
local function bed(point,limit)
	local hit=workspace:Raycast(point+yAxis*limit,-yAxis*(limit*2),params)
	return if hit then hit.Position else point
end
local function hide(p) set(p,"Transparency",1) end
local function grounded(p)
	return p.Position-yAxis*(p.Size.Y/2)
end

local treeKeys={TreeOak="oak",TreePine="pine",TreeMagic="magic"}
local function tree(m,mesh,key)
	local h=mesh.Size.Y
	local rnd=seed(mesh.Position)
	local inTown=m:IsDescendantOf(hub)
	local foot=grounded(mesh)
	if not inTown or m.Parent==hub.Decor then foot=bed(foot,math.min(h*.22,7)) end
	local angle=rnd:NextNumber(0,6.28)
	local width=if key=="pine" then 1.14 else rnd:NextNumber(.88,1.02)
	hide(mesh)
	local shade=if key=="magic" and not inTown then rgb(147,136,190) else rgb(158,rnd:NextInteger(157,174),165)
	plant(m,key,foot-yAxis*h*.04,h*1.04,angle,width,shade)
	if not inTown or m.Parent==hub.Decor then
		local dir=yaw(angle)
		local loc=bed(foot+dir.LookVector*h*.16,5)
		plant(m,"bush",loc-yAxis*.3,math.clamp(h*.094,1.75,3.6),angle,1.12)
		if rnd:NextNumber()<.5 then
			local patch=bed(loc+dir.RightVector*2.5,4)
			plant(m,"cap",patch-yAxis*.16,rnd:NextNumber(1.2,2.4),-angle,1)
		end
	end
end

-- Variações locais preservam as cores que orientam o jogador entre biomas.
local regional={TreeAmber=true,TreeMoon=true,TreeCrown=true,RF_Tree_Birch_01=true,RF_Tree_Broadleaf_01=true,RF_Tree_Pine_01=true}
local function canopy(m)
	local trunk=m:FindFirstChild("Trunk",true)
	if not trunk or not trunk:IsA("MeshPart") then return end
	local zone=m.Parent.Name
	local foot=grounded(trunk)
	local rnd=seed(foot)
	local key,tint,width="oak",rgb(157,170,165),.76
	if m.Name=="TreeAmber" then
		key,tint="blossom",rgb(211,132,66)
	elseif m.Name=="TreeMoon" then
		key,tint="magic",rgb(130,106,200)
	elseif zone=="Bloom" then
		key,tint="blossom",rgb(177,rnd:NextInteger(120,171),174)
	elseif m.Name=="RF_Tree_Pine_01" then
		key,tint,width="fir",rgb(139,157,160),.75
	elseif zone=="Hollow" then
		key,tint="magic",rgb(98,124,161)
	elseif zone=="Fen" then
		tint=rgb(140,148,112)
	elseif m.Name=="RF_Tree_Birch_01" then
		key,tint="fir",rgb(153,171,149)
	end
	local top=foot.Y
	for _,p in m:GetDescendants() do
		if p:IsA("MeshPart") and (p.Name=="Branches" or p.Name=="Trunk" or p.Name:find("^Foliage")) then
			top=math.max(top,p.Position.Y+p.Size.Y/2)
			hide(p)
		end
	end
	local h=top-foot.Y
	foot=bed(foot,7)
	plant(m,key,foot-yAxis*h*.042,h*1.04,rnd:NextNumber(0,6.28),width*rnd:NextNumber(.91,1.06),tint)
end

local function boulder(m,p)
	-- Foot mede a base do modelo original. A pedra visual fica na pasta da região.
	local owner=if m:GetAttribute("Foot") then m.Parent else m
	local rnd=seed(p.Position)
	local size=p.Size
	local town=m:IsDescendantOf(hub)
	local h=if town then size.Y*1.38 else size.Y
	local base=grounded(p)
	if not town then base=bed(base,math.min(5,h*.55)) end
	hide(p)
	local moss=m:FindFirstChild("Moss",true)
	if moss then hide(moss) end
	local az=rnd:NextNumber(0,6.28)
	local width=math.max(size.X,size.Z)
	local key=if town or rnd:NextNumber()<.78 then "crag" else "stone"
	local ratio=library[key].PrimaryPart.Size
	local spread=if key=="crag" and not town then 1.35 else 1
	plant(owner,key,base-yAxis*h*.19,h*1.12,az,spread*width*ratio.Y/(ratio.X*h),rgb(151,157,155))
	if h>4 and not town and rnd:NextNumber()<.45 then
		local at=bed(base+yaw(az).RightVector*width*.42,3)
		plant(owner,"cap",at-yAxis*.1,math.clamp(h*.26,.85,2.6),az,1)
	end
end

-- Os cogumelos antigos são partes soltas. Agrupar por centro XZ evita unir pés vizinhos.
local function mushrooms(folder,moon)
	local groups={}
	for _,p in folder:GetChildren() do
		if not p:IsA("BasePart") then continue end
		if p.Name=="Stipe" or p.Name=="Mushroom" or p.Name=="Stem" or p.Name=="Cap" or p.Name=="Gills" then
			local key=string.format("%.2f/%.2f",p.Position.X,p.Position.Z)
			local group=groups[key] or {}
			groups[key]=group
			if p.Name=="Stem" or p.Name=="Stipe" then group.stem=p
			elseif p.Name=="Gills" or p.Material==M.Neon then group.gills=p
			else group.cap=p end
		end
	end
	for _,g in groups do
		local stem,cap=g.stem,g.cap
		if not stem or not cap or not g.gills then continue end
		local bottom=stem.Position-yAxis*(stem.Size.X/2)
		local h=cap.Position.Y+cap.Size.Y/2-bottom.Y
		local rnd=seed(cap.Position)
		local tint=if moon then rgb(115,172,229) elseif cap.Color.B>cap.Color.R then rgb(156,122,209) else rgb(176,161,152)
		hide(stem) hide(cap) hide(g.gills)
		plant(folder,"cap",bottom-yAxis*h*.025,h*1.025,rnd:NextNumber(0,6.28),1.09,tint)
		if h>14 or moon then
			local offset=yaw(rnd:NextNumber(0,6.28)).LookVector*cap.Size.X*.36
			local loc=bed(bottom+offset,4)
			plant(folder,"cap",loc-yAxis*.1,h*.32,rnd:NextNumber(0,6.28),.95,tint)
		end
	end
	if not moon then
		for _,p in folder:GetChildren() do
			if p.Name=="Spot" and p:IsA("BasePart") then hide(p) end
		end
	end
end

local function planter(m,p)
	local size=p.Size
	local c=p.CFrame*CF(0,-size.Y/2,0)
	local w,d=size.X,size.Z
	local h=math.min(size.Y*.5,1.4)
	hide(p)
	detail(m,"Planter",c*CF(0,h/2,0),V(w,h,d),cedar,M.WoodPlanks)
	detail(m,"Lip",c*CF(0,h-.06,0),V(w+.12,.13,d+.12),brass,M.Metal)
	detail(m,"Soil",c*CF(0,h+.015,0),V(w-.18,.07,d-.18),rgb(69,45,40),M.Ground)
	for _,s in {-1,1} do
		local face=c*CF(0,h*.5,s*d*.5)
		detail(m,"Enamel",face,V(w*.82,h*.54,.05),ink,M.SmoothPlastic)
		detail(m,"Lozenge",face*CF(0,0,s*.05)*A(0,0,.785),V(h*.36,h*.36,.1),brass,M.Metal)
		local pos=(c*CF(0,h-.2,s*d*.18)).Position
		plant(m,"bush",pos,size.Y*.69,s*1.7,.98)
	end
end

local function market(m)
	local counter=m:FindFirstChild("Counter")
	if not counter then return end
	for _,p in m:GetChildren() do
		if p:IsA("BasePart") then hide(p) end
	end
	local loc=grounded(counter)+counter.CFrame.LookVector*.26
	plant(m,"stall",loc-yAxis*.05,7.45,math.rad(counter.Orientation.Y),1)
end

local function dress(m,merchant)
	local chest,head=m.UpperTorso,m.Head
	local cloth=if merchant then rgb(50,121,123) else rgb(112,77,46)
	local scarf=if merchant then rgb(192,67,48) else rgb(82,147,108)
	local function wear(p,anchor)
		p.Massless=true
		local weld=Instance.new("WeldConstraint")
		weld.Part0,weld.Part1=anchor,p
		weld.Parent=p
		p.Anchored=false
	end
	local function piece(anchor,c,size,color,mat)
		wear(detail(m,"GroveTailor",anchor.CFrame*c,size,color,mat),anchor)
	end
	local hat=plant(m,"hat",head.Position,1.02,0,if merchant then 1.04 else .96,
		if merchant then rgb(178,165,164) else rgb(139,143,133))
	hat.CFrame=head.CFrame*CF(0,.81,.06)*A(-.09,if merchant then -.22 else .19,if merchant then -.07 else .05)
	wear(hat,head)
	piece(chest,CF(0,.71,0),V(2.08,.26,1.14),scarf,M.Fabric)
	piece(chest,CF(0,-.18,-.525),V(1.19,1.19,.07),cloth,M.Fabric)
	for _,s in {-1,1} do
		piece(chest,CF(s*.61,.48,-.528)*A(0,0,-s*.28),V(.15,.66,.08),cedar,M.Fabric)
		piece(chest,CF(s*.53,.3,-.588),V(.11,.11,.045),brass,M.Metal)
	end
	piece(chest,CF(0,-.68,0),V(2.02,.23,1.21),cedar,M.Fabric)
	piece(chest,CF(0,-.68,-.62)*A(0,0,.785),V(.25,.25,.065),brass,M.Metal)
	piece(chest,CF(0,-1.16,-.54),V(1.59,.75,.09),cloth,M.Fabric)
	piece(chest,CF(0,-1.47,-.595),V(1.55,.07,.035),cream,M.Fabric)
	piece(chest,CF(0,.45,-.613)*A(0,0,.785),V(.22,.22,.08),brass,M.Metal)
end

-- Arbustos inclinados ou suspensos perto dos caminhos da vila.
local function hedge(m)
	local c,size=m:GetBoundingBox()
	local base=c.Position-yAxis*size.Y*.5
	local rnd=seed(c.Position)
	if m.Parent.Name=="Gardens" then base=bed(base,3.5) end
	for _,p in m:GetDescendants() do
		if p:IsA("MeshPart") then hide(p) end
	end
	plant(m,"bush",base-yAxis*.2,size.Y,rnd:NextNumber(0,6.28),rnd:NextNumber(.9,1.22),rgb(147,157,145))
end

local function village()
	-- Repetir os acabamentos dos telhados, canteiros e toldos em escala menor na praça.
	for _,p in hub:GetDescendants() do
		if not p:IsA("BasePart") or p:GetAttribute(marker) then continue end
		if (p.Parent==hub.Plaza or p.Parent==hub.Landscape or p:IsDescendantOf(hub.Village) or p:IsDescendantOf(hub.FusionSanctum)) then
			if p.Material==M.Cobblestone then
				set(p,"Color",rgb(191,166,137))
				set(p,"Material",M.Pavement)
			elseif p.Name=="PathEdge" or p.Name=="Curb" or p.Name=="Border" then
				set(p,"Color",rgb(100,93,91))
			elseif p.Name=="Trim" then
				set(p,"Color",brass)
				set(p,"Material",M.Metal)
			elseif p.Name=="Banner" then
				local c=p.CFrame
				for _,s in {-1,1} do
					detail(p.Parent,"Binding",c*CF(1.23*s,0,0),V(.065,5.28,.16),brass,M.Fabric)
				end
				detail(p.Parent,"Enamel",c*CF(0,.3,0)*A(0,0,.785),V(.85,.85,.2),ink,M.Fabric)
				detail(p.Parent,"Star",c*CF(0,.3,0)*A(0,0,.785),V(.42,.42,.23),brass,M.Metal)
			end
		end
	end
	local plaza=hub.Village.CompassSquare
	for i=0,15 do
		local c=CF(0,.44,-3000)*yaw(math.pi*i/8)
		detail(plaza,"CompassMark",c*CF(0,0,-18)*yaw(.785),V(.84,.065,.84),ink,M.Slate)
		detail(plaza,"CompassInlay",c*CF(0,.035,-18)*yaw(.785),V(.48,.055,.48),brass,M.Metal)
	end
end

local function build()
	local all=world:GetDescendants()
	for _,m in all do
		if not m:IsA("Model") then continue end
		local p=m:FindFirstChild("Mesh")
		local key=treeKeys[m.Name]
		if p and p:IsA("MeshPart") then
			if key then tree(m,p,if key=="pine" and not m:IsDescendantOf(hub.Village) then "fir" else key)
			elseif m.Name=="Rocks" then boulder(m,p)
			elseif m.Name=="BushFlower" then
				hide(p)
				local h=if m:IsDescendantOf(hub.Village.CompassSquare) then 1.78 else math.min(3.6,p.Size.Y*.86)
				plant(m,"bush",grounded(p)-yAxis*.09,h,seed(p.Position):NextNumber(0,6.28),1)
			elseif m.Name=="GardenBed" then planter(m,p) end
		elseif regional[m.Name] then canopy(m)
		elseif m:IsDescendantOf(hub) and m.Name:match("^RF_Bush_Flowering_%d%d$") then hedge(m)
		elseif m.Name=="MarketStall" then market(m)
		elseif m.Name=="RF_Rock_Boulder_03" then
			local rock=m:FindFirstChild("Rock",true)
			if rock then boulder(m,rock) end
		end
	end
	mushrooms(wild.Caps,false)
	mushrooms(forest.Decor.Understory,true)
	village()
	dress(hub.NPCs.Mercadora,true)
	dress(hub.NPCs.Tratador,false)
	if grade then
		set(grade,"Saturation",.035)
		set(grade,"Contrast",.025)
	end
end

if not RESTORE then
	for _,key in {"cap","oak","pine","magic","stone","bush","blossom","crag","fir","stall","hat"} do
		local m=library:FindFirstChild(key)
		assert(m and m.PrimaryPart and m.PrimaryPart:IsA("MeshPart") and m.PrimaryPart.TextureID~="",key)
	end
end
history:SetWaypoint("Runan | Antes da ambientação")
clear()
if not RESTORE then
	local ok,err=pcall(build)
	if not ok then clear() error(err) end
end
history:SetWaypoint("Runan | Ambientação")
return game.HttpService:JSONEncode(counts)
