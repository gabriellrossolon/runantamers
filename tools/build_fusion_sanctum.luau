-- Executar em Edit no Hub. Só substitui o santuário quando o novo conjunto está pronto.
local Hub = workspace.World.Hub
local V, CF = Vector3.new, CFrame.new
local rgb = Color3.fromRGB
local M = Enum.Material

local S = V(-112, 0, -2902) -- centro (chão do terreno em y≈0)
local EGG = V(-60, 0, -2966) -- centro do Jardim dos Ovos
local EGG_R = 22.5
local R = 21 -- raio da plataforma

local SLATE = rgb(64, 68, 109)
local STONE = rgb(184, 165, 141)
local MARBLE = rgb(247, 223, 174)
local GOLD = rgb(255, 183, 65)
local VIOLET = rgb(179, 122, 235)
local ARCANE = rgb(105, 55, 255) -- neon: tons claros estouram para branco/rosa
local CRYSTAL = rgb(150, 95, 255)
local RITUAL = "rbxassetid://126941874734351"
local RING = "rbxassetid://122432846606837"

local old = Hub:FindFirstChild("FusionSanctum")
local root = Instance.new("Model")
root.Name = "FusionSanctum"

local function P(parent: Instance, name: string, size: Vector3, cf: CFrame, mat: Enum.Material, color: Color3, props: { [string]: any }?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Material = mat
	p.Color = color
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.CanTouch = false
	if props then
		for k, v in props do
			(p :: any)[k] = v
		end
	end
	p.Parent = parent
	return p
end
local TURN = CFrame.Angles(0, 0, math.pi / 2)
local function disc(parent: Instance, name: string, d: number, h: number, top: number, at: Vector3, mat: Enum.Material, color: Color3, props: { [string]: any }?): Part
	local p = P(parent, name, V(h, d, d), CF(at.X, top - h / 2, at.Z) * TURN, mat, color, props)
	p.Shape = Enum.PartType.Cylinder
	return p
end
local function folder(name: string): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = root
	return f
end

-- Direções: "frente" = da plataforma para a entrada (lado do Jardim dos Ovos).
local toEgg = (EGG - S) * V(1, 0, 1)
local front = toEgg.Unit
local right = front:Cross(V(0, 1, 0))
local yawFront = math.atan2(-front.X, -front.Z)
local function at(angleDeg: number, radius: number): Vector3
	local a = math.rad(angleDeg)
	return S + (front * math.cos(a) + right * math.sin(a)) * radius
end

local stone=M.SmoothPlastic
local dark=rgb(49,39,85)
local lilac=rgb(153,130,202)
local ivory=rgb(254,231,177)
local light=rgb(255,179,42)
local base=CFrame.lookAt(S,S-front)
local decor={CanCollide=false,CanQuery=false,CastShadow=false}
local glow={CanCollide=false,CanQuery=false,CastShadow=false,Transparency=.38}
local floor=folder("Terrace")
local lines=folder("Channels")
local crown=folder("Crown")
local garden=folder("Garden")
local crystals=folder("Crystals")
local function tile(parent,name,cf,x,y,z,c)
	return P(parent,name,V(x,y,z),cf,stone,c,decor)
end
local function lamp(part,c)
	local l=Instance.new("PointLight")
	l.Color=c l.Range=9 l.Brightness=.65 l.Parent=part
end
disc(floor,"Step",42,.44,.44,S,M.Slate,SLATE)
disc(floor,"Lip",40.5,.18,.62,S,stone,GOLD)
disc(floor,"Paving",40,.24,.86,S,M.Marble,MARBLE)
disc(floor,"Mosaic",32,.07,.93,S,stone,SLATE)
disc(floor,"Inlay",31.4,.05,.98,S,stone,GOLD)
disc(floor,"Night",30.9,.05,1.03,S,stone,dark)
disc(floor,"Field",28,.035,1.065,S,stone,rgb(86,76,139))
for i=0,23 do
	local cf=base*CFrame.Angles(0,i*math.pi/12,0)
	tile(floor,"Sunray",cf*CF(0,1.06,14.65)*CFrame.Angles(0,math.pi/4,0),.66,.07,.66,if i%3==0 then GOLD else lilac)
end
local function pad(name,pos,d,top,main)
	local color=if main then GOLD else lilac
	disc(floor,"Base",d+1.2,.44,1.505,pos,stone,SLATE)
	disc(floor,"Foot",d+.7,.16,1.665,pos,stone,color)
	disc(floor,"Drum",d-.4,top-2.035,top-.37,pos,M.Marble,ivory)
	disc(floor,"Trim",d+.16,.19,top-.18,pos,stone,color)
	disc(root,name,d,.18,top,pos,stone,dark)
	local face=disc(lines,"Sigil",d-.5,.04,top+.04,pos,stone,dark,decor)
	local mark=Instance.new("Decal")
	mark.Texture=RITUAL mark.Color3=if main then ivory else rgb(215,170,255)
	mark.Face=Enum.NormalId.Right mark.Parent=face
	lamp(face,color)
end
pad("Altar",S,8.6,2.85,true)
local function plant(name,cf,h,parent)
	local template=if name=="Crystal" then Hub:FindFirstChild("EggGarden",true).Crystal else Hub:FindFirstChild(name,true)
	if not template or not template:IsA("Model") then return end
	local m=template:Clone()
	m:ScaleTo(m:GetScale()*h/m:GetExtentsSize().Y)
	m:PivotTo(cf)
	local box,size=m:GetBoundingBox()
	m:PivotTo(m:GetPivot()+V(0,cf.Y-box.Y+size.Y/2,0))
	for _,p in m:GetDescendants() do
		if p:IsA("BasePart") then
			p.CanCollide=false p.CanTouch=false p.CanQuery=false p.Anchored=true
			if name=="Crystal" then
				if p:IsA("MeshPart") then p.TextureID="" end
				p.Material=stone p.Color=rgb(166,98,246)
			end
		end
	end
	m.Parent=parent
	return m
end
for _,side in {-1,1} do
	local pos=(base*CF(side*10,0,2)).Position
	pad(if side==-1 then "PedestalA" else "PedestalB",pos,5.4,2.25,false)
	local dir=CFrame.lookAt(pos,S)
	tile(lines,"Link",dir*CF(0,1.09,-5.85),.8,.05,4.2,GOLD)
	P(lines,"Current",V(.48,.05,4.2),dir*CF(0,1.13,-5.85),M.Neon,ARCANE,glow)
	for j=1,2 do
		tile(lines,"Node",dir*CF(0,1.17,-4.5-j)*CFrame.Angles(0,math.pi/4,0),.78,.08,.78,ivory)
	end
	for j,deg in {54,80,107,134,154} do
		local loc=at(deg*side,17.6)
		plant("RF_Bush_Flowering_01",CF(loc+V(0,.86,0))*CFrame.Angles(0,j,0),if j==1 then 2.6 else 3.75,garden)
		plant("RF_Plant_BroadLeaf_01",CF(at((deg-8)*side,17)+V(0,.86,0)),2.2,garden)
	end
	for j,deg in {41,95,128} do
		local loc=at(deg*side,17.5)
		local h=if j==1 then 2 else j*2
		disc(crown,"Foot",3.4,.45,1.31,loc,stone,SLATE)
		disc(crown,"Pillar",2.6,h-1.31,h,loc,M.Marble,ivory)
		disc(crown,"Cup",3,.38,h+.38,loc,stone,GOLD)
		disc(crown,"Socket",2.6,.14,h+.52,loc,stone,dark)
		plant("Crystal",CF(loc+V(0,h+.95,0)),j+1.6,crystals)
	end
end
-- Astrolábio. O eixo local Z aponta para o caminho.
local wheel=base*CF(0,9.35,-14)
local sky=P(crown,"Sky",V(.45,15.3,15.3),wheel*CF(0,0,-.43)*CFrame.Angles(0,math.pi/2,0),stone,dark,decor)
sky.Shape=Enum.PartType.Cylinder
for i=0,15 do
	local cf=wheel*CFrame.Angles(0,0,math.pi*(i+.5)/8)
	local r=if i%2==0 then 6.35 else 5.45
	local s=if i%2==0 then .27 else .46
	tile(crown,"Spark",cf*CF(0,r,-.14)*CFrame.Angles(0,0,math.pi/4),s,s,.14,if i%2==0 then lilac else ivory)
end
for i=0,23 do
	local cf=wheel*CFrame.Angles(0,0,i*math.pi/12)
	tile(crown,"Orbit",cf*CF(0,8,0),2.31,1.32,1.6,SLATE)
	tile(crown,"Rim",cf*CF(0,8.57,.04),2.31,.24,1.75,GOLD)
	tile(crown,"Rim",cf*CF(0,7.44,.04),2.01,.24,1.75,GOLD)
	if i%3==0 then
		local gem=cf*CF(0,8,.9)*CFrame.Angles(0,0,math.pi/4)
		tile(crown,"Bezel",gem,1.34,1.34,.38,GOLD)
		P(crown,"Amethyst",V(.94,.94,.34),gem*CF(0,0,.18),M.Neon,ARCANE,glow)
	else
		tile(crown,"Star",cf*CF(0,8,.85)*CFrame.Angles(0,0,math.pi/4),.4,.4,.12,ivory)
	end
end
disc(crown,"Stand",6,.69,1.73,(base*CF(0,0,-14)).Position,stone,SLATE)
-- Estrela facetada, com oito pontas de dois comprimentos.
for i=0,7 do
	local cf=wheel*CFrame.Angles(0,0,math.pi*i/4)
	local length=if i%2==0 then 5.55 else 3.6
	for _,side in {-1,1} do
		local w=Instance.new("WedgePart")
		w.Anchored=true w.CanCollide=false w.CanQuery=false w.CanTouch=false
		w.Color=if side==1 then GOLD else ivory
		w.Material=stone
		w.Size=V(.65,1.42,length)
		w.CFrame=cf*CF(0,length/2,0)*CFrame.fromMatrix(V(),V(0,0,-side),V(side,0,0),V(0,-1,0))
		w.Parent=crown
	end
end
local jewel=wheel*CFrame.Angles(0,0,math.pi/4)
tile(crown,"Heart",jewel,2.65,2.65,1.12,dark)
lamp(P(crown,"HeartLight",V(2.15,2.15,.5),jewel*CF(0,0,.55),M.Neon,light,glow),GOLD)
for i=1,3 do
	local cf=base*CF(0,1.11,5.5+i*2.25)*CFrame.Angles(0,math.pi/4,0)
	tile(lines,"Step",cf,1.42,.1,1.42,GOLD)
	tile(lines,"Step",cf*CF(0,.07,0),.9,.1,.9,ivory)
end
-- 6. Caminho até o Jardim dos Ovos (mesmo estilo do jardim).
local path = folder("Path")
do
	local a = at(0, R - 0.5)
	local b = EGG + (S - EGG).Unit * (EGG_R - 1.5)
	local delta = (b - a) * V(1, 0, 1)
	local len = delta.Magnitude
	local mid = a + delta / 2
	local cf = CFrame.lookAt(V(mid.X, 0, mid.Z), V(b.X, 0, b.Z))
	P(path, "Curb", V(11.3, 2, len), cf * CF(0, -0.74, 0), M.Slate, SLATE)
	P(path, "Walk", V(10, 2, len), cf * CF(0, -0.69, 0), M.Cobblestone, STONE)
	for _, side in { -1, 1 } do
		P(path, "Trim", V(0.3, 0.1, len), cf * CF(side * 4.7, 0.36, 0), M.SmoothPlastic, VIOLET, { CanCollide = false })
	end
	-- Postes de luz dos dois lados (cópias do poste do jardim).
	local lamp = Hub:FindFirstChild("Lamp", true)
	if lamp and lamp:IsA("Model") then
		for i, f in { 0.3, 0.72 } do
			for _, side in { -1, 1 } do
				local p = a + delta * f
				local l = lamp:Clone()
				local lcf = CFrame.lookAt(V(p.X, 0, p.Z), V(p.X, 0, p.Z) + delta.Unit) * CF(side * 7.2, 0, 0)
				local bottom = l:GetBoundingBox().Position.Y - l:GetExtentsSize().Y / 2
				local pivot = l:GetPivot()
				l:PivotTo(CF(lcf.Position + V(0, pivot.Position.Y - bottom, 0)) * lcf.Rotation * CFrame.Angles(0, if side > 0 then math.pi else 0, 0))
				l.Name = `Lamp{i}{if side > 0 then "R" else "L"}`
				l.Parent = path
			end
		end
	end
end

root.Parent = Hub
root.ModelStreamingMode=Enum.ModelStreamingMode.Atomic
if old then old:Destroy() end
root.Parent=Hub
return #root:GetDescendants()
