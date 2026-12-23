--!nocheck
-- Incubatório Rúnico (Rework dos Ovos, 22/12/2026): pátio novo atrás do arco do Jardim dos Ovos
-- (World.Hub.Village.EggGarden, que vira o pátio de entrada). Rodar em Edit (execute_luau). Reexecutável:
-- refaz World.Hub.EggSanctum inteiro.
--   * 4 Incubadoras Rúnicas (Assets.Props.Incubator, Meshy) em arco, viradas para a entrada; tag
--     "Incubator", atributos Slot (1..4) e SeatY (altura do fundo do berço acima do pivô).
--   * O que estava no lugar (altar antigo, uma árvore, arbustos e pedras) vai para
--     ServerStorage.HubBackup_EggSanctum (nada é apagado).
-- Paleta igual à do pátio de entrada (ardósia azul, lilás, mármore e dourado). Personagem ~6,6 studs.
local CollectionService = game:GetService("CollectionService")
local hub = workspace.World.Hub
local V, CF, rgb = Vector3.new, CFrame.new, Color3.fromRGB
local M = Enum.Material

local C = V(-110, 0, -2982) -- centro do pátio
local R = 21 -- raio do piso
local ARCH = V(-80, 0, -2966) -- saída do arco do Jardim (lado oeste)
local SEAT = 3.27 / 8.6 -- fundo do berço / altura da incubadora (medido no modelo)

local NAVY, LILAC, MARBLE, GOLD = rgb(51, 67, 98), rgb(179, 122, 235), rgb(199, 188, 208), rgb(235, 175, 76)
local PURPLE, CREAM, CYAN, STONE = rgb(101, 90, 146), rgb(247, 223, 174), rgb(110, 225, 240), rgb(150, 146, 160)

local backup = game.ServerStorage:FindFirstChild("HubBackup_EggSanctum") or Instance.new("Folder")
backup.Name = "HubBackup_EggSanctum"
backup.Parent = game.ServerStorage

local old = hub:FindFirstChild("EggSanctum")
if old then
	old:Destroy()
end
-- Altar antigo (o ovo agora vai para as incubadoras).
local shrine = hub:FindFirstChild("Shrine")
if shrine then
	shrine.Parent = backup
end
-- Limpa o terreno do pátio: árvores, arbustos e pedras com a base dentro do piso vão para o backup.
for _, folder in { hub.Decor, hub.Gardens } do
	for _, m in folder:GetChildren() do
		if m:IsA("Model") or m:IsA("BasePart") then
			local cf = if m:IsA("Model") then m:GetBoundingBox() else m.CFrame
			local d = (V(cf.X, 0, cf.Z) - C).Magnitude
			local trunk = m.Name:match("^Tree") ~= nil
			if d < R + (if trunk then 4 else 2.5) then
				m.Parent = backup
			end
		end
	end
end

local root = Instance.new("Model")
root.Name = "EggSanctum"
root:SetAttribute("Built", true)

local ray = RaycastParams.new()
ray.FilterType = Enum.RaycastFilterType.Include
ray.FilterDescendantsInstances = { workspace.Terrain }
local function ground(p)
	local hit = workspace:Raycast(V(p.X, 60, p.Z), V(0, -120, 0), ray)
	return if hit then hit.Position.Y else 0
end
local function part(parent, name, cf, size, color, mat, solid, shape)
	local p = Instance.new(if shape == "Wedge" then "WedgePart" else "Part")
	if shape and shape ~= "Wedge" then
		p.Shape = shape
	end
	p.Name, p.Anchored, p.Size, p.CFrame = name, true, size, cf
	p.Color, p.Material = color, mat or M.SmoothPlastic
	p.CanCollide, p.CanTouch = solid == true, false
	p.CanQuery = solid == true
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.CastShadow = size.Y > 0.3
	p.Parent = parent
	return p
end
local function group(name, parent)
	local f = Instance.new("Model")
	f.Name, f.Parent = name, parent or root
	return f
