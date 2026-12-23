--!strict
-- Ninhos de ovos na Floresta (Rework dos Ovos, dono 22/12/2026; Config.Eggs.Nests).
--   * Pessoais: cada jogador tem os seus (até Nests.Active), e só ele vê (fx "Nests").
--   * Já estão lá quando ele entra no bioma, em pontos SORTEADOS a cada entrada (nunca fixos).
--   * Pegou: o ovo vai para a bolsa (EggService.grantEgg) e aquele ninho só volta depois de
--     Nests.Cooldown (salvo no perfil, então sair e entrar de novo não gera ovo).
--   * O tipo do ovo vem da região onde o ninho caiu (ForestZones.habitat → Nests.ByZone).

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Log = require(Shared.Util.Log)
local Remote = require(script.Parent.Parent.Lib.Remote)
local Guard = require(script.Parent.Parent.Lib.Guard)
local DataService = require(script.Parent.DataService)
local SyncService = require(script.Parent.SyncService)
local EggService = require(script.Parent.EggService)

local log = Log.new("NestService")
local N = Config.Eggs.Nests
local Forest = Config.ForestZones

local NestService = {}

type Nest = { Position: Vector3, Type: string, Zone: string }
local active: { [Player]: { [number]: Nest } } = {}
local rng = Random.new()

local CENTER_Z = 144 -- centro do mapa da Floresta (ForestZones.at)
local REACH = 700

local function inForest(player: Player): boolean
	return player:GetAttribute("World") == "Forest"
end

-- Chão bom para um ninho: terreno (não telhado, pedra ou galho), sem água, quase plano, sem nada
-- sólido em cima (tronco, pedra) e longe dos outros ninhos do jogador.
local function findSpot(taken: { Vector3 }): (Vector3?, string?)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = {}
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end
	for _, m in CollectionService:GetTagged("WildCreature") do
		table.insert(ignore, m)
	end
	params.FilterDescendantsInstances = ignore
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	overlap.FilterDescendantsInstances = ignore
	for _ = 1, 80 do
		local angle = rng:NextNumber(0, math.pi * 2)
		local r = math.sqrt(rng:NextNumber()) * REACH
		local x, z = math.cos(angle) * r, CENTER_Z + math.sin(angle) * r
		local zone = Forest.habitat(Vector3.new(x, 0, z))
		if not zone or not N.ByZone[zone] then
			continue
		end
		local hit = workspace:Raycast(Vector3.new(x, 400, z), Vector3.new(0, -800, 0), params)
		if not hit or hit.Instance ~= workspace.Terrain or hit.Material == Enum.Material.Water or hit.Normal.Y < 0.86 then
			continue
		end
		local spot = hit.Position
		local far = true
		for _, other in taken do
			if (other - spot).Magnitude < N.MinSpacing then
				far = false
				break
			end
		end
		if not far then
			continue
		end
		local blocked = false
		for _, part in workspace:GetPartBoundsInRadius(spot + Vector3.new(0, 3.5, 0), 3.2, overlap) do
			if part.CanCollide and part.Transparency < 1 then
				blocked = true
				break
			end
		end
		if not blocked then
			return spot, zone
		end
	end
	return nil, nil
end

local function send(player: Player)
	local list = {}
	for index, nest in active[player] or {} do
		table.insert(list, { Index = index, Position = nest.Position, Type = nest.Type })
	end
	SyncService.fx(player, "Nests", { List = list })
end

-- Preenche os ninhos livres (sem recarga) do jogador que está na Floresta.
local function fill(player: Player)
	local data = DataService.get(player)
	if not data or not inForest(player) then
		return
	end
	local mine = active[player] or {}
	active[player] = mine
	local now = os.time()
	local changed = false
	local taken: { Vector3 } = {}
	for _, nest in mine do
		table.insert(taken, nest.Position)
	end
	for index = 1, N.Active do
		if not mine[index] and (data.Eggs.Nests[tostring(index)] or 0) <= now then
			local spot, zone = findSpot(taken)
			local typeId = spot and Config.Eggs.nestType(zone, rng:NextNumber())
			if spot and zone and typeId then
				mine[index] = { Position = spot, Type = typeId, Zone = zone }
				table.insert(taken, spot)
				changed = true
			end
		end
	end
	if changed then
		send(player)
	end
end

-- Saiu da Floresta: os ninhos não pegos somem (na volta, caem em outros lugares).
local function clear(player: Player)
	if active[player] and next(active[player]) ~= nil then
		active[player] = {}
		send(player)
	end
	active[player] = {}
end

local function take(player: Player, rawIndex: unknown)
	local index = Guard.finite(rawIndex)
	local data = DataService.get(player)
	local nest = index and active[player] and active[player][index]
	local root = Guard.root(player)
	if not data or not index or not nest or not root or (root.Position - nest.Position).Magnitude > N.Range + 3 then
		return
	end
	if not EggService.grantEgg(player, nest.Type, "Nest", nest.Position + Vector3.new(0, 1.2, 0)) then
		return -- bolsa cheia: o ninho fica (o jogador já foi avisado)
	end
	active[player][index] = nil
	data.Eggs.Nests[tostring(index)] = os.time() + N.Cooldown
	log:info(`ninho {index} ({nest.Type}, {nest.Zone}) pego: {player.UserId}`)
	SyncService.fx(player, "NestTaken", { Index = index, Type = nest.Type })
	SyncService.push(player)
end

-- SÓ STUDIO: zera as recargas e refaz os ninhos (Commands.devGrant({ Nests = true })).
function NestService.reset(player: Player)
	local data = DataService.get(player)
	if data then
		data.Eggs.Nests = {}
	end
	clear(player)
	fill(player)
end

function NestService.Start()
	Remote.on("TakeNest", { capacity = 3, refill = 1 }, take)
	local function watch(player: Player)
		active[player] = {}
		player:GetAttributeChangedSignal("World"):Connect(function()
			if inForest(player) then
				fill(player)
			else
				clear(player)
			end
		end)
	end
	for _, p in Players:GetPlayers() do
		watch(p)
	end
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(function(player)
		active[player] = nil
	end)
	DataService.Loaded:Connect(function(player)
		task.defer(fill, player)
	end)
	-- Recarga venceu com o jogador ainda na Floresta: o ninho volta em outro lugar.
	task.spawn(function()
		while true do
			task.wait(20)
			for _, player in Players:GetPlayers() do
				if inForest(player) then
					fill(player)
				end
			end
		end
	end)
end

return NestService
