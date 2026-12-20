--!strict
-- Ajusta as colisões do mapa (rodar em Edit, no Studio; pode rodar de novo, é idempotente).
-- Pedido do dono (19/12/2026): "muita coisa sem colisão ou só parcial, tipo as árvores".
--
-- Os construtores (build_forest, build_wildlands, build_village) desligam a colisão das malhas e
-- põem só um bloco fino no meio do tronco: as raízes e o tronco largo ficavam atravessáveis, e nas
-- Wildlands pedras, tocos, troncos caídos e penhascos não tinham colisão nenhuma.
--
-- 1. Árvores: mede o tronco de verdade (raios em 8 direções, da base até a altura do corpo) e cria
--    um cilindro invisível ("RootHit", atributo AutoCollider) com o maior raio medido. A copa
--    continua sem colisão (câmera e pulo não esbarram nas folhas).
-- 2. Objetos sólidos (pedra, toco, tronco caído, penhasco, poste, cerca, cristal, rochas da rua dos
--    portais): liga a colisão da própria malha (atributo AutoSolid, para dar para desfazer).
-- Grama, arbustos, flores, plantas, taboas, musgo e efeitos continuam atravessáveis.
-- Depois de rodar build_forest/build_wildlands de novo, rode este script outra vez.

local World = workspace:WaitForChild("World")

local BODY = 6.6 -- mede o tronco até a altura do corpo do Domador
local TOP = 10 -- o colisor sobe até aqui: alto demais para subir ou pular em cima
local SAMPLES = { 0.2, 0.8, 1.5, 2.3, 3.2, 4.2, 5.4, BODY }
local FIT = 0.9 -- encolhe um pouco a medida (a colisão "Default" da malha é um pouco maior que o visual)
local MIN_GAIN = 0.35 -- só cria o colisor se ele passa do antigo por mais que isto
-- Um cilindro só por árvore (fatias em degrau viravam escada: o Domador subia nelas).
-- Raio = o maior medido até a altura do corpo: as raízes param os pés, que é o que se vê.

-- Malhas de tronco (só elas entram na medida; folhagem fica de fora).
local TRUNK_MODELS = { TreeOak = true, TreeMagic = true, TreePine = true, DeadTree = true }
local function isTrunk(p: BasePart): boolean
	if not p:IsA("MeshPart") then
		return false
	end
	if p.Name == "Trunk" then
		return true
	end
	local m = p.Parent
	return p.Name == "Mesh" and m ~= nil and TRUNK_MODELS[m.Name] == true
end

-- Peças que devem ser sólidas (nome da peça, ou nome do modelo sem o número final).
local SOLID_PARTS = { Rock = true, Wood = true, BrokenEnd = true, BrokenEnd_2 = true, CliffBody = true, CliffBody_2 = true }
local SOLID_MODELS = { Lamp = true, Fence = true, Crystal = true, Mesa = true, LavaRock = true, Obsidian = true, Cactus = true }

local function baseName(name: string): string
	return (name:gsub("_?%d+$", ""))
end

local stats = { trees = 0, slices = 0, solids = 0, skipped = 0 }

-- Limpa o que este script criou antes.
for _, d in World:GetDescendants() do
	if d:IsA("BasePart") and d:GetAttribute("AutoCollider") then
		d:Destroy()
	end
end

local function groundBelow(x: number, z: number, top: number, ignore: { Instance }): number?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	local hit = workspace:Raycast(Vector3.new(x, top, z), Vector3.new(0, -200, 0), params)
	return hit and hit.Position.Y
end

local function median(t: { number }): number
	table.sort(t)
	local n = #t
	if n == 0 then
		return 0
	end
	return if n % 2 == 1 then t[(n + 1) // 2] else (t[n // 2] + t[n // 2 + 1]) / 2
end

-- Raio do tronco na altura y, medido de fora para dentro.
local function radiusAt(params: RaycastParams, cx: number, cz: number, y: number): number
	local rs = {}
	for i = 0, 7 do
		local a = i * math.pi / 4
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local from = Vector3.new(cx, y, cz) + dir * 30
		local hit = workspace:Raycast(from, -dir * 30, params)
		if hit then
			table.insert(rs, (Vector3.new(hit.Position.X, 0, hit.Position.Z) - Vector3.new(cx, 0, cz)).Magnitude)
		end
	end
	if #rs < 5 then
		return 0 -- não é um anel em volta do centro (galho solto, tronco torto)
	end
	return median(rs)
end

local function fitTree(trunk: BasePart)
	local model = trunk.Parent :: Instance
	-- Centro: o colisor antigo (TrunkHit/Trunk invisível), senão o meio da malha.
	local old: BasePart? = nil
	for _, c in model:GetChildren() do
		if c:IsA("BasePart") and c ~= trunk and c.CanCollide and c.Transparency >= 0.99 then
			old = c
			break
		end
	end
	local center = if old then old.Position else trunk.Position
	local cx, cz = center.X, center.Z
	local ground = groundBelow(cx, cz, trunk.Position.Y + trunk.Size.Y / 2 + 2, { model })
	if not ground then
		stats.skipped += 1
		return
	end
	local oldHalf = if old then math.min(old.Size.X, old.Size.Z) / 2 else 0

	local wasQuery = trunk.CanQuery
	trunk.CanQuery = true
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { trunk }
	local made = 0
	local r = 0
	for _, h in SAMPLES do
		r = math.max(r, radiusAt(params, cx, cz, ground + h))
	end
	r *= FIT
	if r > oldHalf + MIN_GAIN then
		local p = Instance.new("Part")
		p.Name = "RootHit"
		p.Shape = Enum.PartType.Cylinder
		p.Size = Vector3.new(TOP, r * 2, r * 2)
		p.CFrame = CFrame.new(cx, ground + TOP / 2, cz) * CFrame.Angles(0, 0, math.pi / 2)
		p.Anchored = true
		p.CanCollide = true
		p.CanQuery = true
		p.CanTouch = false
		p.CastShadow = false
		p.Transparency = 1
		p.Material = Enum.Material.Wood
		p:SetAttribute("AutoCollider", true)
		p.Parent = model
		made = 1
	end
	trunk.CanQuery = wasQuery
	stats.trees += 1
	stats.slices += made
end

for _, d in World:GetDescendants() do
	if d:IsA("BasePart") and isTrunk(d) then
		fitTree(d)
	elseif d:IsA("BasePart") and not d.CanCollide and d.Transparency < 0.5 then
		local model = d.Parent
		local solid = SOLID_PARTS[d.Name] == true
			or (model ~= nil and model:IsA("Model") and SOLID_MODELS[baseName(model.Name)] == true and d.Size.Y > 1.5)
		if solid and d.Size.Magnitude > 2 then
			d.CanCollide = true
			d.CanQuery = true
			d:SetAttribute("AutoSolid", true)
			stats.solids += 1
		end
	end
end

print(`[fit_colliders] árvores {stats.trees}, colisores {stats.slices}, peças sólidas {stats.solids}, sem chão {stats.skipped}`)
return stats
