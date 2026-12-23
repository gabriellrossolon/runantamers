--!strict
-- Inventário de criaturas: concessão única com ID, bestiário, equipar/desequipar com validação de vagas.

local HttpService = game:GetService("HttpService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Formulas = require(Shared.Util.Formulas)
local Remote = require(script.Parent.Parent.Lib.Remote)
local Guard = require(script.Parent.Parent.Lib.Guard)
local DataService = require(script.Parent.DataService)
local SyncService = require(script.Parent.SyncService)
local FollowerService = require(script.Parent.FollowerService)
local TeamService = require(script.Parent.TeamService)
local Events = require(script.Parent.Parent.Lib.Events)

local InventoryService = {}

function InventoryService.count(data: any): number
	local n = 0
	for _ in data.Creatures do
		n += 1
	end
	return n
end

function InventoryService.isFull(data: any): boolean
	return InventoryService.count(data) >= Config.Economy.InventoryLimit
end

-- Concede uma criatura. Retorna (id, novaEspécie) ou nil se inventário cheio.
-- Sem yields: chamado dentro da finalização atômica da captura.
-- variant = elemento da variante (Config/Variants) ou nil; level = nível em que foi encontrada.
local potentialRng = Random.new()

function InventoryService.grant(player: Player, species: string, variant: string?, size: string, level: number?, stars: number?): (string?, boolean)
	local data = DataService.get(player)
	if not data or InventoryService.isFull(data) then
		return nil, false
	end
	local id = HttpService:GenerateGUID(false)
	data.Creatures[id] = {
		Species = species, Element = variant, Size = size, Protected = false, At = os.time(),
		Level = math.clamp(math.floor(level or 1), 1, Config.Levels.Max), Xp = 0,
		Stars = math.min(Config.Stars.clamp(stars), Config.Stars.WildMax),
		Potential = Config.Attributes.roll(potentialRng), -- Potencial Natural (MVP §10): revelado ao domar
	}

	local entry = data.Bestiary[species]
	-- Entrada pode existir só com gostos descobertos (Count 0): ainda conta como espécie nova.
	local isNew = entry == nil or (entry.Count or 0) == 0
	if not entry then
		entry = { Count = 0, Variants = {} }
		data.Bestiary[species] = entry
	end
	entry.Count += 1
	entry.Variants[`{variant or Config.Species.ById[species].Element}|{size}`] = true
	data.Stats.Captures += 1

	SyncService.push(player)
	Events.CreatureCaptured:Fire(player, id, species, variant, size, isNew)
	return id, isNew
end

-- Runan nascido de ovo (Config.Eggs): Nv. 1, 1★, 1º estágio; tamanho e variante vêm do sorteio do ovo.
-- Não conta como captura (estatística e eventos de domar ficam de fora). protected = ovo do tutorial.
function InventoryService.grantHatched(player: Player, species: string, variant: string?, size: string, protected: boolean?): (string?, boolean)
	local data = DataService.get(player)
	if not data or not Config.Species.ById[species] or not Config.Variants.SizeById[size] then
		return nil, false
	end
	if not protected and InventoryService.isFull(data) then
		return nil, false
	end
	if variant ~= nil and not Config.Variants.find(species, variant) then
		variant = nil
	end
	local id = HttpService:GenerateGUID(false)
	data.Creatures[id] = {
		Species = species, Element = variant, Size = size, Protected = protected == true, At = os.time(),
		Level = 1, Xp = 0, Stars = 1, Potential = Config.Attributes.roll(potentialRng),
	}
	local entry = data.Bestiary[species]
	local isNew = entry == nil or (entry.Count or 0) == 0
	if not entry then
		entry = { Count = 0, Variants = {} }
		data.Bestiary[species] = entry
	end
	entry.Count += 1
	entry.Variants[`{variant or Config.Species.ById[species].Element}|{size}`] = true
	return id, isNew
end

-- Parceiro inicial (não conta como captura no tutorial).
function InventoryService.grantStarter(player: Player, species: string): string?
	local data = DataService.get(player)
	if not data or not Config.Species.ById[species] then
		return nil
	end
	local id = HttpService:GenerateGUID(false)
	data.Creatures[id] = { Species = species, Size = "Normal", Protected = true, At = os.time(), Level = 1, Xp = 0, Stars = 1, Potential = Config.Attributes.roll(potentialRng) }
	data.Bestiary[species] = data.Bestiary[species] or { Count = 1, Variants = { [`{Config.Species.ById[species].Element}|Normal`] = true } }
	return id
end

local function isEquipped(data: any, id: string): number?
	return table.find(data.Equipped, id)
end

-- Troca o time inteiro de uma vez (arrastar e soltar, presets). Ordem importa: 1º = líder.
local function applyTeam(player: Player, data: any, ids: { string }, fx: string?)
	local before = {}
	for _, id in data.Equipped do before[id] = true end
	data.Equipped = ids
	FollowerService.refresh(player)
	SyncService.push(player)
	TeamService.refresh(player)
	for _, id in ids do
		if not before[id] then Events.CreatureEquipped:Fire(player, id) end
	end
	for id in before do
		if not table.find(ids, id) then Events.CreatureUnequipped:Fire(player, id) end
	end
	SyncService.fx(player, fx or "TeamSet", { Ids = ids })
end

-- Lista vinda do cliente: só ids próprios, sem repetir, até o limite de vagas.
local function cleanTeam(data: any, raw: unknown): { string }?
	if type(raw) ~= "table" then
		return nil
	end
	local ids, used = {}, {}
	for i = 1, Formulas.slots(data) do
		local id = Guard.creatureId((raw :: any)[i])
		if id then
			if not data.Creatures[id] or used[id] then
				return nil
			end
			used[id] = true
			table.insert(ids, id)
		elseif (raw :: any)[i] ~= nil then
			return nil
		end
	end
	return ids
end

-- Time não muda no meio de uma luta (o servidor da luta usa a ordem do time).
local function locked(player: Player): boolean
	return player:GetAttribute("BattleTarget") ~= nil
end

local function setTeam(player: Player, raw: unknown)
	local data = DataService.get(player)
	local ids = data and cleanTeam(data, raw)
	if not data or not ids then
		return
	end
	if locked(player) then
		SyncService.notify(player, "n.teamLocked", nil, "error")
		return
	end
	if #ids == 0 then
		SyncService.notify(player, "n.teamEmpty", nil, "error")
		SyncService.push(player) -- devolve o estado certo para a tela
		return
	end
	applyTeam(player, data, ids)
end

local function teamPreset(player: Player, rawAction: unknown, rawIndex: unknown)
	local data = DataService.get(player)
	local action = Guard.oneOf(rawAction, { "Save", "Load" })
	local index = Guard.finite(rawIndex)
	if not data or not action or not index or index % 1 ~= 0 or index < 1 or index > Config.Combat.TeamPresets then
		return
	end
	data.TeamPresets = data.TeamPresets or {}
	if action == "Save" then
		if #data.Equipped == 0 then
			return
		end
		data.TeamPresets[index] = table.clone(data.Equipped)
		SyncService.push(player)
		SyncService.fx(player, "PresetSaved", { Index = index })
		return
	end
	if locked(player) then
		SyncService.notify(player, "n.teamLocked", nil, "error")
		return
	end
	local ids = cleanTeam(data, data.TeamPresets[index] or {})
	if not ids or #ids == 0 then
		return
	end
	applyTeam(player, data, ids, "PresetLoaded")
end

-- Favorito (estrela no Estábulo): só marca; protege de venda e de virar material de fusão.
local function favorite(player: Player, rawId: unknown, rawOn: unknown)
	local id = Guard.creatureId(rawId)
	local data = DataService.get(player)
	local rec = id and data and data.Creatures[id]
	if not rec or type(rawOn) ~= "boolean" then
		return
	end
	rec.Favorite = if rawOn then true else nil
	SyncService.push(player)
	SyncService.fx(player, "Favorited", { CreatureId = id, On = rawOn })
end

-- Domou e o time tem vaga: já entra no time (QoL, pedido do dono 20/12/2026).
function InventoryService.autoEquip(player: Player, id: string): boolean
	local data = DataService.get(player)
	if not data or not data.Creatures[id] or isEquipped(data, id) or #data.Equipped >= Formulas.slots(data) then
		return false
	end
	local ids = table.clone(data.Equipped)
	table.insert(ids, id)
	applyTeam(player, data, ids, "AutoEquipped")
	return true
end

local function equip(player: Player, rawId: unknown)
	local id = Guard.creatureId(rawId)
	local data = DataService.get(player)
	if not id or not data then
		return
	end
	local rec = data.Creatures[id]
	if not rec or isEquipped(data, id) then
		return
	end
	if #data.Equipped >= Formulas.slots(data) then
		SyncService.notify(player, "n.slotsFull", nil, "error")
		return
	end
	table.insert(data.Equipped, id)
	FollowerService.refresh(player)
	SyncService.push(player)
	SyncService.fx(player, "Equipped", { CreatureId = id })
	TeamService.refresh(player) -- cartas do time no HUD na hora
	Events.CreatureEquipped:Fire(player, id)
	SyncService.notify(player, "n.equipped", { name = rec.Species }, "success")
end

local function unequip(player: Player, rawId: unknown)
	local id = Guard.creatureId(rawId)
	local data = DataService.get(player)
	if not id or not data then
		return
	end
	local index = isEquipped(data, id)
	if not index then
		return
	end
	table.remove(data.Equipped, index)
	FollowerService.refresh(player)
	SyncService.push(player)
	SyncService.fx(player, "Unequipped", { CreatureId = id })
	TeamService.refresh(player)
	Events.CreatureUnequipped:Fire(player, id)
end

function InventoryService.Start()
	Remote.on("Equip", { capacity = 6, refill = 3 }, equip)
	Remote.on("Unequip", { capacity = 6, refill = 3 }, unequip)
	Remote.on("SetTeam", { capacity = 6, refill = 3 }, setTeam)
	Remote.on("Favorite", { capacity = 8, refill = 4 }, favorite)
	Remote.on("TeamPreset", { capacity = 4, refill = 2 }, teamPreset)
end

return InventoryService
