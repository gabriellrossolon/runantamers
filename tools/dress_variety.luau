-- Studio Edit, com o Play fechado. Camada de variedade da Floresta (dono, 22/12/2026):
-- pedras de vários tamanhos (seixo → gigante), cogumelos, flores, troncos e capim seco por zona.
-- Determinística e refeita do zero a cada execução (apaga Decor.Variety antes).
-- Nada enterrado nem flutuando: cada peça senta no ponto mais baixo do chão sob ela e é recusada
-- se o chão for inclinado demais para o tamanho dela.
assert(not game:GetService("RunService"):IsRunning(), "Feche o Play antes de rodar")
local V, CF, A = Vector3.new, CFrame.new, CFrame.Angles
local M = Enum.Material
local pi = math.pi
local w = workspace.World
local f = w.Biomes.Forest
local art = game.ServerStorage.ArtLibrary
local grove = art.RunanGrove
local nature = art.NaturePackLite.RF_Lite_Nature_Pack
local zones = require(game.ReplicatedStorage.Shared.Config.ForestZones:Clone())
local History = game:GetService("ChangeHistoryService")
local rng = Random.new(221226)
local function rand(a, b) return rng:NextNumber(a, b) end

local old = f.Decor:FindFirstChild("Variety")
if old then old:Destroy() end
local root = Instance.new("Folder")
root.Name = "Variety"
root:SetAttribute("Generated", "tools/dress_variety.luau")

-- Trilhas (mesmas fórmulas de build_forest/build_wildlands) ---------------------------------
local function distance(x, z, u, v) return math.sqrt((x-u)^2 + (z-v)^2) end
local function crossingX(z) return 12*math.sin(math.clamp((z-116)/108, 0, 1)*pi*1.6) end
local function innerRoute(x, z)
	local d = math.huge
	if z >= -15 and z < 106 then d = math.abs(x)-8 end
	if z >= 90 and z < 270 then
		local t = math.clamp((z-92)/173, 0, 1)
		local lobe = math.sin(pi*t)
		local west = -119*lobe-9*math.sin(4*pi*t)
		local east = 92*lobe+24*math.sin(2*pi*t)+12*math.sin(5*pi*t)
		d = math.min(d, math.abs(x-west)*.66-6, math.abs(x-east)*.7-7)
	end
	if z > 78 and z < 129 then d = math.min(d, math.abs(x)-8) end
	if z > 118 and z < 223 then d = math.min(d, math.abs(x-crossingX(z))-9) end
	if z >= 219 and z < 365 then d = math.min(d, math.abs(x+12*math.clamp((265-z)/41, 0, 1))-8) end
	local r = distance(x, z, 0, 144)
	if r > 98 and (z > 70 or r > 144) and (z < 144 or math.abs(x) > r*.36) then
		local a = math.atan2(z-144, x)+.077*math.sin((r-200)/76)
		d = math.min(d, math.abs(math.sin(a*4))*r/4-7)
	end
	return math.min(d, distance(x, z, 0, 96)-16)
end
local function outerRoad(x, z)
	local r = math.sqrt(x*x+(z-144)^2)
	local a = math.atan2(z-144, x)
	local loop = zones.loopRadius(a)
	local bend = a+.077*math.sin((r-200)/76)
	local spoke = math.abs(math.sin(bend*4))*r/4
	if z > 144 and math.abs(x) < r*.36 then spoke = math.huge end
	if z > 335 and z < zones.Arena.Z then spoke = math.min(spoke, math.abs(x)) end
	return math.min(math.abs(r-loop), if r < loop or (z > 335 and z < zones.Arena.Z and math.abs(x) < 65) then spoke else math.huge)-8
end
-- Trilha nova da entrada sul (portal → anel).
local south = { V(0,0,-470), V(-5,0,-432), V(4,0,-394), V(0,0,-350) }
local function segment(p, a, b)
	local ab = b-a
	local t = math.clamp((p-a):Dot(ab)/ab:Dot(ab), 0, 1)
	return (p-(a+ab*t)).Magnitude
