--!nocheck
-- Monta a decoração dos santuários a partir de ServerStorage.ArtLibrary (rodar no Studio, modo Edit,
-- via barra de comando ou MCP). Idempotente: apaga e recria a pasta "Decor" de cada santuário.
-- Peças funcionais (Crystal, CollectPad, Field, Sign, OwnerSpawn, Floor) mantêm nome e posição; só o visual muda.
-- Frente do santuário = +Z (placa e entrada). Coordenadas locais relativas ao centro do Floor, chão em y=1.

local lib = game.ServerStorage.ArtLibrary
local Terrain = workspace.Terrain
local ENERGY = Color3.fromRGB(120, 220, 255)

local function place(folder, name, base, pos, yawDeg, scale, collide)
	local src = lib:FindFirstChild(name)
	local m = src:Clone()
	local mp = m.PrimaryPart
	if typeof(scale) == "Vector3" then
		mp.Size = Vector3.new(scale.X, scale.Y, scale.Z)
	elseif scale then
		mp.Size *= scale
	end
	mp.Anchored = true
	mp.CanCollide = collide == true
	mp.CanQuery = collide == true
	mp.CanTouch = false
	mp.CFrame = base * CFrame.new(pos) * CFrame.Angles(0, math.rad(yawDeg or 0), 0) * CFrame.new(0, mp.Size.Y / 2, 0)
	mp.PivotOffset = CFrame.new(0, -mp.Size.Y / 2, 0)
	m.Parent = folder
	return m, mp
end

local function light(part, offset, color, range, brightness)
	local a = Instance.new("Attachment")
	a.Position = offset
	a.Parent = part
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Shadows = false
	l.Parent = a
end

local function ring(folder, cf, diameter, thickness, color, material, transparency)
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Cylinder
	p.Size = Vector3.new(thickness, diameter, diameter)
	p.CFrame = cf * CFrame.Angles(0, 0, math.rad(90))
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Material = material
	p.Color = color
	p.Transparency = transparency or 0
	p.CastShadow = false
	p.Parent = folder
	return p
end

local function swapCrystal(s)
	local old = s:FindFirstChild("Crystal")
	if old and old:IsA("MeshPart") then
		return
	end
	local mesh = lib.Crystal.PrimaryPart:Clone()
	mesh.Name = "Crystal"
	mesh.TextureID = "" -- sem textura: a cor do nível (Config.Progression) pinta o cristal
	mesh.Material = Enum.Material.Glass
	mesh.Transparency = 0.12
	mesh.Reflectance = 0.15
	mesh.Size = old.Size
	mesh.CFrame = old.CFrame
	mesh.Color = old.Color
	mesh.Anchored = true
	mesh.CanCollide = false
	mesh.CastShadow = false
	for k, v in old:GetAttributes() do
		mesh:SetAttribute(k, v)
	end
	for _, c in old:GetChildren() do
		c.Parent = mesh
	end
	old:Destroy()
	mesh.Parent = s
end

