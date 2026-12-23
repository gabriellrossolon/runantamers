--!nocheck
-- Arena de treino (World.Hub.TrainingYard). Rodar em Edit (barra de comando ou execute_luau).
-- Reexecutar refaz a arena inteira. Postes de luz, fardos e placa saem de ServerStorage.Props
-- (ArenaLamp, HayBale, Sign: as peças do pátio antigo, em escala 1).
-- Escala: personagem ~6,6 studs. Portão com vão de 11 de largura e 11,7 de altura, cerca de 5,8, postes de 13.
local h = workspace.World.Hub
local old = h:FindFirstChild("TrainingYard")
local src = game.ServerStorage:FindFirstChild("Props")
local V, CF, rgb = Vector3.new, CFrame.new, Color3.fromRGB
local M = Enum.Material

local C = V(136, 0, -2912) -- centro (boneco)
local F = CF(C) * CFrame.Angles(0, math.rad(40.96), 0) -- -Z local = portão (sudoeste, onde chega a trilha)
local R = 34 -- raio da cerca
local FLOOR = 31.5 -- raio da areia
local GATE_HALF = 6.5

local WOOD, WOOD_DARK, PLANK = rgb(150, 98, 55), rgb(105, 66, 38), rgb(184, 122, 70)
local STONE, STONE_DARK = rgb(170, 160, 146), rgb(118, 112, 106)
local SAND, SAND_LIGHT = rgb(226, 196, 140), rgb(240, 216, 168)
local RED, CREAM, GOLD, RUNE = rgb(214, 72, 60), rgb(255, 240, 214), rgb(235, 175, 76), rgb(90, 220, 235)
local FLAGS = { RED, GOLD, rgb(65, 196, 179), rgb(179, 122, 235), CREAM }

local root = Instance.new("Model")
root.Name = "TrainingYard"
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
	if shape and shape ~= "Wedge" then p.Shape = shape end
	p.Name, p.Anchored, p.Size, p.CFrame = name, true, size, cf
	p.Color, p.Material = color, mat or M.SmoothPlastic
	p.CanCollide, p.CanTouch = solid == true, false
	p.CanQuery = solid == true
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.CastShadow = size.Y > 0.3
	p.Parent = parent
	return p
end
local function folder(name)
	local f = Instance.new("Model")
	f.Name, f.Parent = name, root
	return f
end
-- Ponto no anel, olhando para o centro. Ângulo 0 = portão; positivo = à direita de quem entra.
local function ring(angle, r, y)
	local w = F * CF(math.sin(angle) * r, 0, -math.cos(angle) * r)
	local g = y or ground(w.Position)
	return CFrame.lookAt(V(w.X, g, w.Z), V(C.X, g, C.Z))
end
local function disc(parent, name, cf, diam, thick, color, mat, solid)
	return part(parent, name, cf * CFrame.Angles(0, 0, math.pi / 2), V(thick, diam, diam), color, mat, solid, Enum.PartType.Cylinder)
end
local function faceDisc(parent, name, cf, diam, color, thick)
	return disc(parent, name, cf * CFrame.Angles(0, math.pi / 2, 0) * CFrame.Angles(0, 0, -math.pi / 2), diam, thick or 0.06, color, M.SmoothPlastic, false)
end
local function settle(m, cf)
	m:PivotTo(cf)
	local box, size = m:GetBoundingBox()
	m:PivotTo(m:GetPivot() + V(0, cf.Y - (box.Y - size.Y / 2), 0))
end