end
-- Disco deitado: topo em y.
local function disc(parent, name, center, diam, top, thick, color, mat, solid)
	return part(parent, name, CF(center.X, top - thick / 2, center.Z) * CFrame.Angles(0, 0, math.pi / 2), V(thick, diam, diam), color, mat, solid, Enum.PartType.Cylinder)
end
local function settle(m, cf)
	m:PivotTo(cf)
	local box, size = m:GetBoundingBox()
	m:PivotTo(m:GetPivot() + V(0, cf.Y - (box.Y - size.Y / 2), 0))
end
local function polar(angle, r)
	return C + V(math.cos(angle) * r, 0, math.sin(angle) * r)
end

-- Direção da entrada (do centro para o arco).
local toArch = (ARCH - C) * V(1, 0, 1)
local ENTRY = math.atan2(toArch.Z, toArch.X)
local BACK = ENTRY + math.pi

-- Terreno firme embaixo (havia uma valeta): grama com a superfície em y=0, igual à da vila (a camada
-- de voxels [-4, 0] meio cheia). FillCylinder arredonda para cima e cobria o piso: por isso WriteVoxels.
do
	local T = workspace.Terrain
	local reach = R + 4
	local region = Region3.new(V(C.X - reach, -4, C.Z - reach), V(C.X + reach, 0, C.Z + reach)):ExpandToGrid(4)
	local mats, occ = T:ReadVoxels(region, 4)
	local origin = region.CFrame.Position - region.Size / 2
	for x = 1, #mats do
		for z = 1, #mats[x][1] do
			if (V(origin.X + (x - 0.5) * 4, 0, origin.Z + (z - 0.5) * 4) - C).Magnitude <= reach then
				for y = 1, #mats[x] do
					mats[x][y][z] = M.Grass
					occ[x][y][z] = 0.5
				end
			end
		end
	end
	T:WriteVoxels(region, 4, mats, occ)
end

-- Piso (discos empilhados, como o pátio de entrada) -------------------------------------------
local floor = group("Floor")
local Y0 = 0.32
disc(floor, "Base", C, R * 2 + 2, Y0, 2.2, NAVY, M.Slate, true)
disc(floor, "Trim", C, R * 2 - 0.6, Y0 + 0.06, 0.1, LILAC, M.SmoothPlastic, false)
disc(floor, "Pave", C, R * 2 - 2.4, Y0 + 0.11, 2.2, MARBLE, M.Marble, true)
disc(floor, "Ring", C, 30, Y0 + 0.16, 0.1, GOLD, M.SmoothPlastic, false)
disc(floor, "Inner", C, 29, Y0 + 0.19, 2.2, PURPLE, M.Slate, true)
disc(floor, "Core", C, 18, Y0 + 0.27, 2.2, CREAM, M.Marble, true)
local FLOOR_TOP = Y0 + 0.27
-- Círculo de runas no meio (onde o jogador fica de frente para as incubadoras).
local runes = part(floor, "RuneCircle", CF(C.X, FLOOR_TOP + 0.03, C.Z), V(17, 0.05, 17), CYAN, M.SmoothPlastic, false)
runes.Transparency = 1
local decal = Instance.new("Decal")
decal.Texture = "rbxassetid://126941874734351"
decal.Face = Enum.NormalId.Top
decal.Color3 = rgb(120, 200, 255)
decal.Transparency = 0.35
decal.Parent = runes

-- Caminho do arco até a entrada ------------------------------------------------------------------
local path = group("Path")
local entry = polar(ENTRY, R - 1)
local from = ARCH + V(-2, 0, 0)
local len = (entry - from).Magnitude
local mid = (entry + from) / 2
local pathCf = CFrame.lookAt(V(mid.X, 0, mid.Z), V(entry.X, 0, entry.Z))
part(path, "Edge", pathCf * CF(0, 0.22, 0), V(9.2, 0.4, len + 1), NAVY, M.Slate, true)
part(path, "Lane", pathCf * CF(0, 0.3, 0), V(7.6, 0.4, len + 1), MARBLE, M.Marble, true)
for i = -2, 2 do
	part(path, "Inlay", pathCf * CF(0, 0.51, i * (len / 5)), V(2.4, 0.05, 0.5), GOLD, M.SmoothPlastic, false)
