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
function InventoryService.grant(player: Player, species: string, mutation: string, size: string): (string?, boolean)
	local data = DataService.get(player)
	if not data or InventoryService.isFull(data) then
		return nil, false
	end
	local id = HttpService:GenerateGUID(false)
	data.Creatures[id] = { Species = species, Mutation = mutation, Size = size, Protected = false, At = os.time() }

	local entry = data.Bestiary[species]
	-- Entrada pode existir só com gostos descobertos (Count 0): ainda conta como espécie nova.
	local isNew = entry == nil or (entry.Count or 0) == 0
	if not entry then
		entry = { Count = 0, Variants = {} }
		data.Bestiary[species] = entry
	end
	entry.Count += 1
	entry.Variants[`{mutation}|{size}`] = true
	data.Stats.Captures += 1

	SyncService.push(player)
	Events.CreatureCaptured:Fire(player, id, species, mutation, size, isNew)
	return id, isNew
end

-- Parceiro inicial (não conta como captura no tutorial).
function InventoryService.grantStarter(player: Player, species: string): string?
	local data = DataService.get(player)
	if not data or not Config.Species.ById[species] then
		return nil
	end
	local id = HttpService:GenerateGUID(false)
	data.Creatures[id] = { Species = species, Mutation = "Normal", Size = "Normal", Protected = true, At = os.time() }
	data.Bestiary[species] = data.Bestiary[species] or { Count = 1, Variants = { ["Normal|Normal"] = true } }
	return id
end

local function isEquipped(data: any, id: string): number?
	return table.find(data.Equipped, id)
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
end

return InventoryService
