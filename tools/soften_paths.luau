-- Studio Edit. Apply after connect_village. Only the finish changes.
local RESTORE=false
local world=workspace.World
local h=world.Hub
local links=h.Roads.VillageLinks
local trails=world.Biomes.Forest:FindFirstChild("Trails",true)
local history=game:GetService("ChangeHistoryService")
local V,C=Vector3.new,CFrame.new
local M=Enum.Material
local previous=links:FindFirstChild("WornPaths")
history:SetWaypoint("Runan | Antes do desgaste")
if previous and previous:GetAttribute("PathFinish") then previous:Destroy() end
for _,root in {links,trails} do
	for _,p in root:GetChildren() do
		if p:GetAttribute("OriginalOpacity")~=nil then
			p.Transparency=p:GetAttribute("OriginalOpacity")
			p:SetAttribute("OriginalOpacity",nil)
		end
	end
end
if RESTORE then history:SetWaypoint("Runan | Restaurar acabamento") return "Restored" end
local folder=Instance.new("Folder")
folder.Name="WornPaths"
folder:SetAttribute("PathFinish",true)
folder.Parent=links
local function fade(p,value)
	p:SetAttribute("OriginalOpacity",p.Transparency)
	p.Transparency=value
end
local function surface(id,cf,size,material,color,opacity,shape)
	local p=Instance.new("Part")
	p.Name=id
	p.Anchored=true
	p.CanCollide,p.CanTouch,p.CanQuery,p.CastShadow=false,false,false,false
	p.Shape=shape or Enum.PartType.Block
	p.Material,p.Color,p.Transparency=material,Color3.fromHex(color),1-opacity
	p.Size,p.CFrame=size,cf
	p.Parent=folder
	return p
end
local function smooth(t)
	t=math.clamp(t,0,1)
	return t*t*(3-2*t)
end
local function findLane(x,z)
	local p
	for _,v in links:GetChildren() do
		if v.Name=="Lane" and v.Shape==Enum.PartType.Block and (v.Position*V(1,0,1)-V(x,0,z)).Magnitude<.6 then
			p=v break
		end
	end
	return assert(p,"Missing path near "..x..", "..z)
end
local function cover(p,length,mat,color,label)
	-- Soft overlay, thin enough not to show a raised edge at grazing angles.
	local n=math.ceil(length*2.35)
	local step=length/n
	local top=p.Size.Y*.5+.012
	for i=1,n do
		local t=(i-.5)/n
		local a=smooth(t)
		surface(label,p.CFrame*C(0,top-.025,-p.Size.Z*.5+length*(1-t)),
			V(p.Size.X,.05,step+.001),mat,color,a)
	end
end
local function edging(lane,from,to)
	for _,p in links:GetChildren() do
		if p.Name=="Edge" and p.Shape==Enum.PartType.Block and (lane.Position-p.Position).Magnitude<.1 then
			fade(p,1)
			local length=lane.Size.Z
			local n=math.ceil(length/1.6)
			for i=1,n do
				local t=(i-.5)/n
				local w=.53*(from+(to-from)*smooth(t))
				if w<.055 then continue end
				for _,side in {-1,1} do
					surface("Kerb",p.CFrame*C(side*(lane.Size.X+w)*.5,.1,length*(.5-t)),
						V(w,.05,length/n+.001),M.Brick,"94745D",math.min(w*2.8,1))
				end
			end
		end
	end
end
local market=findLane(70.5,-2959)
local gate=findLane(117,-2929.5)
-- Expose the painted terrain itself under the last paving stones.
fade(market,.975)
local n=27
for i=1,n do
	local t=(i-.5)/n
	local d=market.Size.Z/n
	local alpha=1-smooth((t-.2)/.78)
	surface("Pavers",market.CFrame*C(0,.112,market.Size.Z*(.5-t)),V(market.Size.X,.05,d+.001),
		M.Pavement,"BFA689",alpha)