local function build(s)
	local floor = s.Floor
	local base = CFrame.new(floor.Position.X, 1, floor.Position.Z)
	local old = s:FindFirstChild("Decor")
	if old then
		old:Destroy()
	end
	local d = Instance.new("Folder")
	d.Name = "Decor"
	d.Parent = s

	-- Peças funcionais: escondidas, mas preservadas para o código.
	for _, n in { "Pedestal", "SignPost", "Field" } do
		local p = s:FindFirstChild(n)
		if p then
			p.Transparency = 1
			p.CastShadow = false
		end
	end
	s.Pedestal.CanCollide = false
	s.Sign.Transparency = 1
	s.Sign.CastShadow = false
	if not s.Sign:GetAttribute("Raised") then -- texto na tábua do painel, não nos postes
		s.Sign.Size = Vector3.new(12.5, 3.6, 0.6)
		s.Sign.Position += Vector3.new(0, 1.9, 0)
		s.Sign:SetAttribute("Raised", true)
	end
	s.CollectPad.Transparency = 1
	swapCrystal(s)

	-- Horta: solo arado sob o Field + canteiros.
	local field = s.Field
	-- Superfície do Terrain = topo do bloco + 2 (voxels de 4); topo -1 deixa o chão em y=1.
	local fsize = Vector3.new(field.Size.X + 2, 12, field.Size.Z + 2)
	Terrain:FillBlock(CFrame.new(field.Position.X, 5, field.Position.Z), fsize, Enum.Material.Air)
	Terrain:FillBlock(CFrame.new(field.Position.X, -9, field.Position.Z), Vector3.new(fsize.X, 16, fsize.Z), Enum.Material.Mud)
	local fl = base:ToObjectSpace(field.CFrame).Position
	for i = -1, 1 do
		for j = 0, 1 do
			place(d, "GardenBed", base, Vector3.new(fl.X + i * 7.6, 0, fl.Z - 3.6 + j * 7.2), 0, Vector3.new(6, 1.4, 2.8), false)
		end
	end

	-- Altar + cristal.
	local cl = base:ToObjectSpace(s.Crystal.CFrame).Position
	place(d, "Altar", base, Vector3.new(cl.X, 0, cl.Z), 0, Vector3.new(11, 3, 11), true)
	ring(d, base * CFrame.new(cl.X, 0.12, cl.Z), 15, 0.2, ENERGY, Enum.Material.Neon, 0.55)

	-- Pad de coleta: círculo de runas.
	local pad = s.CollectPad
	local pl = base:ToObjectSpace(pad.CFrame).Position
	ring(d, base * CFrame.new(pl.X, 0.1, pl.Z), 9, 0.3, Color3.fromRGB(150, 140, 130), Enum.Material.Slate)
	ring(d, base * CFrame.new(pl.X, 0.2, pl.Z), 8.4, 0.3, ENERGY, Enum.Material.Neon, 0.2)
	ring(d, base * CFrame.new(pl.X, 0.3, pl.Z), 7.4, 0.3, Color3.fromRGB(110, 105, 100), Enum.Material.Slate)
	ring(d, base * CFrame.new(pl.X, 0.4, pl.Z), 3, 0.3, ENERGY, Enum.Material.Neon, 0.35)

	-- Construções nos fundos.
	place(d, "Cottage", base, Vector3.new(-19, 0, -20), 0, 1.15, true)
	place(d, "Stable", base, Vector3.new(19, 0, -20), 0, 1.35, true)

	-- Cerca com entrada na frente + arco.
	local seg = 6
	for x = -29 + seg / 2, 29 - seg / 2, seg do
		place(d, "Fence", base, Vector3.new(x, 0, -29), 0, Vector3.new(seg, 3, 0.8), true)
		if math.abs(x) > 7 then
			place(d, "Fence", base, Vector3.new(x, 0, 29), 0, Vector3.new(seg, 3, 0.8), true)
		end
	end
	for z = -29 + seg / 2, 29 - seg / 2, seg do
		place(d, "Fence", base, Vector3.new(-29, 0, z), 90, Vector3.new(seg, 3, 0.8), true)
		place(d, "Fence", base, Vector3.new(29, 0, z), 90, Vector3.new(seg, 3, 0.8), true)
	end
	place(d, "Arch", base, Vector3.new(0, 0, 29), 0, Vector3.new(15, 11, 4), false)

	-- Placa do dono (o texto continua na peça "Sign", agora invisível, à frente do painel).
	local sl = base:ToObjectSpace(s.Sign.CFrame).Position
	place(d, "Signboard", base, Vector3.new(sl.X, 0, sl.Z - 0.75), 0, Vector3.new(15.5, 8, 1.2), true)

	-- Lampiões.
	for _, p in { Vector3.new(-9, 0, 26), Vector3.new(9, 0, 26), Vector3.new(-8, 0, -6), Vector3.new(8, 0, -6) } do
		local _, mp = place(d, "Lamp", base, p, 0, 1, false)
		light(mp, Vector3.new(0, mp.Size.Y * 0.3, 0), Color3.fromRGB(255, 200, 120), 14, 1.2)
	end

	-- Vegetação.
	place(d, "TreeOak", base, Vector3.new(23, 0, 6), 20, 0.75, true)
	place(d, "TreeMagic", base, Vector3.new(-23, 0, -4), 0, 0.7, true)
	place(d, "TreePine", base, Vector3.new(24, 0, 22), 0, 0.6, true)
	local rng = Random.new(floor.Position.X * 7 + floor.Position.Z)
	for _, p in { Vector3.new(-26, 0, 26), Vector3.new(-6, 0, -26), Vector3.new(6, 0, -26), Vector3.new(26, 0, -6), Vector3.new(-26, 0, 2), Vector3.new(13, 0, 26), Vector3.new(-13, 0, 26) } do
		place(d, "BushFlower", base, p, rng:NextNumber(0, 360), rng:NextNumber(0.9, 1.3), false)
	end
	place(d, "Rocks", base, Vector3.new(14, 0, -10), 30, 0.6, false)
	place(d, "Rocks", base, Vector3.new(-12, 0, 2), 140, 0.45, false)
end

for _, s in workspace.World.Sanctuaries:GetChildren() do
	build(s)
	task.wait()
end
return "ok"