-- Piso (discos empilhados; topo de cada um anotado) -------------------------------------------
local floor = folder("Floor")
disc(floor, "Curb", CF(C.X, -0.3, C.Z), FLOOR * 2 + 3.4, 0.6, STONE_DARK, M.Slate, true) -- topo 0
disc(floor, "Border", CF(C.X, -0.27, C.Z), FLOOR * 2 + 2.2, 0.6, STONE, M.Cobblestone, true) -- 0,03
disc(floor, "Pad", CF(C.X, -0.14, C.Z), FLOOR * 2, 0.4, SAND, M.Sand, true) -- 0,06
disc(floor, "Lane", CF(C.X, -0.125, C.Z), 46, 0.4, SAND_LIGHT, M.Sand, true)
disc(floor, "Lane", CF(C.X, -0.11, C.Z), 44.6, 0.4, SAND, M.Sand, true)
disc(floor, "TargetRing", CF(C.X, -0.095, C.Z), 14, 0.4, RED, M.Slate, true)
disc(floor, "TargetCore", CF(C.X, -0.08, C.Z), 11.6, 0.4, CREAM, M.Slate, true)
disc(floor, "TargetRing", CF(C.X, -0.065, C.Z), 6, 0.4, RED, M.Slate, true)
for i = 0, 7 do
	local cf = ring(i * math.pi / 4 + math.pi / 8, 22, 0.06)
	part(floor, "Rune", cf * CFrame.Angles(0, math.rad(45), 0), V(1.6, 0.14, 1.6), RUNE, M.Neon, false).Transparency = 0.25
	part(floor, "RuneStone", cf * CF(0, -0.03, 0) * CFrame.Angles(0, math.rad(45), 0), V(2.4, 0.14, 2.4), STONE_DARK, M.Slate, false)
end
for i = 0, 3 do
	local cf = ring(0, FLOOR + 1 + i * 2.2, 0.02)
	part(floor, "Paving", cf * CF(0, -0.1, 0), V(GATE_HALF * 2 - 1, 0.24, 2), if i % 2 == 0 then STONE else STONE_DARK, M.Cobblestone, true)
end

-- Cerca (o nome "Fence" importa: WorldFx trata como obstáculo, nunca piso) ---------------------
local fence = folder("Fence")
local gateAngle = math.asin(GATE_HALF / R)
local posts = {}
for i = 0, 35 do
	local a = i * 2 * math.pi / 36
	if math.abs(math.atan2(math.sin(a), math.cos(a))) > gateAngle + 0.05 then
		table.insert(posts, a)
	end
end
local function rails(p1, p2)
	local mid = p1:Lerp(p2, 0.5)
	local len = (p2 - p1).Magnitude
	for _, y in { 1.7, 3.9 } do
		part(fence, "Rail", CFrame.lookAt(mid + V(0, y, 0), p2 + V(0, y, 0)), V(0.4, 0.55, len + 0.6), PLANK, M.WoodPlanks, true)
	end
	part(fence, "Board", CFrame.lookAt(mid + V(0, 2.8, 0), p2 + V(0, 2.8, 0)), V(0.2, 1.6, len - 1), WOOD_DARK, M.WoodPlanks, false)
end
for i, a in posts do
	local cf = ring(a, R)
	part(fence, "Post", cf * CF(0, 2.3, 0), V(1, 5.6, 1), WOOD, M.Wood, true)
	part(fence, "Cap", cf * CF(0, 5.25, 0), V(1.3, 0.3, 1.3), WOOD_DARK, M.Wood, false)
	part(fence, "Tip", cf * CF(0, 5.6, 0) * CFrame.Angles(0, math.rad(45), 0), V(0.8, 0.4, 0.8), RED, M.SmoothPlastic, false)
	local nextA = posts[i + 1] or (posts[1] + 2 * math.pi)
	if nextA - a < 0.3 then
		rails(cf.Position, ring(nextA, R).Position)
	end
end

