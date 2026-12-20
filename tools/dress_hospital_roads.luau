-- Studio Edit. Re-run after building the hospital and painting the hub terrain.
local RESTORE = false
local hub = workspace.World.Hub
local h = hub.Hospital
local roads = hub.Roads
local art = game.ServerStorage.ArtLibrary.RunanGrove
local V, CF, rot = Vector3.new, CFrame.new, CFrame.Angles
local rgb = Color3.fromHex
local history = game:GetService("ChangeHistoryService")
local prefix = "InfirmaryBefore"
local name = "VilaDasErvas"
if not RESTORE then
	for _,key in {"clinic","herbs","bush"} do assert(art[key].PrimaryPart) end
	assert(h.Sign.Label.Text and h.HealPod3.Console)
end
history:SetWaypoint("Runan | Antes do hospital e vias")
for _,root in {h,roads} do
	local old = root:FindFirstChild(name)
	if old then
		assert(old:GetAttribute("RunanClinic"))
		old:Destroy()
	end
	for _,p in root:GetDescendants() do
		for attr,value in p:GetAttributes() do
			if attr:sub(1,#prefix)==prefix then
				local key = attr:sub(#prefix+1)
				p[key] = if key=="Material" then Enum.Material[value] else value
				p:SetAttribute(attr,nil)
			end
		end
	end
end
if RESTORE then
	history:SetWaypoint("Runan | Restaurar hospital e vias")
	return "Restored"
end

local function change(p,k,v)
	if p:GetAttribute(prefix..k)==nil then
		p:SetAttribute(prefix..k,if k=="Material" then p.Material.Name else p[k])
	end
	p[k]=v
end
local function folder(root)
	local f=Instance.new("Folder")
	f.Name=name
	f:SetAttribute("RunanClinic",true)
	f.Parent=root
	return f
end
local interior=folder(h)
local street=folder(roads)
local target=interior
local function add(p,id,size,cf)
	p.Name=id
	p.Size=size
	p.CFrame=cf
	p.Anchored=true
	p.CanCollide=false
	p.CanTouch=false
	p.CanQuery=false
	p.Parent=target
	return p
end
local function part(id,size,cf,color,material,shape)
	local p=Instance.new("Part")
	p.Color=rgb(color)
	p.Material=Enum.Material[material or "Wood"]
	if shape then p.Shape=Enum.PartType[shape] end
	return add(p,id,size,cf)
end
local function mesh(key,size,cf)
	local p=art[key].PrimaryPart:Clone()
	p:ClearAllChildren()
	p.Color=Color3.new(1,1,1)
	return add(p,key,size,cf)
end
local wood,dark,gold,cream="A45632","62362B","F6BC55","FFE3AB"
local jade,teal,slate="22887E","144C53","807073"
local function beam(a,b,w,d,c)
	local v=b-a
	part("Timber",V(v.Magnitude,w,d),CF((a+b)*.5)*rot(0,0,math.atan2(v.Y,v.X)),c)
end
local function disk(id,x,y,z,r,depth,color,mat)
	return part(id,V(depth,2*r,2*r),CF(x,y,z)*rot(0,math.pi/2,0),color,mat,"Cylinder")
end

local palette={
	Plinth={slate,"Cobblestone"},Floor={"E9CBA0","WoodPlanks"},Step={"D8BC97","Pavement"},
	FloorInlay={gold,"Metal"},BackWall={cream,"Plaster"},SideWall={cream,"Plaster"},
	WindowRim={wood,"Wood"},Window={"FFDE87","Neon"},Wainscot={wood,"WoodPlanks"},
	Column={wood,"Wood"},ColumnBase={dark,"Wood"},ColumnCap={dark,"Wood"},
	Ceiling={"D89A60","WoodPlanks"},Beam={dark,"Wood"},Fascia={wood,"Wood"},
	Bench={"CA7C43","Wood"},BenchLeg={dark,"Wood"},Roof={teal,"RoofShingles"},
	Ridge={gold,"Metal"},WallCross={jade,"Wood"},Base={teal,"Metal"},Cap={teal,"Metal"},
	BaseRim={gold,"Metal"},CapRim={gold,"Metal"},Pipe={"C68948","Metal"},
	Console={dark,"Wood"},ConsoleTop={gold,"Metal"},Screen={teal,"Metal"},
}
for _,p in h:GetDescendants() do
	if p:IsA("BasePart") then
		local a=palette[p.Name]
		if a then change(p,"Color",rgb(a[1])) change(p,"Material",Enum.Material[a[2]]) end
		if p.Name:match("^Emblem") then change(p,"Transparency",1) end
	elseif p:IsA("PointLight") and p.Parent.Name=="CeilingLamp" then
		change(p,"Color",rgb("FFDC99"))
	elseif p:IsA("PointLight") and p.Parent.Name=="Fluid" then
		change(p,"Range",8)
	end
end
-- The sign remains the original localized SurfaceGui.
change(h.Sign,"CFrame",CF(0,15.35,-2881))
change(h.Sign,"Size",V(19,2.65,.52))
change(h.Sign,"Color",rgb(teal))
change(h.Sign.Label.Text,"TextColor3",rgb("FFF3CB"))
for _,y in {13.96,16.74} do
	part("Frame",V(19.6,.22,.72),CF(0,y,-2881),gold,"Metal")
end
for _,s in {-1,1} do
	disk("Button",s*9.57,15.35,-2881,.73,.72,gold,"Metal")
	disk("Jewel",s*9.57,15.35,-2881.43,.44,.17,jade,"Glass")
end

-- Stepped tile courses over the old roof. A deep projecting half-timbered gable.
mesh("clinic",V(15,24,15),CF(-14,30.7,-2864))
for _,s in {-1,1} do
	local wedge=Instance.new("WedgePart")
	wedge.Color=rgb(cream)
	wedge.Material=Enum.Material.Plaster
	add(wedge,"Dormer",V(9,11,16),CF(8*s,22.8,-2876.92)*rot(0,-s*math.pi/2,0))
	for i=0,5 do
		local x=(i+.5)*4
		local y=24.65-x*.304
		part("Tiles",V(4.55,.54,38.7),CF(x*s,y,-2861.5)*rot(0,0,-s*.255),if i%2==0 then "226B76" else "287C81","RoofShingles")
	end
	for i=0,4 do
		local x=(i+.5)*3.6
		part("Tiles",V(4.83,.6,11.4),CF(s*x,28.82-x*.6875,-2876.4)*rot(0,0,-s*.542),if i%2==0 then jade else "329B8E","RoofShingles")
	end
	for _,z in {-2881,-2842} do
		beam(V(0,24.6,z),V(s*24.6,17.12,z),1.03,1.12,dark)
		beam(V(0,24.9,z-.58),V(s*24.6,17.42,z-.58),.25,.14,gold)
	end
	beam(V(0,28.74,-2882.1),V(s*18.4,16.1,-2882.1),1.2,1.14,wood)
	beam(V(0,29.14,-2882.72),V(s*18.4,16.5,-2882.72),.28,.2,gold)
	beam(V(3*s,17.3,-2881.66),V(10*s,21.1,-2881.66),.52,.4,wood)
	for _,x in {5,10,14} do
		local height=11-x*.6875
		part("Stud",V(.55,height,.51),CF(s*x,17.3+height/2,-2881.68),wood)
	end
	part("Eave",V(1.15,1.25,39.9),CF(s*23.7,16.9,-2861.5),dark)
	part("Gutter",V(1.25,.21,40),CF(s*23.7,17.36,-2861.5),gold,"Metal")
	for _,x in {7,19.5} do
		for _,y in {2.52,3,12.68,13.32,14} do
			part("Collar",V(.29,2.95,2.95),CF(x*s,y,-2876)*rot(0,0,math.pi/2),if y==3 or y==13.32 then teal else gold,"Metal","Cylinder")
		end
		for _,dir in {-1,1} do
			if x==19.5 and dir==1 then continue end
			beam(V(x*s,10.2,-2876),V((x+dir*4.3)*s,15,-2876),.94,1.4,dark)
		end
	end
	part("Gallery",V(11,1.2,1.35),CF(s*13.3,3.56,-2876),wood)
	for i=1,6 do
		part("Baluster",V(.46,2.2,.46),CF(s*(7.7+i*1.58),2.25,-2876)*rot(0,.78,0),dark)
	end
	mesh("herbs",V(10,3.7,3),CF(s*13.3,4.1,-2877.3))
	part("Chain",V(.19,2.7,.19),CF(s*13.3,13.67,-2878),dark)
	for _,y in {10.14,12.31} do
		part("LanternCap",V(.4,2,2),CF(s*13.3,y,-2878)*rot(0,0,math.pi/2),gold,"Metal","Cylinder")
	end
	part("Amber",V(1.37,2,1.37),CF(s*13.3,11.2,-2878)*rot(0,.79,0),"FFCE76","Neon")
	for _,z in {-2865,-2848} do
		part("Corner",V(2.3,14,1.19),CF(s*20.2,8,z),wood)
	end
	for _,x in {6,18} do
		part("Stud",V(.86,14,.85),CF(s*x,8,-2847.7),wood)
	end
	mesh("herbs",V(8,3.3,3),CF(s*21.6,5.1,-2856)*rot(0,-s*math.pi/2,0))
	part("Rafter",V(42,.65,1),CF(0,14.86,-2863.5+s*4.5),dark)
end
part("Crown",V(1.26,1.25,12),CF(0,28.85,-2876.6),gold,"Metal")
disk("Sun",0,22,-2881.42,4.49,1.1,dark)
disk("Filigree",0,22,-2881.93,4.16,.34,gold,"Metal")
disk("Seal",0,22,-2882.19,3.76,.26,teal)
for i=0,11 do
	local a=i*math.pi/6
	disk("Stud",3.28*math.cos(a),22+3.28*math.sin(a),-2882.36,.12,.14,gold)
end
for _,a in {0,math.pi/2} do
	part("Heal",V(1.65,5.15,.43),CF(0,22,-2882.5)*rot(0,0,a),"94FFD6","Neon")
end
part("Carpet",V(9.5,.045,17.75),CF(0,1.19,-2869),teal,"Fabric")
for _,s in {-1,1} do
	part("Braid",V(.16,.031,17.6),CF(s*4.3,1.223,-2869),gold)
end
for _,x in {-12,0,12} do
	for _,s in {-1,1} do
		part("PodRail",V(.28,8,.28),CF(x+s*2.99,6.5,-2853),gold,"Metal")
	end
end

-- Paths sit over the painted terrain. Heights keep the plaza, fountain and
-- stairs above the joins. No terrain mutation or additional collision bodies.
target=street
local sand,edge="BFA689","887062"
local function path(x1,z1,x2,z2,width,y,trim)
	local a,b=V(x1,0,z1),V(x2,0,z2)
	local cf=CFrame.lookAt((a+b)/2,b)
	local len=(a-b).Magnitude
	local function strip(id,x,w,top,color,mat)
		part(id,V(w,.45,len),cf*CF(x,top-.225,0),color,mat).CastShadow=false
	end
	strip("Paving",0,width,y,sand,"Pavement")
	for _,side in {-1,1} do
		strip("Border",side*(width/2+.38),.78,y+.022,edge,"Brick")
		if trim then
			strip("Inlay",side*(width/2-.32),.15,y+.009,"E3BD79","Sandstone")
			local n=math.max(1,math.floor(len/8))
			for i=1,n do
				part("Lozenge",V(.78,.095,.78),cf*CF(side*(width/2+.36),y+.009,len*((i-.5)/n-.5))*rot(0,.7854,0),gold,"Metal")
			end
		end
	end
end
local function circle(x,z,r,y)
	for i,entry in {{r,edge},{r-.7,"E3BD79"},{r-.94,sand}} do
		part("Roundel",V(.42,entry[1]*2,entry[1]*2),CF(x,y-.21+.012*i,z)*rot(0,0,math.pi/2),entry[2],"Pavement","Cylinder")
	end
end
path(0,-2959,0,-2935,13,.069,true)
path(0,-2912,0,-2882,13,.086,true)
circle(0,-2924,15.5,.079)
circle(0,-2886,9.55,.115)
path(0,-3041,0,-3061,13,.073,true)
path(41,-3000,58,-3000,13,.072,true)
path(-41,-3000,-56,-3000,13,.072,true)
path(-62,-3006,-61,-3021,9,.071,false)
path(-62,-2994,-60,-2985,9,.068,false)
path(-32,-2974,-46,-2968,9,.084,false)
path(63,-2993,65,-2960,8,.064,false)
path(65,-3005,65,-3027,9,.065,false)
path(64,-3000,73,-3000,10,.061,false)
for _,s in {-1,1} do
	path(s*26.7,-3031.8,s*39,-3046.5,11,.066,true)
	path(s*5,-2906,s*20.5,-2901,6.6,.04,false)
	path(s*10,-2923,s*33,-2930,6.8,.038,false)
	for _,z in {-2891,-2897,-2943,-2952} do
		local p=mesh("bush",V(3.6,2.28,3.3),CF(s*9,1,z)*rot(0,z,0))
		p:AddTag("RunanFlowers")
	end
end
-- Complete the worn junction beside the market and leave the training trail unpaved.
path(34,-2969,44,-2959,7,.062,false)
path(43,-2959,66,-2959,7,.055,false)
circle(65,-2959,6,.091)
circle(43,-2959,5,.094)
history:SetWaypoint("Runan | Casa de cura e calçamento")
return {hospital=#interior:GetChildren(),roads=#street:GetChildren()}
