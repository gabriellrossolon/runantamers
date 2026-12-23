--!strict
-- Criaturas selvagens compartilhadas. Máquina de estados por spawn:
--   Available --reserve (batalha)--> Reserved --markCaptured/markRemoved--> (removido, ponto em cooldown)
--   Reserved --release--> Available (vida volta ao máximo)
--   Available --leave (fora do horário, Config.DayNight)--> Left (removido, vaga volta pela fila)
-- Vida (HP/MaxHP) e atordoamento (Stunned) ficam em atributos do modelo para todos verem.
-- Posição: o atributo Base (CFrame) é a posição oficial; o cliente anima até ela em MoveTime
-- segundos (investida ao ser provocado, caminhada de volta para casa ao ser liberado).
-- TamePrompt aparece só para o dono da luta durante o atordoamento.
-- Pontos: partes com tag "CreatureSpawnPoint" e atributo BiomeId.
-- Boneco de treino (Config.Dummy): um modelo só na vila (World.Hub.TrainingYard.DummySpot), com o
-- SpawnId "Dummy". Cada jogador luta com a sua cópia virtual ("Dummy_<UserId>", dummyFor): mesma
-- peça no mapa, mas vida e reserva próprias. Ela nunca escreve atributos no modelo compartilhado.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Formulas = require(Shared.Util.Formulas)
local WorldClock = require(Shared.Util.WorldClock)
local Signal = require(Shared.Util.Signal)
local Log = require(Shared.Util.Log)
local CreatureFactory = require(script.Parent.Parent.Lib.CreatureFactory)
local DummyFactory = require(script.Parent.Parent.Lib.DummyFactory)

local log = Log.new("SpawnService")

export type SpawnState = "Available" | "Reserved" | "Captured" | "Left"

-- Transições permitidas (ARCHITECTURE.md §3). Toda mudança de estado passa por setState.
local TRANSITIONS: { [SpawnState]: { SpawnState } } = {
	Available = { "Reserved", "Left" },
	Reserved = { "Available", "Captured" },
	Captured = {},
	Left = {},
}

export type Spawn = {
	Id: string,
	Biome: string,
	Zone: string?,
	Power: number,
	Reward: number,
	Species: string,
	Variant: string?, -- elemento da variante (Config/Variants) ou nil
	Level: number, -- Config/Levels: sorteado na faixa do bioma/sub-bioma
	Stars: number, -- Config/Stars: 1..3 sorteado (o chefe nasce com 1)
	Size: string,
	Rarity: string, -- raridade mostrada e da domesticação: a da variante, senão a da espécie
	State: SpawnState,
	ReservedBy: Player?,
	Point: BasePart,
	Model: Model,
	Home: CFrame,
	MaxHp: number,
	Hp: number,
	-- Deslocamento em andamento (o servidor já está no destino; os clientes animam). Usado por position().
	MoveFrom: Vector3,
	MoveStart: number,
	MoveDur: number,
	Dummy: boolean?, -- cópia de um jogador do boneco de treino
}

local SpawnService = {}
SpawnService.TameRequested = Signal.new() :: Signal.Signal<Player, string>

local rng = Random.new()
local spawns: { [string]: Spawn } = {}
local pointBusy: { [BasePart]: string } = {}
-- População por bioma (Config.Biomes[id].Population): alvo sorteado entre Min e Max e reposições
-- pendentes (cada criatura que sai libera uma vaga depois de RespawnDelay).
local target: { [string]: number } = {}
local pending: { [string]: { number } } = {}
local folder: Folder
-- Boneco de treino: o modelo único e as cópias por jogador.
local dummyModel: Model? = nil
local virtual: { [string]: Spawn } = {}

local function lookup(id: string): Spawn?
	return spawns[id] or virtual[id]
end

local function setState(s: Spawn, to: SpawnState): boolean
	if not table.find(TRANSITIONS[s.State], to) then
		return false
	end
	s.State = to
	return true
end