end

-- Incubadoras --------------------------------------------------------------------------------------
local incubators = group("Incubators")
local template = game.ReplicatedStorage.Assets.Props.Incubator
local OFFSETS = { -1.1, -0.37, 0.37, 1.1 } -- rad a partir do fundo; da esquerda para a direita de quem entra
local RADIUS = 13
for slot, off in OFFSETS do
	local a = BACK - off
	local pos = polar(a, RADIUS)
	local face = CFrame.lookAt(V(pos.X, 0, pos.Z), V(C.X, 0, C.Z))
	local pad = group(`Pad_{slot}`, incubators)
	-- Plinto redondo de três degraus com aro dourado e runas.
	local top = FLOOR_TOP
	for i, spec in { { 7.6, 0.35, NAVY, M.Slate }, { 6.6, 0.3, MARBLE, M.Marble }, { 5.4, 0.3, PURPLE, M.Slate } } do
		top += spec[2]
		disc(pad, "Step" .. i, pos, spec[1], top, spec[2] + 0.4, spec[3], spec[4], true)
	end
	disc(pad, "GoldRim", pos, 5.7, top - 0.29, 0.06, GOLD, M.SmoothPlastic, false)
	local glyph = part(pad, "Glyph", CF(pos.X, top + 0.03, pos.Z), V(5, 0.05, 5), CYAN, M.SmoothPlastic, false)
	glyph.Transparency = 1
	local g = Instance.new("Decal")
	g.Texture = "rbxassetid://126941874734351"
	g.Face = Enum.NormalId.Top
	g.Color3 = rgb(140, 220, 255)
	g.Transparency = 0.45
	g.Parent = glyph
	local inc = template:Clone()
	inc.Name = `Incubator_{slot}`
	local body = inc.PrimaryPart
	body.CanCollide = true
	body.CanQuery = true
	settle(inc, face + V(0, top, 0))
	local _, size = inc:GetBoundingBox()
	inc:SetAttribute("Slot", slot)
	inc:SetAttribute("SeatY", size.Y * SEAT)
	CollectionService:AddTag(inc, "Incubator")
	inc.Parent = pad
	-- Número da incubadora gravado no degrau da frente (I, II, III, IV).
	local plate = part(pad, "Plate", face * CF(0, top - 0.5, -3.55) + V(0, 0, 0), V(1.8, 0.7, 0.2), NAVY, M.Slate, false)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.LightInfluence = 0
	sg.PixelsPerStud = 60
	sg.Parent = plate
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = GOLD
	label.Text = ({ "I", "II", "III", "IV" })[slot]
	label.Parent = sg
end

-- Pilares rúnicos com cristal flutuante: entre as incubadoras e nas pontas do arco ----------------
local pylons = group("Pylons")
local crystalAngles = { BACK - 1.55, BACK - 0.74, BACK, BACK + 0.74, BACK + 1.55 }
for i, a in crystalAngles do
	local p = polar(a, if i == 3 then 17.5 else 16.5)
	local base = FLOOR_TOP
	local h = if i == 3 then 6.5 else 4.6
	local m = group(`Pylon_{i}`, pylons)
	part(m, "Foot", CF(p.X, base + 0.4, p.Z), V(2.6, 0.8, 2.6), NAVY, M.Slate, true)
	part(m, "Shaft", CF(p.X, base + 0.8 + h / 2, p.Z), V(1.6, h, 1.6), MARBLE, M.Marble, true)
	part(m, "Band", CF(p.X, base + 0.8 + h * 0.62, p.Z), V(1.75, 0.3, 1.75), GOLD, M.SmoothPlastic, false)
	part(m, "Cap", CF(p.X, base + 0.95 + h, p.Z), V(2.2, 0.3, 2.2), NAVY, M.Slate, true)
	-- Cubo apoiado na ponta: lê como gema. O cliente faz flutuar e girar (EggController, tag FloatingCrystal).
	local crystal = part(m, "Crystal", CF(p.X, base + 2.6 + h, p.Z) * CFrame.Angles(math.rad(45), 0, math.rad(35.264)), V(1.25, 1.25, 1.25), CYAN, M.Neon, false)
	crystal.Transparency = 0.15
	crystal:SetAttribute("Float", true)
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness = rgb(120, 220, 255), 12, 0.9
	light.Parent = crystal
	CollectionService:AddTag(crystal, "FloatingCrystal")