-- Portão ----------------------------------------------------------------------------------------
local gate = Instance.new("Model")
gate.Name = "Gate"
gate.Parent = fence
local g0 = ring(0, R + 0.5)
local gateCF = CFrame.lookAt(g0.Position, g0.Position - (V(C.X, g0.Y, C.Z) - g0.Position).Unit) -- frente = para fora
for _, s in { -1, 1 } do
	local base = gateCF * CF(s * (GATE_HALF + 1), 0, 0)
	part(gate, "Plinth", base * CF(0, 1, 0), V(3.2, 2, 3.2), STONE, M.Cobblestone, true)
	part(gate, "PlinthTop", base * CF(0, 2.1, 0), V(3.6, 0.3, 3.6), STONE_DARK, M.Slate, false)
	part(gate, "Pillar", base * CF(0, 8.6, 0), V(2, 13, 2), WOOD, M.Wood, true)
	part(gate, "Band", base * CF(0, 5, 0), V(2.25, 0.4, 2.25), WOOD_DARK, M.Wood, false)
	part(gate, "Band", base * CF(0, 12.4, 0), V(2.25, 0.4, 2.25), WOOD_DARK, M.Wood, false)
	part(gate, "Crown", base * CF(0, 15.55, 0) * CFrame.Angles(0, math.rad(45), 0), V(1.6, 0.9, 1.6), RED, M.SmoothPlastic, false)
	local ban = base * CF(0, 9, -1.15)
	part(gate, "Banner", ban, V(1.7, 4.6, 0.15), RED, M.Fabric, false)
	part(gate, "BannerTip", ban * CF(0, -2.3, 0) * CFrame.Angles(0, 0, math.rad(45)), V(1.2, 1.2, 0.14), RED, M.Fabric, false)
	faceDisc(gate, "Emblem", ban * CF(0, 0.6, -0.1), 1.1, GOLD)
	local lan = gateCF * CF(s * (GATE_HALF - 0.6), 11.2, -0.2)
	part(gate, "Hook", lan * CF(0, 0.9, 0), V(0.15, 1, 0.15), WOOD_DARK, M.Metal, false)
	local glass = part(gate, "Lantern", lan, V(0.9, 1.1, 0.9), rgb(255, 214, 140), M.Neon, false)
	glass.Transparency = 0.15
	part(gate, "LanternCap", lan * CF(0, 0.65, 0), V(1.1, 0.25, 1.1), WOOD_DARK, M.Metal, false)
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness, light.Shadows = rgb(255, 200, 130), 14, 1.4, false
	light.Parent = glass
end
part(gate, "Beam", gateCF * CF(0, 14.4, 0), V(GATE_HALF * 2 + 5.6, 1.5, 1.7), WOOD_DARK, M.Wood, true)
part(gate, "BeamTop", gateCF * CF(0, 15.3, 0), V(GATE_HALF * 2 + 6.4, 0.35, 2.1), WOOD, M.WoodPlanks, false)
part(gate, "Lintel", gateCF * CF(0, 12.1, 0), V(GATE_HALF * 2 + 1, 0.8, 1.2), WOOD, M.Wood, false)
local board = gateCF * CF(0, 13.3, -0.95)
part(gate, "Sign", board, V(5.6, 2.6, 0.35), PLANK, M.WoodPlanks, false)
part(gate, "SignRim", board * CF(0, 0, 0.05), V(6.1, 3.1, 0.3), WOOD_DARK, M.Wood, false)
for i, r_ in { { 2.1, RED }, { 1.4, CREAM }, { 0.7, RED } } do
	faceDisc(gate, "Target", board * CF(0, 0, -0.18 - i * 0.03), r_[1], r_[2])
end