end
local function pathGap(x, z)
	local r = math.sqrt(x*x+(z-144)^2)
	local d = if r <= 211 then innerRoute(x, z) else outerRoad(x, z)
	local p = V(x, 0, z)
	for i = 1, #south-1 do d = math.min(d, segment(p, south[i], south[i+1])-7) end
	return d
end

-- Ocupação: o que já existe no mapa (CanQuery=false nos modelos, então não dá para usar física).
local CELL = 16
local grid = {}
local function key(cx, cz) return cx*100003+cz end
local function reserve(x, z, r)
	for cx = math.floor((x-r)/CELL), math.floor((x+r)/CELL) do
		for cz = math.floor((z-r)/CELL), math.floor((z+r)/CELL) do
			local k = key(cx, cz)
			grid[k] = grid[k] or {}
			table.insert(grid[k], { x, z, r })
		end
	end
end
local function free(x, z, r)
	local list = grid[key(math.floor(x/CELL), math.floor(z/CELL))]
	if not list then return true end
	for _, o in list do
		if (x-o[1])^2+(z-o[2])^2 < (r+o[3])^2 then return false end
	end
	return true
end
local existing = 0
local function claim(inst)
	local ok, cf, size = pcall(function()
		if inst:IsA("Model") then return inst:GetBoundingBox() end
		return inst.CFrame, inst.Size
	end)
	if not ok or not cf then return end
	local foot = math.max(size.X, size.Z)/2
	if foot > 60 then return end -- piso/terreno grande: não é obstáculo
	-- Árvore alta: só o tronco ocupa o chão.
	local r = if size.Y > 12 then math.min(foot*.3, 4.5) else foot*.85
	reserve(cf.X, cf.Z, r)
	existing += 1
end
for _, scope in { w.Wildlands, f, w:FindFirstChild("Camp") } do
	if scope then
		for _, d in scope:GetDescendants() do
			if d:IsA("Model") and d.Parent and d.Parent:IsA("Folder") then
				claim(d)
			elseif d:IsA("BasePart") and d.Parent and d.Parent:IsA("Folder") and d.Transparency < 1 then
				claim(d)
			end
		end
	end
end
-- Praça do portal, arena da Coroa e placas: livres.
reserve(zones.Entrance.X, zones.Entrance.Z, 46)
reserve(zones.Arena.X, zones.Arena.Z, 70)

-- Chão ------------------------------------------------------------------------------------
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include
params.FilterDescendantsInstances = { workspace.Terrain }
local BAD = { [M.Water] = true, [M.Cobblestone] = true, [M.Sandstone] = true }
local function ground(x, z)
	local hit = workspace:Raycast(V(x, 400, z), V(0, -600, 0), params)
	if not hit or BAD[hit.Material] then return nil end
	if hit.Material == M.Ground and math.sqrt(x*x+(z-144)^2) <= 211 then return nil end -- trilhas do miolo
	return hit.Position.Y, hit.Normal.Y, hit.Material
end
-- Onde cada coisa pode nascer (dono: "tudo tem que fazer sentido"). Pedra: só pedras.
local ROCKY = { [M.Rock] = true, [M.Slate] = true, [M.Limestone] = true, [M.Basalt] = true }
local function set(list) local t = {} for _, m in list do t[m] = true end return t end
local GREEN = set({ M.Grass, M.LeafyGrass })
local SOIL = set({ M.Grass, M.LeafyGrass, M.Ground, M.Mud })
local ANY = set({ M.Grass, M.LeafyGrass, M.Ground, M.Mud, M.Sand, M.Rock, M.Slate, M.Limestone, M.Basalt })

-- Catálogo ----------------------------------------------------------------------------------
-- h = altura final; tilt = inclina livre (pedras); solid = colide (só o que é grande).
local function proto(name)
	return grove:FindFirstChild(name) or art:FindFirstChild(name) or nature:FindFirstChild(name, true)