end

-- Murinho em volta (fica aberto na entrada) com floreiras ----------------------------------------
local wall = group("Wall")
local SEGMENTS = 28
for i = 0, SEGMENTS - 1 do
	local a = (i + 0.5) / SEGMENTS * math.pi * 2
	local diff = math.abs(((a - ENTRY + math.pi) % (math.pi * 2)) - math.pi)
	if diff > 0.36 then
		local p = polar(a, R + 0.2)
		local seg = 2 * math.pi * (R + 0.2) / SEGMENTS
		local cf = CFrame.lookAt(V(p.X, 0, p.Z), V(C.X, 0, C.Z))
		part(wall, "Wall", cf + V(0, Y0 + 0.75, 0), V(seg + 0.15, 1.5, 1.3), NAVY, M.Slate, true)
		part(wall, "Coping", cf + V(0, Y0 + 1.6, 0), V(seg + 0.25, 0.25, 1.6), MARBLE, M.Marble, true)
	end
end
-- Pilares da entrada com globo de luz.
for _, side in { -1, 1 } do
	local a = ENTRY + side * 0.42
	local p = polar(a, R + 0.2)
	part(wall, "GatePost", CF(p.X, Y0 + 2.2, p.Z), V(2, 4.4, 2), MARBLE, M.Marble, true)
	part(wall, "GateCap", CF(p.X, Y0 + 4.55, p.Z), V(2.4, 0.3, 2.4), GOLD, M.SmoothPlastic, true)
	local orb = part(wall, "GateOrb", CF(p.X, Y0 + 5.3, p.Z), V(1.3, 1.3, 1.3), CYAN, M.Neon, false, Enum.PartType.Ball)
	orb.Transparency = 0.1
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness = rgb(150, 230, 255), 14, 1
	light.Parent = orb
end

-- Postes de luz (os mesmos da vila) e flores fora do muro ---------------------------------------
local decor = group("Decor")
local lampSrc = backup:FindFirstChild("Lamp") or hub.Decor:FindFirstChild("Lamp")
for _, off in { -2.1, 2.1, -1.15, 1.15 } do
	if lampSrc then
		local m = lampSrc:Clone()
		local p = polar(ENTRY + off, R - 2.2)
		settle(m, CFrame.lookAt(V(p.X, FLOOR_TOP, p.Z), V(C.X, FLOOR_TOP, C.Z)))
		m.Parent = decor
	end
end
local bushSrc = hub.Gardens:FindFirstChild("RF_Bush_Flowering_01")
local bush2 = hub.Gardens:FindFirstChild("RF_Bush_Flowering_02")
local plant = hub.Gardens:FindFirstChild("RF_Plant_BroadLeaf_01")
local n = 0
for i = 0, 19 do
	local a = (i + 0.5) / 20 * math.pi * 2
	local diff = math.abs(((a - ENTRY + math.pi) % (math.pi * 2)) - math.pi)
	local src = if i % 3 == 0 then plant elseif i % 2 == 0 then bushSrc else bush2
	if diff > 0.55 and src then
		local m = src:Clone()
		local p = polar(a, R + 2.4)
		settle(m, CF(p.X, ground(p), p.Z) * CFrame.Angles(0, a * 3, 0))
		m.Parent = decor
		n += 1
	end
end

root.Parent = hub
return string.format("EggSanctum ok: centro %s, entrada %.0f°, %d floreiras, backup %d itens", tostring(C), math.deg(ENTRY), n, #backup:GetChildren())
