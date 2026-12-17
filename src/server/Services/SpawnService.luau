--!strict
-- Criaturas selvagens compartilhadas. Máquina de estados por spawn:
--   Available --reserve (batalha)--> Reserved --markCaptured/markRemoved--> (removido, ponto em cooldown)
--   Reserved --release--> Available (vida volta ao máximo)
-- Vida (HP/MaxHP) e atordoamento (Stunned) ficam em atributos do modelo para todos verem.
-- Posição: o atributo Base (CFrame) é a posição oficial; o cliente anima até ela em MoveTime
-- segundos (investida ao ser provocado, caminhada de volta para casa ao ser liberado).
-- Prompts: TamePrompt e DefeatPrompt (só o dono da luta, quando atordoado). A luta começa provocando (CombatService).
-- Pontos: partes com tag "CreatureSpawnPoint" e atributo BiomeId.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Formulas = require(Shared.Util.Formulas)
local Signal = require(Shared.Util.Signal)
local Log = require(Shared.Util.Log)
local CreatureFactory = require(script.Parent.Parent.Lib.CreatureFactory)

local log = Log.new("SpawnService")

export type SpawnState = "Available" | "Reserved" | "Captured"

-- Transições permitidas (ARCHITECTURE.md §3). Toda mudança de estado passa por setState.
local TRANSITIONS: { [SpawnState]: { SpawnState } } = {
	Available = { "Reserved" },
	Reserved = { "Available", "Captured" },
	Captured = {},
}

export type Spawn = {
	Id: string,
	Biome: string,
	Species: string,
	Mutation: string,
	Size: string,
	Rarity: string,
	State: SpawnState,
	ReservedBy: Player?,
	Point: BasePart,
	Model: Model,
	Home: CFrame,
	MaxHp: number,
	Hp: number,
}

local SpawnService = {}
SpawnService.BattleRequested = Signal.new() :: Signal.Signal<Player, string>
SpawnService.TameRequested = Signal.new() :: Signal.Signal<Player, string>
SpawnService.DefeatRequested = Signal.new() :: Signal.Signal<Player, string>

local rng = Random.new()
local spawns: { [string]: Spawn } = {}
local pointBusy: { [BasePart]: string } = {}
local pointCooldown: { [BasePart]: number } = {}
local folder: Folder

local function setState(s: Spawn, to: SpawnState): boolean
	if not table.find(TRANSITIONS[s.State], to) then
		return false
	end
	s.State = to
	return true
end