end
local KINDS = {
	pebbles = { on = ANY, names = { "Rocks" }, h = { .7, 1.4 }, n = { 1, 2 }, spread = 4, slope = .65, var = .6 },
	smallRock = { on = ANY, names = { "stone", "crag", "RF_Rock_Boulder_01", "RF_Rock_Boulder_02", "RF_Rock_Boulder_04" }, h = { 1.2, 2.6 }, n = { 1, 4 }, spread = 6, tilt = true, slope = .72 },
	rock = { on = ANY, names = { "stone", "crag", "RF_Rock_Boulder_01", "RF_Rock_Boulder_02", "RF_Rock_Boulder_04", "RF_Rock_Boulder_03" }, h = { 3, 5.5 }, n = { 1, 2 }, spread = 7, tilt = true, slope = .75, solid = 4.5 },
	bigRock = { on = ANY, names = { "crag", "stone", "RF_Rock_Boulder_01", "RF_Rock_Boulder_02", "RF_Rock_Boulder_04" }, h = { 8, 14 }, n = { 1, 1 }, spread = 0, slope = .62, var = .45, solid = 0, companions = "smallRock" },
	giantRock = { on = ANY, names = { "crag", "RF_Rock_Boulder_01", "RF_Rock_Boulder_02", "RF_Rock_Boulder_04", "stone" }, h = { 20, 34 }, n = { 1, 1 }, spread = 0, slope = .55, var = .5, solid = 0, companions = "rock" },
	hats = { on = SOIL, names = { "cap" }, h = { 1, 2.6 }, n = { 2, 6 }, spread = 4, slope = .72 }, -- cogumelinhos (o "hat" da biblioteca é um chapéu de palha)
	cap = { on = SOIL, names = { "cap" }, h = { 4, 8 }, n = { 1, 3 }, spread = 6, slope = .8, stem = true, companions = "hats" },
	giantCap = { on = SOIL, names = { "cap" }, h = { 14, 24 }, n = { 1, 1 }, spread = 0, slope = .85, stem = true, companions = "cap" },
	flowers = { on = GREEN, names = { "poppy", "floret" }, h = { 1.2, 2.3 }, n = { 3, 8 }, spread = 6, slope = .75 },
	shrub = { on = GREEN, names = { "bush", "BushFlower" }, h = { 2, 3.8 }, n = { 1, 3 }, spread = 5, slope = .75 },
	logs = { on = set({ M.Grass, M.LeafyGrass, M.Ground, M.Mud, M.Sand }), names = { "logwood" }, h = { 1.6, 2.8 }, n = { 1, 1 }, spread = 0, slope = .85, companions = "hats" },
	stumps = { on = SOIL, names = { "stump" }, h = { 1.4, 2.6 }, n = { 1, 1 }, spread = 0, slope = .8 },
	dryGrass = { on = set({ M.Grass, M.LeafyGrass, M.Ground, M.Sand }), names = { "RF_Grass_Dry_01", "RF_Grass_Short_01" }, h = { 1.2, 2.2 }, n = { 3, 7 }, spread = 5, slope = .7 },
	debris = { on = set({ M.Grass, M.LeafyGrass, M.Ground }), names = { "RF_Ground_Debris_01" }, h = { .3, .6 }, n = { 1, 1 }, spread = 0, slope = .7, var = 1.2 },
}
for id, k in KINDS do
	k.protos = {}
	for _, n in k.names do table.insert(k.protos, (assert(proto(n), id..": falta "..n))) end
end

