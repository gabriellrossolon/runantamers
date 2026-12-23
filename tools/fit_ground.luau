-- Studio Edit, com o Play fechado. Coerência chão × vegetação (dono, 22/12/2026: "tudo tem que fazer sentido").
--  • Árvore em pedra/ardósia/calcário, chão suave → bolsão de solo em volta da raiz (só o MATERIAL do
--    terreno muda; a altura não, então nada afunda nem flutua). O solo copia o chão vizinho.
--  • Árvore em penhasco ou dentro d'água → sai.
--  • Planta/arbusto/capim/toco em pedra → sai. Na água só fica taboa (cattail). Tronco caído pode ficar.
-- O que sai vai para ServerStorage.Archive.GroundFit (dá para devolver).
assert(not game:GetService("RunService"):IsRunning(), "Feche o Play antes de rodar")
local V = Vector3.new
local M = Enum.Material
local T = workspace.Terrain
local w = workspace.World
local archive = game.ServerStorage.Archive
local bin = archive:FindFirstChild("GroundFit") or Instance.new("Folder")
bin.Name = "GroundFit"
bin.Parent = archive

local ROCKY = { [M.Rock] = true, [M.Slate] = true, [M.Limestone] = true, [M.Basalt] = true }
local SOIL = { [M.Grass] = true, [M.LeafyGrass] = true, [M.Ground] = true, [M.Mud] = true }
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include
params.FilterDescendantsInstances = { T }
local function hit(x, z, top)
	return workspace:Raycast(V(x, top, z), V(0, -(top+60), 0), params)
end

local function kind(name: string): string?
	local n = name:lower()
	if n:find("cattail") then return "reed" end
	if n:find("tree") then return "tree" end
	if n:find("stump") then return "stump" end
	if n:find("log") then return "log" end
	if n:find("bush") or n:find("plant") or n:find("grass") or n:find("flower") then return "plant" end
	return nil
end

-- Solo mais comum num anel em volta (para o bolsão combinar com o chão ao redor).
local function nearbySoil(x, z, y)
	local count = {}
	for r = 8, 24, 8 do
		for i = 0, 11 do
			local a = i/12*math.pi*2
			local h = hit(x+math.cos(a)*r, z+math.sin(a)*r, y+60)
			if h and SOIL[h.Material] then count[h.Material] = (count[h.Material] or 0)+1 end
		end
	end
	local best, n = M.LeafyGrass, 0
	for mat, c in count do if c > n then best, n = mat, c end end
	return best
end

local function paint(x, y, z, radius, soil)
	local region = Region3.new(V(x-radius-4, y-12, z-radius-4), V(x+radius+4, y+6, z+radius+4)):ExpandToGrid(4)
	local mats, occ = T:ReadVoxels(region, 4)
	local corner = region.CFrame.Position-region.Size/2
	local changed = false
	for i = 1, #mats do
		for j = 1, #mats[i] do
			for k = 1, #mats[i][j] do
				if occ[i][j][k] > 0 and ROCKY[mats[i][j][k]] then
					local cx, cz = corner.X+(i-.5)*4, corner.Z+(k-.5)*4
					local d = math.sqrt((cx-x)^2+(cz-z)^2)
					if d < radius+math.noise(cx/9, cz/9, 3.1)*2.5 then
						mats[i][j][k] = soil
						changed = true
					end
				end
			end
		end
	end
	if changed then T:WriteVoxels(region, 4, mats, occ) end
	return changed
end

local tally = { patched = 0, treeRemoved = 0, plantRemoved = 0, stumpRemoved = 0 }
local todo = {}
for _, root in { w.Wildlands, w.Biomes.Forest.Landscape, w.Biomes.Forest.Decor.Understory } do
	for _, m in root:GetDescendants() do
		if m:IsA("Model") and m.Parent and m.Parent:IsA("Folder") then
			local k = kind(m.Name)
			if k then table.insert(todo, { m, k }) end
		end
	end
end
for n, item in todo do
	local m, k = item[1], item[2]
	local box, size = m:GetBoundingBox()
	local pos = m:GetPivot().Position
	local h = hit(pos.X, pos.Z, pos.Y+6)
	local mat = h and h.Material
	local remove = false
	if mat == M.Water then
		remove = k ~= "reed" and k ~= "log"
	elseif mat and ROCKY[mat] then
		if k == "tree" then
			-- Inclinação no pé da árvore.
			local steep = false
			for i = 0, 3 do
				local a = i*math.pi/2
				local s = hit(pos.X+math.cos(a)*4, pos.Z+math.sin(a)*4, pos.Y+20)
				if not s or s.Normal.Y < .72 then steep = true end
			end
			if steep or h.Normal.Y < .72 then
				remove = true
			else
				local radius = math.clamp(math.min(size.X, size.Z)*.22, 5, 10)
				if paint(pos.X, h.Position.Y, pos.Z, radius, nearbySoil(pos.X, pos.Z, h.Position.Y)) then
					tally.patched += 1
				end
			end
		elseif k == "plant" or k == "stump" or k == "reed" then
			remove = true
		end
	end
	if remove then
		m:SetAttribute("FromPath", m.Parent:GetFullName())
		m.Parent = bin
		local key = if k == "tree" then "treeRemoved" elseif k == "stump" then "stumpRemoved" else "plantRemoved"
		tally[key] += 1
	end
	if n % 60 == 0 then task.wait() end
end
return string.format("bolsões de solo=%d árvores removidas=%d plantas removidas=%d tocos removidos=%d (de %d)",
	tally.patched, tally.treeRemoved, tally.plantRemoved, tally.stumpRemoved, #todo)
