-- Studio Edit. Run after review_map. Set RESTORE to undo just the connections.
local RESTORE=false
local h=workspace.World.Hub
local roads=h.Roads
local old=roads.VilaDasErvas
local history=game:GetService("ChangeHistoryService")
local V,C=Vector3.new,CFrame.new
history:SetWaypoint("Runan | Antes das ligações")
local previous=roads:FindFirstChild("VillageLinks")
if previous then
	assert(previous:GetAttribute("BuiltLinks"))
	previous:Destroy()
end
for _,p in h:GetDescendants() do
	for k,v in p:GetAttributes() do
		if k:sub(1,10)=="BeforeLink" then
			p[k:sub(11)]=v
			p:SetAttribute(k,nil)
		end
	end
end
if RESTORE then
	history:SetWaypoint("Runan | Restaurar caminhos")
	return "Restored"
end
local folder=Instance.new("Folder")
folder.Name="VillageLinks"
folder:SetAttribute("BuiltLinks",true)
folder.Parent=roads
local function set(p,k,v)
	if p[k]==v then return end
	if p:GetAttribute("BeforeLink"..k)==nil then p:SetAttribute("BeforeLink"..k,p[k]) end
	p[k]=v
end
local function clear(p)
	set(p,"Transparency",1)
	set(p,"CanCollide",false)
	set(p,"CanTouch",false)
	set(p,"CanQuery",false)
end
local function shift(model,delta)
	for _,p in model:GetDescendants() do
		if p:IsA("BasePart") then set(p,"CFrame",p.CFrame+delta) end
	end
end
-- Clear obsolete stepping stones and the ends of the fences across the doors.
for _,p in h.Gardens:GetChildren() do
	if p.Name=="Paver" then clear(p) end
	if p.Name=="Fence" and p.Mesh.Position.Z>-2950 and math.abs(p.Mesh.Position.X)>29 then
		clear(p.Mesh)
	end
end
for _,m in h:GetDescendants() do
	if m.Name=="Rocks" and m:IsA("Model") and m:FindFirstChild("Mesh") then
		local p=m.Mesh.Position
		local function relocate(x,z) shift(m,V(x-p.X,0,z-p.Z)) end
		if (p-V(35.9,1,-2936.4)).Magnitude<2 then relocate(57,-2912)
		elseif (p-V(42.5,1,-2928.5)).Magnitude<2 then relocate(71,-2936)
		elseif (p-V(-48.2,1,-2942.6)).Magnitude<2 then relocate(-63,-2938)
		elseif (p-V(25.5,1,-2943.4)).Magnitude<2 then relocate(14,-2947) end
	end
end
for _,lamp in h.Decor:GetChildren() do
	if lamp.Name=="Lamp" and (lamp.Mesh.Position-V(32.88,4.94,-2967.12)).Magnitude<1 then
		shift(lamp,V(6,0,-4))
	end
end
for _,crystal in h.Village.EggGarden:GetChildren() do
	if crystal.Name=="Crystal" and crystal.Mesh.Position.Z>-2960 then
		shift(crystal,V(-6,0,-3))
	end
end
for _,bed in h.Village.HarvestMarket:GetChildren() do
	if bed.Name=="GardenBed" then
		local plant=bed:FindFirstChild("Grove_bush")
		if plant and plant.Position.X<60 and plant.Position.Z>-2990 then shift(bed,V(-5,0,0)) end
	end
end
-- Retain the main avenues. Replace the short radial paths and the lanes
-- passing straight through the trees and stalls.
for _,p in old:GetChildren() do
	local x,z=p.Position.X,p.Position.Z
	if p:IsA("BasePart") and (
		(math.abs(x)>9 and z>-2935 and z<-2900)
		or (x>26 and z>-2975 and z<-2950)
		or (x>56 and z>-3030 and z<-2975 and p.Size.Z>19)
		or (x<-33 and x>-46 and z>-2978 and z<-2965)
	) then clear(p) end
end