-- Quantos grupos por 1000 studs² em cada zona (PROVISÓRIO; ajuste visual).
local MIX = {
	Bloom = { flowers = .9, shrub = .3, pebbles = .7, smallRock = .7, rock = .35, bigRock = .05, logs = .25, stumps = .2, hats = .25, debris = .4 },
	Fen = { hats = .9, cap = .2, logs = .5, stumps = .4, smallRock = .9, rock = .4, pebbles = .5, flowers = .4, shrub = .3, bigRock = .05 },
	Peaks = { smallRock = 1.4, rock = .9, bigRock = .3, giantRock = .05, pebbles = 1, dryGrass = .9, flowers = .5, shrub = .3 },
	Dew = { flowers = .8, shrub = .35, smallRock = .9, rock = .35, pebbles = .6, hats = .5, logs = .2, debris = .4 },
	Amber = { dryGrass = 1.1, flowers = .8, smallRock = .9, rock = .4, stumps = .5, logs = .4, debris = .8, bigRock = .05 },
	Moon = { hats = .9, cap = .35, smallRock = .8, rock = .35, flowers = .5, shrub = .4, logs = .2 },
	Falls = { smallRock = 1.2, rock = .7, bigRock = .2, giantRock = .03, pebbles = .9, flowers = .5, shrub = .4, logs = .3 },
	Caps = { hats = 1.1, cap = .55, giantCap = .07, smallRock = .7, rock = .35, logs = .4, stumps = .3, shrub = .3 },
	Gorge = { smallRock = 1.4, rock = 1, bigRock = .35, giantRock = .06, pebbles = 1, dryGrass = 1, stumps = .3, logs = .2 },
	Hollow = { hats = .9, cap = .35, logs = .6, stumps = .5, smallRock = 1, rock = .6, bigRock = .15, debris = .7 },
	Ruins = { smallRock = 1.2, rock = .8, bigRock = .25, giantRock = .04, pebbles = 1, flowers = .5, dryGrass = .6, shrub = .3 },
}