-- Bandeirolas -------------------------------------------------------------------------------------
local bunting = folder("Bunting")
local function flags(a, b, sag)
	local n = math.max(4, math.floor((b - a).Magnitude / 1.6))
	local prev = a
	local dir = (b - a).Unit
	for i = 1, n do
		local t = i / n
		local p = a:Lerp(b, t) - V(0, math.sin(t * math.pi) * sag, 0)
		local mid = prev:Lerp(p, 0.5)
		part(bunting, "Cord", CFrame.lookAt(mid, p), V(0.08, 0.08, (p - prev).Magnitude), CREAM, M.SmoothPlastic, false)
		if i < n then
			local cf = CFrame.lookAt(p, p + dir) * CF(0, -0.5, 0)
			part(bunting, "Flag", cf * CFrame.Angles(0, math.pi / 2, 0) * CFrame.Angles(math.pi, 0, 0), V(0.06, 1, 0.8), FLAGS[(i % #FLAGS) + 1], M.Fabric, false, "Wedge")
		end
		prev = p
	end
end

-- Postes de luz (o modelo do pátio original, 30% maior) -------------------------------------------
local lamps = folder("Lamps")
local lampSrc = src and src:FindFirstChild("ArenaLamp")
local lampTops = {}
for _, a in { -0.7, 0.7, -2.45, 2.45, math.pi + 0.4, math.pi - 0.4 } do
	if lampSrc then
		local m = lampSrc:Clone()
		m:ScaleTo(m:GetScale() * 1.3)
		settle(m, ring(a, R + 2.4))
		m.Parent = lamps
		local box, size = m:GetBoundingBox()
		table.insert(lampTops, box.Position + V(0, size.Y / 2 - 1.2, 0))
		local glow = Instance.new("PointLight")
		glow.Color, glow.Range, glow.Brightness = rgb(255, 205, 140), 22, 1.2
		glow.Parent = m:FindFirstChildWhichIsA("BasePart", true)
	end
end
local gTop = { (gateCF * CF(-GATE_HALF - 1, 15, 0)).Position, (gateCF * CF(GATE_HALF + 1, 15, 0)).Position }
if #lampTops == 6 then
	flags(gTop[1], lampTops[1], 1.6)
	flags(gTop[2], lampTops[2], 1.6)
	flags(lampTops[1], lampTops[3], 2.2)
	flags(lampTops[2], lampTops[4], 2.2)
	flags(lampTops[3], lampTops[5], 2.4)
	flags(lampTops[4], lampTops[6], 2.4)
	flags(lampTops[5], lampTops[6], 2.6)
end

-- Pilares rúnicos (direita e fundo) ----------------------------------------------------------------
local runes = folder("RunePillars")
for _, a in { math.pi / 2, math.pi } do
	local cf = ring(a, R + 3.2)
	part(runes, "Base", cf * CF(0, 0.6, 0), V(4, 1.2, 4), STONE_DARK, M.Slate, true)
	local p = part(runes, "Pillar", cf * CF(0, 4.6, 0), V(2.6, 7, 2.6), STONE, M.Cobblestone, true)
	part(runes, "Top", cf * CF(0, 8.4, 0), V(3.2, 0.6, 3.2), STONE_DARK, M.Slate, false)
	part(runes, "Gem", cf * CF(0, 9.8, 0) * CFrame.Angles(math.rad(45), 0, math.rad(45)), V(1.6, 1.6, 1.6), RUNE, M.Neon, false)
	part(runes, "Glyph", cf * CF(0, 5, -1.32), V(1, 2.2, 0.1), RUNE, M.Neon, false)
	part(runes, "GlyphBar", cf * CF(0, 5.4, -1.33), V(1.8, 0.3, 0.1), RUNE, M.Neon, false)
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness = RUNE, 12, 1
	light.Parent = p
end

-- Arquibancada no lado esquerdo (o fundo é morro): 3 degraus em arco e toldo listrado -------------
local stands = folder("Bleachers")
local STANDS_AT, STEP = -1.85, 0.18
for k = -1.5, 1.5 do
	local a = STANDS_AT + k * STEP
	for tier = 0, 2 do
		local r = R + 3.4 + tier * 2.4
		local cf = ring(a, r, 0)
		local top = 1.3 + tier * 1.3
		local width = 2 * r * math.tan(STEP / 2) + 0.4
		part(stands, "Riser", cf * CF(0, top / 2, 0), V(width, top, 2.4), WOOD_DARK, M.WoodPlanks, true)
		part(stands, "Seat", cf * CF(0, top + 0.12, -0.2), V(width, 0.24, 2.6), GOLD, M.Wood, true)
	end
	local back = ring(a, R + 3.4 + 3 * 2.4 - 0.9, 0)
	part(stands, "Back", back * CF(0, 5.9, 0), V(2 * (R + 11) * math.tan(STEP / 2), 3.2, 0.4), PLANK, M.WoodPlanks, true)
	local r = R + 7
	part(stands, "Awning", ring(a, r, 0) * CF(0, 10.2, 0) * CFrame.Angles(math.rad(-14), 0, 0),
		V(2 * r * math.tan(STEP / 2) + 0.2, 0.3, 9), if (k + 1.5) % 2 == 0 then RED else CREAM, M.Fabric, false)
end
for k = -2, 2 do
	part(stands, "Pole", ring(STANDS_AT + k * STEP, R + 10.6, 0) * CF(0, 5.6, 0), V(0.6, 11.2, 0.6), WOOD, M.Wood, false)
end

-- Adereços ---------------------------------------------------------------------------------------
local props = folder("Props")
local function target(cf)
	for _, s in { -1, 1 } do
		part(props, "Leg", cf * CF(s * 1.1, 2, 0.5) * CFrame.Angles(math.rad(-12), 0, s * math.rad(8)), V(0.4, 4.4, 0.4), WOOD, M.Wood, false)
	end
	part(props, "Leg", cf * CF(0, 2, 1.4) * CFrame.Angles(math.rad(28), 0, 0), V(0.4, 4.4, 0.4), WOOD, M.Wood, false)
	local face = cf * CF(0, 3.8, 0) * CFrame.Angles(math.rad(-10), 0, 0)
	for i, r_ in { { 3.4, RED }, { 2.6, CREAM }, { 1.8, RED }, { 1, CREAM }, { 0.45, RED } } do
		faceDisc(props, "Target", face * CF(0, 0, -0.1 - i * 0.04), r_[1], r_[2], 0.2)
	end
	part(props, "Arrow", face * CF(0.5, 0.3, -1) * CFrame.Angles(math.rad(10), math.rad(15), 0), V(0.12, 0.12, 2), WOOD_DARK, M.Wood, false)
end
local function barrel(cf)
	part(props, "Barrel", cf * CF(0, 1.4, 0) * CFrame.Angles(0, 0, math.pi / 2), V(2.8, 2.3, 2.3), PLANK, M.WoodPlanks, true, Enum.PartType.Cylinder)
	for _, y in { 0.5, 2.3 } do
		part(props, "Hoop", cf * CF(0, y, 0) * CFrame.Angles(0, 0, math.pi / 2), V(0.25, 2.45, 2.45), STONE_DARK, M.Metal, false, Enum.PartType.Cylinder)
	end
end
local function crate(cf, s)
	part(props, "Crate", cf * CF(0, s / 2, 0), V(s, s, s), PLANK, M.WoodPlanks, true)
	for _, z in { -1, 1 } do
		part(props, "Brace", cf * CF(0, s / 2, z * (s / 2 + 0.03)) * CFrame.Angles(0, 0, math.rad(45)), V(s * 1.25, 0.3, 0.1), WOOD_DARK, M.Wood, false)
	end
end
local function rack(cf)
	for _, s in { -1, 1 } do
		part(props, "RackPost", cf * CF(s * 2.4, 2, 0), V(0.5, 4, 0.5), WOOD, M.Wood, false)
	end
	part(props, "RackBar", cf * CF(0, 3.6, 0), V(5.6, 0.4, 0.5), WOOD_DARK, M.Wood, false)
	part(props, "RackFoot", cf * CF(0, 0.25, 0), V(5.6, 0.5, 1.4), WOOD_DARK, M.Wood, false)
	for i = -2, 2 do
		local tilt = CFrame.Angles(math.rad(-8), 0, math.rad(i * 3))
		if i % 2 == 0 then
			part(props, "Staff", cf * CF(i * 0.9, 2.1, -0.3) * tilt, V(0.25, 4, 0.25), PLANK, M.Wood, false)
			part(props, "StaffGem", cf * CF(i * 0.85, 4.2, -0.55) * CFrame.Angles(math.rad(45), 0, math.rad(45)), V(0.5, 0.5, 0.5), RUNE, M.Neon, false)
		else
			part(props, "Sword", cf * CF(i * 0.9, 1.9, -0.3) * tilt, V(0.45, 3.2, 0.12), CREAM, M.Wood, false)
			part(props, "Guard", cf * CF(i * 0.9, 1.2, -0.3) * tilt, V(1, 0.2, 0.25), WOOD_DARK, M.Wood, false)
		end
	end
end
target(ring(-0.95, R + 6) * CFrame.Angles(0, math.rad(25), 0))
target(ring(-1.12, R + 6.5) * CFrame.Angles(0, math.rad(5), 0))
rack(ring(0.95, R + 5.5))
barrel(ring(1.2, R + 4.2))
barrel(ring(1.27, R + 6.4))
crate(ring(1.12, R + 7.2) * CFrame.Angles(0, 0.4, 0), 2.6)
crate(ring(1.12, R + 7.2) * CF(0, 2.6, 0) * CFrame.Angles(0, 0.9, 0), 1.9)
local haySrc = src and src:FindFirstChild("HayBale")
if haySrc then
	for _, a in { 2.25, -2.25 } do
		local base = ring(a, R - 2.6, 0.06)
		for _, cf in { base * CF(-1.7, 0, 0), base * CF(1.7, 0, 0), base * CF(0, 2.24, 0) * CFrame.Angles(0, 0.15, 0) } do
			local m = haySrc:Clone()
			settle(m, cf)
			m.Parent = props
		end
	end
end
barrel(ring(2.6, R - 2.4, 0.06))
crate(ring(-2.6, R - 2.4, 0.06) * CFrame.Angles(0, 0.3, 0), 2.4)
local signSrc = src and src:FindFirstChild("Sign")
if signSrc then
	local m = signSrc:Clone()
	m:ScaleTo(m:GetScale() * 1.35)
	local cf = gateCF * CF(GATE_HALF + 5.5, 0, -3) * CFrame.Angles(0, math.rad(-20), 0)
	settle(m, CF(cf.X, ground(cf.Position), cf.Z) * cf.Rotation)
	m.Parent = root
end

-- Marcador do boneco: topo na altura da areia (SpawnService monta o espantalho em cima) ----------
local spot = part(root, "DummySpot", F * CF(0, -0.04, 0), V(2, 0.2, 2), WOOD, M.SmoothPlastic, false)
spot.Transparency = 1

-- Árvores dentro da arena ou da arquibancada: empurra para fora ----------------------------------
local standsCenter = ring(STANDS_AT, R + 7, 0).Position
for _, t in h:GetDescendants() do
	if t:IsA("Model") and (t.Name == "TreePine" or t.Name == "TreeOak" or t.Name == "TreeMagic") then
		local p = t:GetPivot().Position
		local flat = V(p.X - C.X, 0, p.Z - C.Z)
		local nearStands = (V(p.X, 0, p.Z) - V(standsCenter.X, 0, standsCenter.Z)).Magnitude < 12
		if (flat.Magnitude < R + 4 or nearStands) and flat.Magnitude > 1 then
			local dest = C + flat.Unit * (if nearStands then R + 26 else R + 13)
			t:PivotTo(t:GetPivot() + V(dest.X - p.X, ground(dest) - ground(p), dest.Z - p.Z))
		end
	end
end

-- Troca --------------------------------------------------------------------------------------------
if old then
	old:Destroy()
end
root.Parent = h
return #root:GetDescendants()
