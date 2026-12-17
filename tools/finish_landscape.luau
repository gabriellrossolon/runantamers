-- Rodar no Studio em Edit após reshape_ground. Mantém os modelos interativos existentes.
local w=workspace.World
assert(w:GetAttribute("GroundV2") and w:GetAttribute("GardensV2") and not w:GetAttribute("PathsV2"))
local hub,camp,forest=w.Hub,w.Camp,w.Biomes.Forest
local art=game.ServerStorage.ArtLibrary
local history=game:GetService("ChangeHistoryService")
local token=history:TryBeginRecording("SparkPaths")
local rng=Random.new(74193)
local function rand(a,b) return rng:NextNumber(a,b) end
local function folder(parent)
	local f=Instance.new("Folder")
	f.Name="Landscape"
	f.Parent=parent
	return f
end
local village=hub.Gardens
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
local trunks={}
local clear={}
for _,item in w:GetDescendants() do
	if item.Name=="Trunk" then table.insert(trunks,item)
	elseif item.Name=="Crystal" and item.Parent==w.Meadow.Gardens then
		local p=item:GetPivot().Position
		table.insert(clear,p)
		item.Mesh.Material=Enum.Material.Glass
		item.Mesh.Color=Color3.fromRGB(85,223,255)
		item.Mesh:SetAttribute("AvoidRadius",10)
	end
end
local function valid(x,z,tr)
	local y,n,mat=ground(x,z)
	if not y or n<.985 or mat==Enum.Material.Ground then return false end
	for _,other in trunks do
		if other~=tr and (other.Position.X-x)^2+(other.Position.Z-z)^2<24^2 then return false end
	end
	for _,p in clear do
		if (p.X-x)^2+(p.Z-z)^2<23^2 then return false end
	end
	for _,s in forest.SpawnPoints:GetChildren() do
		if (s.Position.X-x)^2+(s.Position.Z-z)^2<14^2 then return false end
	end
	return true
end
local moved=0
for _,tr in trunks do
	local m=tr.Parent
	local p=tr.Position
	for _,c in clear do
		if (c.X-p.X)^2+(c.Z-p.Z)^2<17^2 then
			for i=1,550 do
				local x,z=rand(-210,210),rand(88,330)
				if valid(x,z,tr) then
					seat(m,x,z,nil,.26)
					moved+=1
					break
				end
			end
			break
		end
	end
end
-- Conecta as três casas novas com pedras baixas de contorno irregular.
for _,pair in {{{-61,-2993},{-68,-2987}},{{-29,-2966},{-40,-2944}},{{29,-2966},{43,-2947}}} do
	local a,b=pair[1],pair[2]
	local start=Vector3.new(a[1],0,a[2])
	local goal=Vector3.new(b[1],0,b[2])
	local count=math.ceil((goal-start).Magnitude/3.1)
	for i=0,count do
		local pos=start:Lerp(goal,i/count)
		local stone=Instance.new("Part")
		stone.Name="Paver"
		stone.Size=Vector3.new(rand(5,6.8),2,2.7)
		stone.CFrame=CFrame.lookAt(pos, pos+goal-start)*CFrame.Angles(0,rand(-.11,.11),0)*CFrame.new(rand(-.25,.25),-.9,0)
		stone.Color=Color3.fromRGB(164,158,150)
		stone.Material=Enum.Material.Limestone
		stone.Anchored=true
		stone.Parent=village
	end
end
-- Placa do mercado com símbolos de comida.
local sign=hub.Decor.Signboard.Mesh
local gui=Instance.new("SurfaceGui")
gui.Face=Enum.NormalId.Front
gui.SizingMode=Enum.SurfaceGuiSizingMode.PixelsPerStud
gui.PixelsPerStud=54
gui.LightInfluence=.2
gui.MaxDistance=65
gui.Parent=sign
local text=Instance.new("TextLabel")
text.Text=utf8.char(0x1F34E).."  "..utf8.char(0x1F955)
text.TextScaled=true
text.Size=UDim2.fromScale(.66,.39)
text.Position=UDim2.fromScale(.17,.17)
text.BackgroundTransparency=1
text.Font=Enum.Font.FredokaOne
text.Parent=gui
local npc=workspace.World.Hub.NPCs
local stall=npc.MarketStall
local vendor=npc.Mercadora
stall:ScaleTo(stall:GetScale()*7.25/stall:GetExtentsSize().Y)
local cf,size=stall:GetBoundingBox()
stall:PivotTo(stall:GetPivot()+Vector3.new(66-cf.X,.14+size.Y*.5-cf.Y,-2993.25-cf.Z))
local pos=vendor:GetPivot().Position
vendor:PivotTo(vendor:GetPivot()+Vector3.new(61-pos.X,.19,-3001-pos.Z))
w:SetAttribute("PathsV2",true)
if token then history:FinishRecording(token,Enum.FinishRecordingOperation.Commit) end
return moved