local function slab(id,cf,size,hex,mat,round)
	local p=Instance.new("Part")
	p.Name=id
	p.Anchored=true
	p.CanCollide,p.CanQuery,p.CanTouch,p.CastShadow=false,false,false,false
	if round then p.Shape=Enum.PartType.Cylinder end
	p.CFrame,p.Size,p.Color,p.Material=cf,size,Color3.fromHex(hex),mat
	p.Parent=folder
end
local function road(width,y,points,trail)
	local shade=if trail then "B48B62" else "BFA689"
	local mat=if trail then Enum.Material.Ground else Enum.Material.Pavement
	local rim=if trail then "856347" else "94745D"
	local function at(p) return V(p[1],0,p[2]) end
	for i=2,#points do
		local a,b=at(points[i-1]),at(points[i])
		local length=(b-a).Magnitude
		local cf=CFrame.lookAt((a+b)*.5,b)
		local top=y+i*.002
		-- A continuous underlay leaves the inside of every junction open.
		for j=0,1 do
			local w=width+j*1.06
			local level=top-.125-j*.048
			local color=if j==0 then shade else rim
			local material=if j==0 then mat else Enum.Material.Brick
			local id=if j==0 then "Lane" else "Edge"
			slab(id,cf*C(0,level,0),V(w,.25,length),color,material)
			if i<#points then
				slab(id,C(b+V(0,level+.001,0))*CFrame.Angles(0,0,math.pi/2),V(.25,w,w),color,material,true)
			end
		end
	end
end
-- Approaches to the two cottages beside the hospital, and the garden loop.
for _,s in {-1,1} do
	road(6.6,.079,{{s*3,-2906},{s*17,-2902},{s*24,-2900}})
	road(6.5,.069,{{s*7,-2916},{s*20,-2916},{s*30,-2922},{s*34,-2934}})
end
road(7,.116,{{-27,-2969},{-31,-2956},{-35,-2945},{-34,-2934},{-37.6,-2932}})
road(7,.113,{{27,-2969},{31,-2960},{36,-2949},{38,-2940},{43,-2936}})
road(6.5,.09,{{34,-2934},{38,-2940}})
-- Direct connection from the central square to the egg garden and fusion path.
road(8,.126,{{-30,-2974},{-45,-2968}})
road(8,.101,{{-60,-2989},{-60,-2983}})
road(8,.135,{{-68,-2954},{-75,-2947}})
-- Stable, paddock gate and farmhouse.
road(7,.082,{{-66,-3027},{-74,-3031}})
road(5.8,.076,{{-65,-3023},{-78,-3021},{-86,-3023},{-92,-3029.5},{-96,-3031.5},{-100,-3028.6}})
road(5,.092,{{-64,-3004},{-73,-3006},{-81,-3006}})
-- Market aisle to the training gate, staying on the plaza side of the stalls.
road(8,.097,{{29,-2971},{39,-2959},{62,-2959},{79,-2959}})
road(6.6,.086,{{60,-3000},{60,-2974},{62,-2959}})
road(8,.083,{{65,-3005},{65,-3018}})
road(8,.08,{{69,-3000},{75,-3000}})
road(7.5,.065,{{78,-2959},{94,-2958},{109,-2939},{125,-2920}},true)
-- Hide low flowers away from the finished paths. Preserve their original models.
local function overlaps(pos,extra)
	for _,lane in folder:GetChildren() do
		if lane.Name~="Lane" then continue end
		local v=lane.CFrame:PointToObjectSpace(pos)
		if lane.Shape==Enum.PartType.Cylinder then
			if Vector2.new(v.Y,v.Z).Magnitude<lane.Size.Y*.5+extra then return true end
		elseif math.abs(v.X)<lane.Size.X*.5+extra and math.abs(v.Z)<lane.Size.Z*.5+extra then return true end
	end
	return false
end
for _,p in h:GetDescendants() do
	if (p.Name=="Grove_bush" or p.Name=="Grass" or p.Name=="Foliage") and p:IsA("BasePart") and p.Transparency<1 and p.Parent.Name~="GardenBed" and overlaps(p.Position,.6) then
		clear(p)
	end
end
history:SetWaypoint("Runan | Caminhos conectados")
return #folder:GetChildren()
