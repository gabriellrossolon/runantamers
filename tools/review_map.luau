-- Run after dress_runangrove and dress_hospital_roads in Studio Edit.
local RESTORE = false
local w = workspace.World
local hub = w.Hub
local wild = w.Wildlands
local lib = game.ServerStorage.ArtLibrary.RunanGrove
local history = game:GetService("ChangeHistoryService")
local V,CF,Y = Vector3.new,CFrame.new,Vector3.yAxis
local function yaw(angle) return CFrame.Angles(0,angle,0) end
local stats={}
local function count(k) stats[k]=(stats[k] or 0)+1 end
local mark="RunanMapRevision"
local saved="BeforeMapRevision"
local function set(p,key,value)
	if p[key]==value then return end
	if p:GetAttribute(saved..key)==nil then p:SetAttribute(saved..key,p[key]) end
	p[key]=value
end
local function hide(p)
	set(p,"Transparency",1)
end
if not RESTORE then
	for _,key in {"fir","bush","snag","logwood","stump","bench","hay"} do
		assert(lib[key].PrimaryPart and lib[key].PrimaryPart.MeshId~="",key)
	end
end
history:SetWaypoint("Runan | Antes da revisão")
for _,p in w:GetDescendants() do
	if p:GetAttribute(mark) then
		p:Destroy()
	elseif p:IsA("BasePart") then
		for _,key in {"CFrame","Transparency","Size"} do
			local value=p:GetAttribute(saved..key)
			if value~=nil then
				p[key]=value
				p:SetAttribute(saved..key,nil)
			end
		end
	end
end
if RESTORE then
	history:SetWaypoint("Runan | Reverter revisão")
	return "Restored"
end
local function mesh(parent,key,cf,size,tint)
	local p=lib[key].PrimaryPart:Clone()
	p:ClearAllChildren()
	p.Name="Woodland_"..key
	p:SetAttribute(mark,true)
	p.Size=size
	p.CFrame=cf
	p.PivotOffset=CF(0,-size.Y/2,0)
	p.Anchored=true
	p.CanCollide,p.CanTouch,p.CanQuery=false,false,false
	if tint then p.Color=Color3.fromHex(tint) end
	if key=="bush" then p:AddTag("RunanFlowers") end
	p.Parent=parent
	count(key)
	return p
end
local rp=RaycastParams.new()
rp.FilterType=Enum.RaycastFilterType.Include
rp.FilterDescendantsInstances={workspace.Terrain}
local function terrain(pos)
	return workspace:Raycast(pos+Y*120,-Y*260,rp)
end
local seen={}
for _,p in w:GetDescendants() do
	if p:IsA("BasePart") then
		if (p.Name=="Liana" or p.Name=="Root") and p.Parent.Name=="RF_Tree_Broadleaf_01" and p:IsDescendantOf(wild.Hollow) and not p.CanCollide then
			hide(p)
			count("oldVinesAndRoots")
		elseif p.Name=="Knot" and (p.Parent==wild.Roots or p.Parent==w.Biomes.Forest.Decor.Crown) then
			local key=tostring(p.CFrame).."/"..tostring(p.Size)
			if seen[key] then hide(p) count("duplicate") else seen[key]=true end
		elseif p.Name=="Grove_cap" and p:IsDescendantOf(wild) and not p.CanCollide then
			local hit=terrain(p.Position)
			if hit then
				local dy=hit.Position.Y-(p.Position.Y-p.Size.Y/2)
				if dy<-.65 or dy>p.Size.Y*.4 then
					if hit.Material==Enum.Material.Water then hide(p)
					else set(p,"CFrame",p.CFrame+Y*(dy-p.Size.Y*.035)) end
					count("capAdjusted")
				end
			end
		elseif p.Name=="Grove_pine" and p:IsDescendantOf(hub.Village) then
			hide(p)
			local base=p.Position-Y*p.Size.Y*.5
			if p.Parent.Parent.Name=="CompassSquare" then
				-- Keep the view to both side portals clear from the plaza.
				local root=p.Parent:FindFirstChild("RootHit")
				if root then
					set(root,"Size",V(3.1,7.1,7.1))
					set(root,"CFrame",CF(base+Y*1.8)*root.CFrame.Rotation)
				end
				mesh(p.Parent,"bush",CF(base+Y*1.75)*p.CFrame.Rotation,V(8.7,4.2,8.7))
			else
				mesh(p.Parent,"fir",p.CFrame,p.Size*V(.87,1,.87),"909FA2")
			end
		elseif p.Parent==hub.Hospital or p.Parent.Name=="FountainLane" then
			local inside=p.Parent==hub.Hospital
			if p.Name=="Bench" then
				hide(p)
				local face=if inside then yaw(math.sign(p.Position.X)*math.pi/2) else p.CFrame.Rotation
				local height=if inside then 3.45 else 4
				local y=if inside then 1.14 else 0
				mesh(p.Parent,"bench",CF(p.Position.X,y+height/2,p.Position.Z)*face,V(if inside then 8 else 7,height,2.45))
			elseif (inside and p.Name=="BenchLeg") or (not inside and (p.Name=="Back" or p.Name=="Support")) then
				hide(p)
			end
		end
	end