local function rollSpecies(biomeId: string): string
	local biome = Config.Biomes[biomeId]
	if rng:NextNumber() < biome.SecretChance then
		return "Void"
	end
	local weights = {}
	for rarityId, w in biome.RarityWeights do
		table.insert(weights, { Id = rarityId, Weight = w })
	end
	table.sort(weights, function(a, b)
		return Config.Rarities[a.Id].Index < Config.Rarities[b.Id].Index
	end)
	local rarity = Formulas.pickWeighted(weights, function(e)
		return e.Weight
	end, rng:NextNumber()).Id
	local candidates = {}
	for _, sp in Config.Species.List do
		if sp.Biome == biomeId and sp.Rarity == rarity then
			table.insert(candidates, sp.Id)
		end
	end
	return candidates[rng:NextInteger(1, #candidates)]
end

local function newPrompt(spawn: Spawn, name: string, kind: string, locKey: string, key: Enum.KeyCode, signal: any, enabled: boolean)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = name
	prompt.ActionText = locKey
	prompt.ObjectText = spawn.Species
	prompt.KeyboardKeyCode = key
	prompt.GamepadKeyCode = if kind == "Defeat" then Enum.KeyCode.ButtonY else Enum.KeyCode.ButtonX
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = if kind == "Battle" then 16 else 18
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.Enabled = enabled
	prompt.UIOffset = if kind == "Defeat" then Vector2.new(0, 70) else Vector2.zero
	prompt:SetAttribute("LocKey", locKey)
	prompt:SetAttribute("Kind", kind)
	prompt.Triggered:Connect(function(player)
		signal:Fire(player, spawn.Id)
	end)
	prompt.Parent = spawn.Model.PrimaryPart
end

local function makePrompts(spawn: Spawn)
	-- A luta começa provocando o monstro (CombatService.taunt); não há prompt de batalhar.
	newPrompt(spawn, "TamePrompt", "Tame", "prompt.tame", Enum.KeyCode.E, SpawnService.TameRequested, false)
	newPrompt(spawn, "DefeatPrompt", "Defeat", "prompt.defeat", Enum.KeyCode.R, SpawnService.DefeatRequested, false)
end

local function prompt(spawn: Spawn, name: string): ProximityPrompt?
	return spawn.Model.PrimaryPart and spawn.Model.PrimaryPart:FindFirstChild(name) :: ProximityPrompt?
end

local function spawnAt(point: BasePart)
	local biomeId = point:GetAttribute("BiomeId") :: string
	if not Config.Biomes[biomeId] then
		return
	end
	local species = rollSpecies(biomeId)
	local mutation = Formulas.pickWeighted(Config.Variants.Mutations, function(m)
		return m.Weight
	end, rng:NextNumber()).Id
	local size = Formulas.pickWeighted(Config.Variants.Sizes, function(s)
		return s.Weight
	end, rng:NextNumber()).Id

	local id = HttpService:GenerateGUID(false)
	local model = CreatureFactory.build(species, mutation, size)
	model.Name = `Wild_{species}`
	model:SetAttribute("SpawnId", id)
	model:SetAttribute("Biome", biomeId)
	-- Nasce sobre o terreno (nunca em cima de copa de árvore).
	local terrainOnly = RaycastParams.new()
	terrainOnly.FilterType = Enum.RaycastFilterType.Include
	terrainOnly.FilterDescendantsInstances = { workspace.Terrain }
	local hitGround = workspace:Raycast(point.Position + Vector3.new(0, 20, 0), Vector3.new(0, -80, 0), terrainOnly)
	local ground = if hitGround then hitGround.Position else point.Position - Vector3.new(0, point.Size.Y / 2, 0)
	local yaw = rng:NextNumber(0, math.pi * 2)
	local home = CFrame.new(ground) * CFrame.Angles(0, yaw, 0)
	model:PivotTo(home)
	model:SetAttribute("Base", home)

	local maxHp = Formulas.wildMaxHp(species, size, biomeId)
	model:SetAttribute("MaxHP", maxHp)
	model:SetAttribute("HP", maxHp)
	local spawn: Spawn = {
		Id = id,
		Biome = biomeId,
		Species = species,
		Mutation = mutation,
		Size = size,
		Rarity = Config.Species.ById[species].Rarity,
		State = "Available",
		ReservedBy = nil,
		Point = point,
		Model = model,
		Home = home,
		MaxHp = maxHp,
		Hp = maxHp,
	}
	spawns[id] = spawn
	pointBusy[point] = id
	makePrompts(spawn)
	CollectionService:AddTag(model, "WildCreature")
	model.Parent = folder
end

local function freePoints(biomeId: string): { BasePart }
	local now = os.clock()
	local list = {}
	for _, point in CollectionService:GetTagged("CreatureSpawnPoint") do
		if point:IsA("BasePart") and point:GetAttribute("BiomeId") == biomeId and not pointBusy[point] and (pointCooldown[point] or 0) <= now then
			table.insert(list, point)
		end
	end
	return list
end

local function activeCount(biomeId: string): number
	local n = 0
	for _, s in spawns do
		if s.Biome == biomeId then
			n += 1
		end
	end
	return n
end

local function fill()
	for biomeId, biome in Config.Biomes do
		if not biome.Open then
			continue -- bioma fechado: sem monstros (mesmo se o mapa dele estiver guardado)
		end
		local missing = biome.MaxActiveSpawns - activeCount(biomeId)
		if missing > 0 then
			local points = freePoints(biomeId)
			for _ = 1, math.min(missing, #points) do
				local point = table.remove(points, rng:NextInteger(1, #points)) :: BasePart
				spawnAt(point)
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
	local biomes = workspace.World:FindFirstChild("Biomes")
	for biomeId, def in Config.Biomes do
		local area = def.Area
		if not area or not def.Open or not (biomes and biomes:FindFirstChild(biomeId)) then
			continue
		end
		local holder = Instance.new("Folder")
		holder.Name = `GeneratedSpawns_{biomeId}`
		local made, tries = 0, 0
		while made < area.Points and tries < area.Points * 20 do
			tries += 1
			local a = rng:NextNumber(0, math.pi * 2)
			local r = math.sqrt(rng:NextNumber()) * area.Radius
			local p = area.Center + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
			if (Vector3.new(p.X, 0, p.Z) - Vector3.new(area.Avoid.X, 0, area.Avoid.Z)).Magnitude < area.AvoidRadius then
				continue
			end
			local hit = workspace:Raycast(Vector3.new(p.X, 200, p.Z), Vector3.new(0, -400, 0), terrainOnly)
			if not hit or hit.Material == Enum.Material.Water or hit.Normal.Y < 0.8 or obstructed(p) then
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
			table.insert(obstacles, Vector3.new(p.X, 14, p.Z))
			made += 1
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
	s.Model:PivotTo(cf)
	s.Model:SetAttribute("MoveTime", duration)
	s.Model:SetAttribute("Base", cf)
end

function SpawnService.get(id: string): Spawn?
	return spawns[id]
end

-- Reserva atômica: só um jogador por vez (o mesmo jogador pode reconfirmar).
function SpawnService.reserve(id: string, player: Player): boolean
	local s = spawns[id]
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
	s.Model:SetAttribute("ReservedBy", player.UserId)
	return true
end

-- Libera a reserva: monstro volta livre, com vida cheia e sem atordoamento.
function SpawnService.release(id: string)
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
	local s = spawns[id]
	if not s then
		return
	end
	s.Hp = math.clamp(hp, 0, s.MaxHp)
	s.Model:SetAttribute("HP", math.ceil(s.Hp))
end

-- Atordoado: mostra Domar/Derrotar só para o dono da luta. owner = nil desliga.
function SpawnService.setStunned(id: string, owner: Player?)
	local s = spawns[id]
	if not s then
		return
	end
	s.Model:SetAttribute("Stunned", owner ~= nil)
	for _, name in { "TamePrompt", "DefeatPrompt" } do
		local p = prompt(s, name)
		if p then
			p:SetAttribute("OwnerUserId", if owner then owner.UserId else nil)
			p.Enabled = owner ~= nil
		end
	end
end

-- Remove a criatura (domada ou derrotada) e agenda respawn no ponto. Retorna a posição para efeitos.
function SpawnService.markCaptured(id: string): Vector3?
	local s = spawns[id]
	if not s or not setState(s, "Captured") then
		return nil
	end
	spawns[id] = nil
	pointBusy[s.Point] = nil
	local delay = Config.Biomes[s.Biome].RespawnDelay
	pointCooldown[s.Point] = os.clock() + rng:NextNumber(delay.Min, delay.Max)
	local position = s.Model:GetPivot().Position
	s.Model:Destroy()
	return position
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

function SpawnService.Start()
	generatePoints()
	local points = #CollectionService:GetTagged("CreatureSpawnPoint")
	log:info(`{points} pontos de spawn`)
	fill()
	task.spawn(function()
		while true do
			task.wait(1)
			fill()
		end
	end)
end

return SpawnService