local function rollSpecies(biomeId: string, zone: string?): string
	local biome = if zone then Config.ForestZones.Zones[zone] else Config.Biomes[biomeId]
	-- Dia e noite (Config.DayNight): só entram espécies do horário atual.
	local night = WorldClock.isNight()
	if rng:NextNumber() < biome.SecretChance and Config.DayNight.allowed("Void", night) then
		return "Void"
	end
	local weights = {}
	for rarityId, w in biome.RarityWeights do
		table.insert(weights, { Id = rarityId, Weight = w })
	end
	if #weights == 0 then
		return "Mossy" -- bioma ainda sem bichos (Deserto/Vulcão fechados)
	end
	table.sort(weights, function(a, b)
		return Config.Rarities[a.Id].Index < Config.Rarities[b.Id].Index
	end)
	-- Sub-bioma com tema (Config.ForestZones.Themes): peso por espécie = peso da raridade dividido
	-- entre as espécies dela × o favor do sub-bioma. Assim o tema puxa x tipo de bicho para lá.
	local theme = if zone then Config.ForestZones.Themes[zone] else nil
	if theme then
		local perRarity: { [string]: number } = {}
		local pool = {}
		for _, sp in Config.Species.List do
			if sp.Id ~= "Runebark" and sp.Biome == biomeId and biome.RarityWeights[sp.Rarity]
				and Config.DayNight.allowed(sp.Id, night) then
				perRarity[sp.Rarity] = (perRarity[sp.Rarity] or 0) + 1
				table.insert(pool, sp)
			end
		end
		local options = {}
		for _, sp in pool do
			local w = biome.RarityWeights[sp.Rarity] / perRarity[sp.Rarity] * (theme.Favors[sp.Id] or 1)
			if w > 0 then
				table.insert(options, { Id = sp.Id, Weight = w })
			end
		end
		if #options > 0 then
			table.sort(options, function(a, b)
				return a.Id < b.Id
			end)
			return Formulas.pickWeighted(options, function(e)
				return e.Weight
			end, rng:NextNumber()).Id
		end
	end
	local rarity = Formulas.pickWeighted(weights, function(e)
		return e.Weight
	end, rng:NextNumber()).Id
	-- Sem espécie nessa raridade (ex.: Lendário da Floresta é só o chefe): desce até achar uma.
	local index = Config.Rarities[rarity].Index
	while index >= 1 do
		local candidates = {}
		for _, sp in Config.Species.List do
			if sp.Id ~= "Runebark" and sp.Biome == biomeId and Config.Rarities[sp.Rarity].Index == index
				and Config.DayNight.allowed(sp.Id, night) then
				table.insert(candidates, sp.Id)
			end
		end
		if #candidates > 0 then
			return candidates[rng:NextInteger(1, #candidates)]
		end
		index -= 1
	end
	return "Mossy"
end

local function newPrompt(spawn: Spawn, name: string, kind: string, locKey: string, key: Enum.KeyCode, signal: any, enabled: boolean)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = name
	prompt.ActionText = locKey
	prompt.ObjectText = spawn.Species
	prompt.KeyboardKeyCode = key
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = if kind == "Battle" then 16 else 18
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.Enabled = enabled
	prompt.UIOffset = Vector2.zero
	prompt:SetAttribute("LocKey", locKey)
	prompt:SetAttribute("Kind", kind)
	prompt.Triggered:Connect(function(player)
		signal:Fire(player, spawn.Id)
	end)
	prompt.Parent = spawn.Model.PrimaryPart
end

local function makePrompts(spawn: Spawn)
	newPrompt(spawn, "TamePrompt", "Tame", "prompt.tame", Enum.KeyCode.E, SpawnService.TameRequested, false)
end

local function prompt(spawn: Spawn, name: string): ProximityPrompt?
	return spawn.Model.PrimaryPart and spawn.Model.PrimaryPart:FindFirstChild(name) :: ProximityPrompt?
end

local function spawnAt(point: BasePart, boss: boolean?, forcedSpecies: string?): string?
	local biomeId = if boss then "Forest" else point:GetAttribute("BiomeId") :: string
	if not Config.Biomes[biomeId] then
		return nil
	end
	local zone = if boss then "Crown" elseif biomeId == "Forest" then Config.ForestZones.habitat(point.Position) else nil
	if biomeId == "Forest" and not zone then return nil end
	local region = if zone then Config.ForestZones.Zones[zone] else nil
	local species = if boss then "Runebark" else (forcedSpecies or rollSpecies(biomeId, zone))
	local theme = if zone then Config.ForestZones.Themes[zone] else nil
	local variant = Config.Variants.roll(species, rng:NextNumber(), if region then region.VariantBoost else nil, if theme then theme.Elements else nil)
	local size = Formulas.pickWeighted(Config.Variants.Sizes, function(s)
		return if s.Id == "Colossal" and region and region.NoColossal then 0 else s.Weight
	end, rng:NextNumber()).Id

	if boss then variant, size = nil, "Normal" end
	local id = HttpService:GenerateGUID(false)
	local model = CreatureFactory.build(species, variant, size)
	if boss then
		model:ScaleTo(model:GetScale() * Config.Runebark.Height / model:GetExtentsSize().Y)
		model:SetAttribute("Miniboss", true)
	end
	model.Name = `Wild_{species}`
	model:SetAttribute("SpawnId", id)
	model:SetAttribute("Biome", biomeId)
	model:SetAttribute("Subbiome", zone)
	-- Nasce sobre o terreno (nunca em cima de copa de árvore).
	local terrainOnly = RaycastParams.new()
	terrainOnly.FilterType = Enum.RaycastFilterType.Include
	terrainOnly.FilterDescendantsInstances = { workspace.Terrain }
	local hitGround = workspace:Raycast(point.Position + Vector3.new(0, 20, 0), Vector3.new(0, -80, 0), terrainOnly)
	local ground = if hitGround then hitGround.Position else point.Position - Vector3.new(0, point.Size.Y / 2, 0)
	if boss then ground = point.Position - Vector3.yAxis * .5 end
	local yaw = if boss then 0 else rng:NextNumber(0, math.pi * 2)
	local home = CFrame.new(ground) * CFrame.Angles(0, yaw, 0)
	model:PivotTo(home)
	model:SetAttribute("Base", home)

	-- Nível: sorteado na faixa do sub-bioma (ou do bioma). Mais nível = mais vida e golpes mais fortes.
	local minLevel, maxLevel = Config.Levels.range(biomeId, if boss then "Crown" else zone)
	local level = rng:NextInteger(minLevel, maxLevel)
	model:SetAttribute("Level", level)
	-- Estrelas (Config/Stars): 1★ a 3★ por peso. Mais estrelas = mais vida, golpes e ouro.
	-- Teto por sub-bioma (ForestZones MaxStars): o começo da Floresta não tem 3★.
	local maxStars = if region and region.MaxStars then region.MaxStars else Config.Stars.WildMax
	local stars = if boss then 1 else Formulas.pickWeighted({ 1, 2, 3 }, function(n)
		return if n <= maxStars then Config.Stars.WildWeights[n] or 0 else 0
	end, rng:NextNumber())
	model:SetAttribute("Stars", stars)
	local power = (if region then region.Power else 1) * Config.Levels.strengthMult(level) * Config.Stars.mult(stars)
	local maxHp = if boss then Config.Runebark.Health else math.round(Formulas.wildMaxHp(species, size, biomeId, level, stars) * (if region then region.Power else 1))
	model:SetAttribute("MaxHP", maxHp)
	model:SetAttribute("HP", maxHp)
	local spawn: Spawn = {
		Id = id,
		Biome = biomeId,
		Zone = zone,
		Power = power * Config.Biomes[biomeId].Power,
		Reward = (if boss then 2 elseif region then region.Reward else 1) * (Config.Stars.RewardMult[stars] or 1),
		Species = species,
		Variant = variant,
		Level = level,
		Stars = stars,
		Size = size,
		Rarity = Formulas.rarityOf({ Species = species, Element = variant }),
		State = "Available",
		ReservedBy = nil,
		Point = point,
		Model = model,
		Home = home,
		MaxHp = maxHp,
		Hp = maxHp,
		MoveFrom = home.Position,
		MoveStart = 0,
		MoveDur = 0,
	}
	spawns[id] = spawn
	pointBusy[point] = id
	makePrompts(spawn)
	CollectionService:AddTag(model, "WildCreature")
	model.Parent = folder
	return species
end

local function freePoints(biomeId: string): { BasePart }
	local list = {}
	for _, point in CollectionService:GetTagged("CreatureSpawnPoint") do
		if point:IsA("BasePart") and point:IsDescendantOf(workspace) and point:GetAttribute("BiomeId") == biomeId and not pointBusy[point] then
			table.insert(list, point)
		end
	end
	return list
end

-- Distância do ponto até o jogador mais perto (plano XZ).
local function nearestPlayer(position: Vector3): number
	local best = math.huge
	for _, plr in game:GetService("Players"):GetPlayers() do
		local character = plr.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			best = math.min(best, ((root.Position - position) * Vector3.new(1, 0, 1)).Magnitude)
		end
	end
	return best
end

-- Distribui a população entre clareiras sem quebrar a distância mínima.
-- Se todos os pontos estiverem ocupados por jogadores, fill tenta de novo no próximo ciclo.
local function pickPoint(points: { BasePart }, away: number): BasePart?
	local best: BasePart? = nil
	local bestGap = -1
	local samples = 0
	for i = #points, 1, -1 do
		local index = rng:NextInteger(1, i)
		points[i], points[index] = points[index], points[i]
		local point = points[i]
		if nearestPlayer(point.Position) < away then continue end
		local gap = math.huge
		for _, spawn in spawns do
			local delta = (spawn.Home.Position - point.Position) * Vector3.new(1,0,1)
			gap = math.min(gap, delta:Dot(delta))
		end
		if gap > bestGap then
			bestGap, best = gap, point
		end
		samples += 1
		if samples >= 3 then break end
	end
	return best
end

local function activeCount(biomeId: string): number
	local n = 0
	for _, s in spawns do
		if s.Biome == biomeId and s.Zone ~= "Crown" then
			n += 1
		end
	end
	return n
end

local function rollTarget(biomeId: string): number
	local pop = Config.Biomes[biomeId].Population
	target[biomeId] = math.min(rng:NextInteger(pop.Min, pop.Max), Config.Biomes[biomeId].MaxActiveSpawns)
	return target[biomeId]
end

local function fill()
	local now = os.clock()
	for biomeId, biome in Config.Biomes do
		if not biome.Open then
			continue -- bioma fechado: sem monstros (mesmo se o mapa dele estiver guardado)
		end
		local queue = pending[biomeId] or {}
		pending[biomeId] = queue
		for i = #queue, 1, -1 do
			if queue[i] <= now then
				table.remove(queue, i)
			end
		end
		local missing = (target[biomeId] or rollTarget(biomeId)) - activeCount(biomeId) - #queue
		if missing > 0 then
			local points = freePoints(biomeId)
			-- Repor primeiro a região com menos habitantes em relação à sua cota.
			local groups: {[string]: {BasePart}} = {}
			local counts: {[string]: number} = {}
			if biomeId == "Forest" then
				for _, point in points do
					local zone = Config.ForestZones.habitat(point.Position)
					if zone then
						groups[zone] = groups[zone] or {}
						table.insert(groups[zone], point)
					end
				end
				for _, s in spawns do
					if s.Zone then counts[s.Zone] = (counts[s.Zone] or 0) + 1 end
				end
			end
			local made = 0
			while made < missing do
				local point: BasePart? = nil
				if biomeId == "Forest" then
					local best = math.huge
					local chosen: string? = nil
					for zone, pool in groups do
						local ratio = (counts[zone] or 0) / Config.ForestZones.Zones[zone].Share
						if ratio < best then
							local candidate = pickPoint(pool, biome.SpawnAwayFromPlayers)
							if candidate then
								best, chosen, point = ratio, zone, candidate
							end
						end
					end
					if chosen and point then
						counts[chosen] = (counts[chosen] or 0)+1
						local pool = groups[chosen]
						table.remove(pool, table.find(pool,point) :: number)
					end
				else
					point = pickPoint(points, biome.SpawnAwayFromPlayers)
				end
				if not point then
					break
				end
				table.remove(points, table.find(points, point) :: number)
				local species = spawnAt(point)
				made += 1
				-- Grupo (Config.Biomes[id].Pack): companheiros da mesma espécie nos pontos livres vizinhos.
				local pack = biome.Pack
				local sp = species and Config.Species.ById[species]
				local herd = sp ~= nil and (sp.Rarity == "Common" or sp.Rarity == "Uncommon") -- raros andam sozinhos
				if species and pack and herd and rng:NextNumber() < pack.Chance then
					local zone = if biomeId == "Forest" then Config.ForestZones.habitat(point.Position) else nil
					local near = {}
					for _, other in points do
						local d = (other.Position - point.Position) * Vector3.new(1, 0, 1)
						if d.Magnitude <= pack.Radius and (not zone or Config.ForestZones.habitat(other.Position) == zone) then
							table.insert(near, other)
						end
					end
					for _ = 1, math.min(rng:NextInteger(pack.Min, pack.Max), #near, missing - made) do
						local mate = table.remove(near, rng:NextInteger(1, #near)) :: BasePart
						table.remove(points, table.find(points, mate) :: number)
						if zone and groups[zone] then
							local i = table.find(groups[zone], mate)
							if i then
								table.remove(groups[zone], i)
							end
							counts[zone] = (counts[zone] or 0) + 1
						end
						spawnAt(mate, nil, species)
						made += 1
					end
				end
			end
		end
	end
end

-- Chão de verdade: terreno ou qualquer peça sólida (piso, trilha), ignorando monstros, personagens e
-- seguidoras. Retorna nil se não achar chão.
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude
groundParams.RespectCanCollide = true
function SpawnService.groundAt(position: Vector3): Vector3?
	local ignore: { Instance } = {}
	if folder then
		table.insert(ignore, folder)
	end
	local followers = workspace:FindFirstChild("Followers")
	if followers then
		table.insert(ignore, followers)
	end
	for _, plr in game:GetService("Players"):GetPlayers() do
		if plr.Character then
			table.insert(ignore, plr.Character)
		end
	end
	groundParams.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(position + Vector3.new(0, 12, 0), Vector3.new(0, -60, 0), groundParams)
	if hit and hit.Instance:GetAttribute("AvoidRadius") then
		-- Um tronco pode barrar o trajeto, mas nunca serve de piso.
		local terrain = RaycastParams.new()
		terrain.FilterType = Enum.RaycastFilterType.Include
		terrain.FilterDescendantsInstances = { workspace.Terrain }
		local point = hit.Position
		hit = workspace:Raycast(point, -Vector3.yAxis * 70, terrain)
	end
	return if hit then hit.Position else nil
end

-- Pontos de spawn espalhados pela área do bioma (Config.Biomes[id].Area), só sobre o terreno.
local function generatePoints()
	local obstacles: {Vector3} = {}
	for _, item in workspace.World:GetDescendants() do
		local clearance = item:GetAttribute("AvoidRadius")
		if clearance and item:IsA("BasePart") then
			table.insert(obstacles, Vector3.new(item.Position.X, clearance, item.Position.Z))
		end
	end
	local function obstructed(pos: Vector3): boolean
		for _, point in obstacles do
			if (point.X-pos.X)^2 + (point.Z-pos.Z)^2 < point.Y^2 then return true end
		end
		return false
	end
	local terrainOnly = RaycastParams.new()
	terrainOnly.FilterType = Enum.RaycastFilterType.Include
	terrainOnly.FilterDescendantsInstances = { workspace.Terrain }
	-- Espaço livre: nenhuma peça sólida (casa, pedra, cerca, tronco) onde o bicho ficaria em pé.
	local solid = OverlapParams.new()
	solid.FilterType = Enum.RaycastFilterType.Exclude
	solid.FilterDescendantsInstances = { workspace.Terrain }
	solid.RespectCanCollide = true
	local function blocked(ground: Vector3): boolean
		return #workspace:GetPartBoundsInBox(CFrame.new(ground + Vector3.new(0, 4.5, 0)), Vector3.new(9, 8, 9), solid) > 0
	end
	local biomes = workspace.World:FindFirstChild("Biomes")
	-- Pontos colocados à mão no mapa: os que ficaram sob tronco, pedra ou casa saem da lista.
	local dropped = 0
	for _, point in CollectionService:GetTagged("CreatureSpawnPoint") do
		if point:IsA("BasePart") and point:IsDescendantOf(workspace) then
			local hit = workspace:Raycast(point.Position + Vector3.new(0, 20, 0), Vector3.new(0, -80, 0), terrainOnly)
			if hit and blocked(hit.Position) then
				CollectionService:RemoveTag(point, "CreatureSpawnPoint")
				dropped += 1
			end
		end
	end
	if dropped > 0 then
		log:info(`{dropped} pontos do mapa descartados (peça sólida no lugar)`)
	end
	for biomeId, def in Config.Biomes do
		local area = def.Area :: any
		if not area or not def.Open or not (biomes and biomes:FindFirstChild(biomeId)) then
			continue
		end
		-- Floresta: cota de pontos por região (Share × PointsPerRunan), para nenhuma ficar sem lugar
		-- de nascer só por ter mais morro ou água (antes o sorteio era no mapa todo e os Picos ficavam
		-- com 20 pontos enquanto o Pântano tinha 65).
		local quota: { [string]: number } = {}
		local byZone = biomeId == "Forest" and area.PointsPerRunan ~= nil
		local wanted = area.Points
		if byZone then
			wanted = 0
			for zone, z in Config.ForestZones.Zones do
				if z.Share > 0 then
					quota[zone] = math.ceil(z.Share * area.PointsPerRunan)
					wanted += quota[zone]
				end
			end
		end
		local holder = Instance.new("Folder")
		holder.Name = `GeneratedSpawns_{biomeId}`
		local made, tries = 0, 0
		while made < wanted and tries < wanted * 40 do
			tries += 1
			if tries % 400 == 0 then
				task.wait() -- abre o servidor sem travar
			end
			local a = rng:NextNumber(0, math.pi * 2)
			local r = math.sqrt(rng:NextNumber()) * area.Radius
			local p = area.Center + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
			if (Vector3.new(p.X, 0, p.Z) - Vector3.new(area.Avoid.X, 0, area.Avoid.Z)).Magnitude < area.AvoidRadius then
				continue
			end
			-- Floresta: só onde há habitat, e só em região que ainda não completou a cota.
			local pointZone: string? = nil
			if biomeId == "Forest" then
				pointZone = Config.ForestZones.habitat(p)
				if not pointZone or (byZone and (quota[pointZone] or 0) <= 0) then
					continue
				end
			end
			local hit = workspace:Raycast(Vector3.new(p.X, 600, p.Z), Vector3.new(0, -800, 0), terrainOnly)
			if not hit or hit.Material == Enum.Material.Water or hit.Normal.Y < 0.8 or obstructed(p) or blocked(hit.Position) then
				continue
			end
			local part = Instance.new("Part")
			part.Name = "SpawnPoint"
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.Transparency = 1
			part.Size = Vector3.new(4, 1, 4)
			part.Position = hit.Position + Vector3.new(0, 0.5, 0)
			part:SetAttribute("BiomeId", biomeId)
			CollectionService:AddTag(part, "CreatureSpawnPoint")
			part.Parent = holder
			-- Pontos satélite (até 2, a 9–16 studs) para os grupos nascerem juntos. Checados antes de
			-- registrar o obstáculo deste ponto, senão ele mesmo os bloquearia.
			local zone = if biomeId == "Forest" then Config.ForestZones.habitat(p) else nil
			for _ = 1, 2 do
				local sa = rng:NextNumber(0, math.pi * 2)
				local sr = rng:NextNumber(9, 16)
				local q = p + Vector3.new(math.cos(sa) * sr, 0, math.sin(sa) * sr)
				if zone and Config.ForestZones.habitat(q) ~= zone then
					continue
				end
				local qh = workspace:Raycast(Vector3.new(q.X, 600, q.Z), Vector3.new(0, -800, 0), terrainOnly)
				if not qh or qh.Material == Enum.Material.Water or qh.Normal.Y < 0.8 or math.abs(qh.Position.Y - hit.Position.Y) > 4 or obstructed(q) or blocked(qh.Position) then
					continue
				end
				local sat = part:Clone()
				sat.Name = "SpawnPointSatellite"
				sat.Position = qh.Position + Vector3.new(0, 0.5, 0)
				CollectionService:AddTag(sat, "CreatureSpawnPoint")
				sat.Parent = holder
			end
			table.insert(obstacles, Vector3.new(p.X, 14, p.Z))
			made += 1
			if byZone and pointZone then
				quota[pointZone] -= 1
			end
		end
		if byZone then
			for zone, left in quota do
				if left > 0 then
					log:warn(`região {zone} ficou com {left} pontos de spawn a menos (pouco chão plano)`)
				end
			end
		end
		holder.Parent = workspace.World
	end
end

-- Move o monstro (servidor teleporta; clientes animam até Base em duration segundos).
function SpawnService.moveTo(id: string, cf: CFrame, duration: number)
	local s = spawns[id]
	if not s then
		return
	end
	s.MoveFrom = SpawnService.position(id) or cf.Position
	s.MoveStart = os.clock()
	s.MoveDur = duration
	s.Model:PivotTo(cf)
	s.Model:SetAttribute("MoveTime", duration)
	s.Model:SetAttribute("Base", cf)
end

function SpawnService.get(id: string): Spawn?
	return lookup(id)
end

-- Cópia do boneco de treino deste jogador (cria na primeira vez; vida cheia).
function SpawnService.dummyFor(player: Player): Spawn?
	local model = dummyModel
	if not model or not model.Parent or not model.PrimaryPart then
		return nil
	end
	local id = `Dummy_{player.UserId}`
	local existing = virtual[id]
	if existing then
		return existing
	end
	local home = (model:GetAttribute("Base") :: CFrame?) or model:GetPivot()
	local hp = Config.Dummy.MaxHp
	local spawn: Spawn = {
		Id = id, Biome = "Hub", Zone = nil, Power = 1, Reward = 0,
		Species = "Dummy", Level = 1, Stars = 1, Size = "Normal", Rarity = "Common",
		State = "Available", ReservedBy = nil, Point = model.PrimaryPart, Model = model,
		Home = home, MaxHp = hp, Hp = hp, MoveFrom = home.Position, MoveStart = 0, MoveDur = 0,
		Dummy = true,
	}
	virtual[id] = spawn
	player:SetAttribute("DummyMaxHP", hp)
	player:SetAttribute("DummyHP", hp)
	return spawn
end

function SpawnService.isDummy(id: string?): boolean
	return id ~= nil and (id == "Dummy" or string.sub(id, 1, 6) == "Dummy_")
end

-- Posição que os clientes estão mostrando agora (interpola o deslocamento em andamento).
function SpawnService.position(id: string): Vector3?
	local s = lookup(id)
	if not s then
		return nil
	end
	local goal = s.Model:GetPivot().Position
	if s.MoveDur <= 0 then
		return goal
	end
	local a = math.clamp((os.clock() - s.MoveStart) / s.MoveDur, 0, 1)
	-- Mesma curva do WorldFxController para não antecipar a detecção na patrulha.
	if s.MoveDur >= 1.3 then a = (1 - math.cos(math.pi*a)) * .5 end
	return s.MoveFrom:Lerp(goal, a)
end

-- Ainda andando? (a IA espera chegar antes de decidir de novo)
function SpawnService.isMoving(id: string): boolean
	local s = spawns[id]
	return s ~= nil and os.clock() < s.MoveStart + s.MoveDur
end

-- Todas as criaturas vivas no mundo (a IA percorre esta lista).
function SpawnService.all(): { [string]: Spawn }
	return spawns
end

-- Reserva atômica: só um jogador por vez (o mesmo jogador pode reconfirmar).
function SpawnService.reserve(id: string, player: Player): boolean
	local s = lookup(id)
	if not s then
		return false
	end
	if s.State == "Reserved" then
		return s.ReservedBy == player
	end
	if not setState(s, "Reserved") then
		return false
	end
	s.ReservedBy = player
	if not s.Dummy then
		s.Model:SetAttribute("ReservedBy", player.UserId)
	end
	return true
end

-- Libera a reserva: monstro volta livre, com vida cheia e sem atordoamento.
function SpawnService.release(id: string)
	if virtual[id] then
		-- Boneco: a cópia some; a próxima luta começa do zero.
		virtual[id] = nil
		return
	end
	local s = spawns[id]
	if not s or not setState(s, "Available") then
		return
	end
	s.ReservedBy = nil
	s.Model:SetAttribute("ReservedBy", nil)
	SpawnService.setStunned(id, nil)
	SpawnService.setHp(id, s.MaxHp)
	-- Foi provocado e correu atrás de alguém: volta andando para casa.
	local away = (s.Model:GetPivot().Position - s.Home.Position).Magnitude
	if away > 1 then
		SpawnService.moveTo(id, s.Home, math.clamp(away / Config.Combat.ReturnSpeed, 0.5, 6))
	end
end

function SpawnService.setHp(id: string, hp: number)
	local s = lookup(id)
	if not s then
		return
	end
	s.Hp = math.clamp(hp, 0, s.MaxHp)
	if s.Dummy then
		return
	end
	s.Model:SetAttribute("HP", math.ceil(s.Hp))
end

-- Atordoado: mostra Domar só para o dono da luta. owner = nil desliga.
function SpawnService.setStunned(id: string, owner: Player?)
	local s = spawns[id]
	if not s then -- o boneco nunca fica atordoado
		return
	end
	s.Model:SetAttribute("Stunned", owner ~= nil)
	local p = prompt(s, "TamePrompt")
	if p then
		p:SetAttribute("OwnerUserId", if owner then owner.UserId else nil)
		p.Enabled = owner ~= nil
	end
end

-- Libera a vaga de um spawn que saiu do mundo (já no estado final) e remove o modelo.
local function vacate(id: string, s: Spawn, outcome: ("Defeated" | "Tamed")?): Vector3
	spawns[id] = nil
	pointBusy[s.Point] = nil
	-- A vaga volta depois do atraso; o alvo da população é sorteado de novo (varia entre Min e Max).
	if s.Zone == "Crown" then
		task.delay(Config.Runebark.Respawn, function()
			if s.Point:IsDescendantOf(workspace) and not pointBusy[s.Point] then spawnAt(s.Point, true) end
		end)
	else
		local delay = Config.Biomes[s.Biome].RespawnDelay
		local queue = pending[s.Biome] or {}
		pending[s.Biome] = queue
		table.insert(queue, os.clock() + rng:NextNumber(delay.Min, delay.Max))
		rollTarget(s.Biome)
	end
	local position = s.Model:GetPivot().Position
	if outcome then
		local tame = prompt(s, "TamePrompt")
		if tame then tame.Enabled = false end
		s.Model:SetAttribute(outcome, true)
		local hold = if outcome == "Tamed" then Config.Capture.TameDuration else Config.Combat.DefeatDuration
		game:GetService("Debris"):AddItem(s.Model, hold + 0.5)
	else
		s.Model:Destroy()
	end
	return position
end

-- Remove a criatura (domada ou derrotada) e agenda respawn no ponto. Retorna a posição para efeitos.
-- outcome: "Defeated" (tomba) | "Tamed" (vira luz e vai para o Domador) | nil (some na hora).
function SpawnService.markCaptured(id: string, outcome: ("Defeated" | "Tamed")?): Vector3?
	local s = spawns[id]
	if not s or not setState(s, "Captured") then
		return nil
	end
	return vacate(id, s, outcome)
end

function SpawnService.Init()
	local world = workspace:WaitForChild("World")
	local existing = world:FindFirstChild("WildCreatures")
	if existing then
		existing:Destroy()
	end
	folder = Instance.new("Folder")
	folder.Name = "WildCreatures"
	folder.Parent = world
end

-- Boneco de treino no marcador da vila (o mapa decide onde; o código decide como ele é).
local function buildDummy()
	local hub = workspace.World:FindFirstChild("Hub")
	local yard = hub and hub:FindFirstChild("TrainingYard")
	local spot = yard and yard:FindFirstChild("DummySpot")
	if not spot or not spot:IsA("BasePart") then
		log:warn("sem World.Hub.TrainingYard.DummySpot: boneco de treino desligado")
		return
	end
	local old = yard:FindFirstChild("TrainingDummy")
	if old then
		old:Destroy()
	end
	-- Pé no topo do marcador (o marcador é o piso do boneco).
	local base = spot.CFrame * CFrame.new(0, spot.Size.Y / 2, 0)
	local model = DummyFactory.build(CFrame.new(base.Position) * base.Rotation)
	model.Parent = yard
	CollectionService:AddTag(model, "WildCreature")
	dummyModel = model
	game:GetService("Players").PlayerRemoving:Connect(function(player)
		virtual[`Dummy_{player.UserId}`] = nil
	end)
end

-- Dia e noite (Config.DayNight): selvagem livre fora do seu horário vai embora quando não há jogador perto.
-- Em luta (Reserved) fica até a luta acabar. A vaga volta pela fila normal e é preenchida com quem é da hora.
local function leaveOutOfTime()
	local night = WorldClock.isNight()
	local away = Config.DayNight.LeaveAwayFromPlayers
	for id, s in spawns do
		if s.State == "Available" and s.Zone ~= "Crown" and not Config.DayNight.allowed(s.Species, night) then
			local ok, pivot = pcall(s.Model.GetPivot, s.Model)
			if ok and nearestPlayer(pivot.Position) > away and setState(s, "Left") then
				vacate(id, s, nil)
			end
		end
	end
end

function SpawnService.Start()
	buildDummy()
	generatePoints()
	local marker = workspace.World.Biomes.Forest:FindFirstChild("MinibossSpawn", true)
	if marker and marker:IsA("BasePart") then spawnAt(marker, true) end
	local points = 0
	for _, point in CollectionService:GetTagged("CreatureSpawnPoint") do
		if point:IsDescendantOf(workspace) then points += 1 end
	end
	log:info(`{points} pontos de spawn`)
	fill()
	task.spawn(function()
		local sinceLeave = 0
		while true do
			task.wait(1)
			sinceLeave += 1
			if sinceLeave >= Config.DayNight.LeaveCheck then
				sinceLeave = 0
				leaveOutOfTime()
			end
			fill()
		end
	end)
end

return SpawnService