end

for _,m in w:GetDescendants() do
	if not m:IsA("Model") then continue end
	local foot=m:GetAttribute("Foot")
	if m.Name=="RF_Tree_Broadleaf_01" and foot and m:FindFirstChild("Trunk") then
		local trunk=m.Trunk
		local bottom=trunk.Position-Y*trunk.Size.Y*.5
		-- Only repair the two displaced models identified in this version of the map.
		if (bottom-V(-25.196,2.5,165.84)).Magnitude<.1 or (bottom-V(6.42,36.433,-352.168)).Magnitude<.1 then
			local delta=foot-bottom
			for _,v in m:GetDescendants() do
				if v:IsA("BasePart") then set(v,"CFrame",v.CFrame+delta) end
			end
			count("treeAdjusted")
		end
	elseif m.Name=="HayBale" and m:FindFirstChild("Hay") then
		local hay=m.Hay
		for _,v in m:GetChildren() do if v:IsA("BasePart") then hide(v) end end
		mesh(m,"hay",hay.CFrame,hay.Size*V(1.02,1.06,1.04))
	elseif not m:IsDescendantOf(hub) then
		local key=if m.Name:match("^RF_Bush_Flowering_%d%d$") then "bush"
			elseif m.Name=="RF_Tree_Dead_01" then "snag"
			elseif m.Name=="RF_Stump_01" then "stump"
			elseif m.Name=="RF_Log_Broken_02" then "logwood" else nil
		if not key then continue end
		local cf,size=m:GetBoundingBox()
		local pos=foot or cf.Position-Y*size.Y*.5
		local angle=Random.new(math.floor(pos.X*13+pos.Z*29)):NextNumber(0,6.28)
		local frame=CF(pos+Y*size.Y*.5)*yaw(angle)
		local tint=nil
		if key=="logwood" then
			local axis=m.BrokenEnd.CFrame.RightVector
			frame=CFrame.lookAlong(cf.Position,axis)
			size=V(size.Z,size.Y,size.X)
		elseif key=="snag" then
			local h=size.Y
			local trunk=m.Trunk
			frame=CF(trunk.Position.X,pos.Y+h*.5,trunk.Position.Z)*yaw(angle)
			size=V(h*.57,h,h*.47)
		elseif key=="bush" then
			local width=math.clamp(math.max(size.X,size.Z),size.Y*1.1,size.Y*1.85)
			size=V(width,size.Y,width)
			if m:IsDescendantOf(wild.Bloom) then tint="DDA6BD"
			elseif m:IsDescendantOf(wild.Falls) then tint="94BEC3" end
		end
		for _,v in m:GetDescendants() do if v:IsA("MeshPart") then hide(v) end end
		mesh(m,key,frame,size,tint)
	end
end
history:SetWaypoint("Runan | Revisão da vila e da mata")
return stats