-- Peça ------------------------------------------------------------------------------------
local placed, refused = {}, { slope = 0, ground = 0, path = 0, busy = 0 }
local function seat(kind, k, x, z, parent)
	local h = rand(k.h[1], k.h[2])
	local foot0 = h*.6
	if pathGap(x, z) < foot0+2 then refused.path += 1 return nil end
	if not free(x, z, foot0) then refused.busy += 1 return nil end
	local m = k.protos[rng:NextInteger(1, #k.protos)]:Clone()
	local rot = A(0, rand(0, 2*pi), 0)
	if k.tilt then rot *= A(rand(-.25, .25), 0, rand(-.25, .25)) end
	m:PivotTo(CF(x, 0, z)*rot*m:GetPivot().Rotation)
	m:ScaleTo(m:GetScale()*h/m:GetExtentsSize().Y)
	local box, size = m:GetBoundingBox()
	local foot = math.max(size.X, size.Z)/2
	-- Chão sob o centro e as bordas: senta no mais baixo, recusa se o desnível deixar a peça no ar.
	local lo, hi, upMin = math.huge, -math.huge, 1
	for _, o in { V(0, 0, 0), V(.55, 0, 0), V(-.55, 0, 0), V(0, 0, .55), V(0, 0, -.55) } do
		local gy, up, mat = ground(box.X+o.X*size.X, box.Z+o.Z*size.Z)
		if not gy or not k.on[mat] then m:Destroy() refused.ground += 1 return nil end
		lo, hi, upMin = math.min(lo, gy), math.max(hi, gy), math.min(upMin, up)
	end
	if upMin < k.slope or (hi-lo) > math.max(.35, size.Y*(k.var or .3)) then m:Destroy() refused.slope += 1 return nil end
	if not free(box.X, box.Z, foot*.8) then m:Destroy() refused.busy += 1 return nil end
	-- Base no chão mais baixo sob a peça (nunca fica no ar); pedras assentam um pouco mais.
	local half = (math.abs(box.RightVector.Y)*size.X+math.abs(box.UpVector.Y)*size.Y+math.abs(box.LookVector.Y)*size.Z)/2
	local sink = if k.tilt or k.solid then size.Y*.1 else size.Y*.04
	m:PivotTo(m:GetPivot()+V(0, lo-(box.Y-half)-sink, 0))
	local solid = k.solid ~= nil and h >= k.solid
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored = true
			p.CanTouch = false
			p.CanCollide = solid and not k.stem
			p.CanQuery = solid
			p.CastShadow = size.Y >= 4 -- sombra só no que pesa na cena (mapa de sombras mais leve)
		end
	end
	if k.stem and h >= 10 then
		local c = Instance.new("Part")
		c.Name = "Stem"
		c.Shape = Enum.PartType.Cylinder
		c.Anchored, c.Transparency, c.CanTouch = true, 1, false
		c.Size = V(h*.7, h*.16, h*.16)
		c.CFrame = CF(box.X, lo+h*.35, box.Z)*A(0, 0, pi/2)
		c.Parent = m
	end
	m:SetAttribute("Kind", kind)
	m.Parent = parent
	reserve(box.X, box.Z, if size.Y > 10 then foot*.75 else foot*.7)
	table.insert(placed, m)
	return m, foot
end
local function group(kind, x, z, parent, depth)
	local k = KINDS[kind]
	local n = rng:NextInteger(k.n[1], k.n[2])
	local first, foot
	for i = 1, n do
		local a, d = rand(0, 2*pi), if i == 1 then 0 else rand(1, k.spread)
		local m, f2 = seat(kind, k, x+math.cos(a)*d, z+math.sin(a)*d, parent)
		if i == 1 then
			if not m then return 0 end
			first, foot = m, f2
		end
	end
	if k.companions and depth < 1 and first then
		for _ = 1, rng:NextInteger(1, 3) do
			local a = rand(0, 2*pi)
			local d = foot+rand(1.5, 5)
			group(k.companions, x+math.cos(a)*d, z+math.sin(a)*d, parent, depth+1)
		end
	end
	return n
end

-- Por zona -----------------------------------------------------------------------------------
local tally = {}
local recording = History:TryBeginRecording("ForestVariety")
local cells = {}
for x = -760, 760, 16 do
	for z = -620, 910, 16 do
		local zone = zones.at(V(x, 0, z))
		if zone and MIX[zone] then
			cells[zone] = cells[zone] or {}
			table.insert(cells[zone], V(x, 0, z))
		end
	end
end
local order = {}
for zone in MIX do table.insert(order, zone) end
table.sort(order)
for _, zone in order do
	local parent = Instance.new("Folder")
	parent.Name = zone
	parent.Parent = root
	local area = #cells[zone]*256/1000
	-- Grandes primeiro para as pequenas se acomodarem em volta.
	local kinds = {}
	for kind, rate in MIX[zone] do table.insert(kinds, { kind, rate }) end
	table.sort(kinds, function(a, b) return KINDS[a[1]].h[2] > KINDS[b[1]].h[2] end)
	for _, pair in kinds do
		local want = math.floor(area*pair[2]+rand(0, 1))
		local done, tries = 0, 0
		while done < want and tries < want*12 do
			tries += 1
			local c = cells[zone][rng:NextInteger(1, #cells[zone])]
			local x, z = c.X+rand(-8, 8), c.Z+rand(-8, 8)
			if zones.at(V(x, 0, z)) == zone and group(pair[1], x, z, parent, 0) > 0 then
				done += 1
			end
			if tries % 150 == 0 then task.wait() end
		end
		tally[zone.."."..pair[1]] = done.."/"..want
	end
	-- Chão de pedra recebe pedras a mais (é onde elas fazem sentido).
	local rocky = {}
	for _, c in cells[zone] do
		local _, _, mat = ground(c.X, c.Z)
		if mat and ROCKY[mat] then table.insert(rocky, c) end
	end
	local rockArea = #rocky*256/1000
	for _, pair in { { "bigRock", .12 }, { "rock", .6 }, { "smallRock", 1 }, { "pebbles", .8 } } do
		local want = math.floor(rockArea*pair[2]+rand(0, 1))
		local done, tries = 0, 0
		while done < want and tries < want*10 do
			tries += 1
			local c = rocky[rng:NextInteger(1, #rocky)]
			if group(pair[1], c.X+rand(-8, 8), c.Z+rand(-8, 8), parent, 0) > 0 then done += 1 end
			if tries % 150 == 0 then task.wait() end
		end
		tally[zone..".pedra."..pair[1]] = done.."/"..want
	end
end
root.Parent = f.Decor
if recording then History:FinishRecording(recording, Enum.FinishRecordingOperation.Commit) end

local lines = { string.format("existentes=%d novas=%d recusas: caminho=%d ocupado=%d chão=%d inclinação=%d",
	existing, #placed, refused.path, refused.busy, refused.ground, refused.slope) }
local keys = {}
for k in tally do table.insert(keys, k) end
table.sort(keys)
for _, k in keys do table.insert(lines, k.."="..tally[k]) end
return table.concat(lines, "\n")