end
edging(market,1,0)
for _,p in links:GetChildren() do
	if p.Name=="Edge" and p.Color:ToHex():lower()=="856347" then
		fade(p,1)
	elseif p.Name=="Lane" and p.Material==M.Ground then
		-- Allow the terrain's soft grass border through the trail shoulders.
		fade(p,.78)
		if p.Shape==Enum.PartType.Block then
			for i=1,5 do
				surface("Shoulder",p.CFrame*C(0,.101+i*.001,0),
					V(p.Size.X-i*.78,.05,p.Size.Z),M.Ground,"B48B62",.21)
			end
		end
	end
end
cover(gate,12,M.Sand,"CDAA75","Sand")
-- The lane surface is still continuous under the worn sections.
local paddock=findLane(-68.5,-3005)
local pen=findLane(-77,-3006)
cover(paddock,5,M.Ground,"B48B62","Earth")
edging(paddock,1,0)
fade(pen,.98)
for _,p in links:GetChildren() do
	if (p.Name=="Edge" or p.Name=="Lane") and (p.Position*V(1,0,1)-V(-73,0,-3006)).Magnitude<.25 then
		fade(p,1)
	elseif p.Name=="Edge" and (p.Position-pen.Position).Magnitude<.1 then
		fade(p,1)
	end
end
surface("Bend",C(-73,.089,-3006)*CFrame.Angles(0,0,math.pi/2),V(.05,5,5),
	M.Ground,"B48B62",1,Enum.PartType.Cylinder)
for i=1,16 do
	local t=(i-.5)/16
	local z=pen.Size.Z*(.5-t)
	local width=pen.Size.X*(1-.31*t*t+.035*math.sin(t*12))
	surface("Paddock",pen.CFrame*C(0,.112,z),V(width,.05,pen.Size.Z/16+.001),
		M.Ground,"B48B62",1-smooth((t-.15)/.85))
end
-- Carry the local palette onto the approach while preserving gold inlays.
local finishes={
	Portal_Desert={M.Sandstone,"DC9552"},
	Portal_Forest={M.Ground,"96754D"},
	Portal_Volcano={M.Basalt,"754C48"},
}
for _,portal in h.Portals:GetChildren() do
	local finish=finishes[portal.Name]
	if not finish then continue end
	local center=portal.Base.Position*V(1,0,1)
	for _,base in h.Landscape:GetChildren() do
		if base.Name=="Foundation" and (base.Position*V(1,0,1)-center).Magnitude<1 then
			surface("Threshold",base.CFrame+Vector3.yAxis*(base.Size.X*.5-.009),
				V(.05,base.Size.Y,base.Size.Z),finish[1],finish[2],.79,Enum.PartType.Cylinder)
		end
	end
	for _,path in h.Roads.VilaDasErvas:GetChildren() do
		if path.Name~="Paving" or path.Transparency==1 then continue end
		local dist=path.CFrame:PointToObjectSpace(center)
		if math.abs(dist.X)>.5 or dist.Z>0 or -dist.Z>path.Size.Z*.5+13 then continue end
		local r=math.abs(dist.Z)-13
		for i=1,22 do
			local t=(i-.5)/22
			surface("Approach",path.CFrame*C(0,path.Size.Y/2-.012,11*(1-t)-r),
				V(path.Size.X-1,.05,.5),finish[1],finish[2],.8*smooth(t))
		end
	end
end
-- The clearing meets the trail along an arc, so fade it radially.
for _,p in trails:GetChildren() do
	if p.Name=="PortalWalk" and p.Material==M.Cobblestone then
		fade(p,.96)
		local r=p.Size.Y*.5
		local prior=.04
		for j=1,12 do
			local t=j/12
			local opacity=.04+.96*smooth(t)
			local d=2*(r-t*6.5)
			surface("Clearing",p.CFrame+Vector3.yAxis*(p.Size.X*.5-.025+j*.002),
				V(.05,d,d),p.Material,p.Color:ToHex(),(opacity-prior)/(1-prior),Enum.PartType.Cylinder)
			prior=opacity
		end
	end
end
history:SetWaypoint("Runan | Desgaste dos caminhos")
return #folder:GetChildren()
