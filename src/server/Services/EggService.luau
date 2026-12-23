--!strict
-- Ovos (Rework, dono 22/12/2026; Config.Eggs). Servidor autoritativo: o cliente só pede.
--   * grantEgg: porta ÚNICA de entrada de ovos na bolsa (Ancião, ninho, drop, loja). Bolsa tem teto.
--   * IncubateEgg(slot, tipo): ovo da bolsa → incubadora física livre e liberada, com o jogador perto.
--     Ends = os.time() + Incubation: o tempo corre com o jogador offline; pronto, espera sem prazo.
--   * HatchEgg(slot): só com o tempo vencido. Sorteia AQUI (Config.Eggs.roll), concede e esvazia a
--     incubadora no mesmo passo (sem yield): nada duplica nem se perde se ele sair no meio da cena.
--   * UnlockIncubator(slot): a próxima incubadora, com nível do Domador + Essência.
--   * BuyEgg(tipo): loja da Mel (Essência). Drops: onVictory (chefe e selvagens).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Log = require(Shared.Util.Log)
local Formulas = require(Shared.Util.Formulas)
local Remote = require(script.Parent.Parent.Lib.Remote)
local Guard = require(script.Parent.Parent.Lib.Guard)
local DataService = require(script.Parent.DataService)
local SyncService = require(script.Parent.SyncService)
local FollowerService = require(script.Parent.FollowerService)
local TeamService = require(script.Parent.TeamService)
local InventoryService = require(script.Parent.InventoryService)
local EconomyService = require(script.Parent.EconomyService)
local Events = require(script.Parent.Parent.Lib.Events)

local log = Log.new("EggService")
local Eggs = Config.Eggs

local EggService = {}

local hatching: { [Player]: boolean } = {}
local rng = Random.new()

local function typeIds(): { string }
	local ids = {}
	for id in Eggs.Types do
		table.insert(ids, id)
	end
	return ids
end
local TYPE_IDS = typeIds()

local function slotIndex(raw: unknown): number?
	local n = Guard.finite(raw)
	if not n or n ~= math.floor(n) or n < 1 or n > #Eggs.Incubators.Unlock then
		return nil
	end
	return n
end

-- Incubadora física (tag Incubator, atributo Slot) no mapa da Cidade.
function EggService.incubator(slot: number): Model?
	for _, inst in CollectionService:GetTagged(Eggs.Incubators.Tag) do
		if inst:IsA("Model") and inst:GetAttribute("Slot") == slot and inst:IsDescendantOf(workspace) then
			return inst
		end
	end
	return nil
end

local function near(player: Player, position: Vector3?, range: number): boolean
	local root = Guard.root(player)
	return root ~= nil and position ~= nil and (root.Position - position).Magnitude <= range
end

local function nearIncubator(player: Player, slot: number): boolean
	local model = EggService.incubator(slot)
	return model ~= nil and near(player, model:GetPivot().Position, Eggs.Incubators.Range)
end

-- Põe um ovo na bolsa. source: "Elder" | "Nest" | "Drop" | "Boss" | "Shop" | "Dev". position: de onde
-- o ovo sai na tela (drop/ninho). Devolve false com a bolsa cheia (avisa o jogador).
function EggService.grantEgg(player: Player, typeId: string, source: string, position: Vector3?): boolean
	local data = DataService.get(player)
	if not data or not Eggs.Types[typeId] then
		return false
	end
	if Eggs.bagCount(data.Eggs.Bag) >= Eggs.BagMax then
		SyncService.notify(player, "egg.n.bagFull", { Max = Eggs.BagMax }, "error")
		return false
	end
	data.Eggs.Bag[typeId] = (data.Eggs.Bag[typeId] or 0) + 1
	log:info(`ovo {typeId} ({source}) -> {player.UserId}`)
	SyncService.fx(player, "EggFound", { Type = typeId, Source = source, Position = position })
	SyncService.push(player)
	return true
end

local function incubate(player: Player, rawSlot: unknown, rawType: unknown)
	local slot = slotIndex(rawSlot)
	local typeId = Guard.oneOf(rawType, TYPE_IDS)
	local data = DataService.get(player)
	if not data or not slot or not typeId then
		return
	end
	local eggs = data.Eggs
	if slot > eggs.Unlocked or eggs.Slots[tostring(slot)] or (eggs.Bag[typeId] or 0) < 1 or not nearIncubator(player, slot) then
		SyncService.fx(player, "EggRefused", { Slot = slot })
		return
	end
	eggs.Bag[typeId] -= 1
	if eggs.Bag[typeId] <= 0 then
		eggs.Bag[typeId] = nil
	end
	local ends = os.time() + Eggs.Types[typeId].Incubation
	eggs.Slots[tostring(slot)] = { Type = typeId, Ends = ends }
	log:info(`incubou {typeId} na {slot}: {player.UserId}`)
	SyncService.fx(player, "EggIncubated", { Slot = slot, Type = typeId, Ends = ends })
	SyncService.push(player)
end

local function hatch(player: Player, rawSlot: unknown)
	local slot = slotIndex(rawSlot)
	local data = DataService.get(player)
	if not data or not slot or hatching[player] then
		return
	end
	local entry = data.Eggs.Slots[tostring(slot)]
	if not entry or os.time() < entry.Ends or not nearIncubator(player, slot) then
		SyncService.fx(player, "EggRefused", { Slot = slot })
		return
	end
	local starter = entry.Type == "Starter"
	if not starter and InventoryService.isFull(data) then
		SyncService.notify(player, "egg.n.stableFull", nil, "error")
		SyncService.fx(player, "EggRefused", { Slot = slot })
		return
	end
	local species, element, size = Eggs.roll(entry.Type, rng)
	local id, isNew = InventoryService.grantHatched(player, species, element, size, starter)
	if not id then
		SyncService.fx(player, "EggRefused", { Slot = slot })
		return
	end
	local rarity = Formulas.rarityOf({ Species = species, Element = element })
	local index = Config.Rarities[rarity].Index
	local full = starter or not data.Eggs.Seen[entry.Type] or index >= Eggs.FullFromIndex
	local reveal = if full then Eggs.Reveal else Eggs.RevealShort
	data.Eggs.Slots[tostring(slot)] = nil
	data.Eggs.Seen[entry.Type] = true
	data.Stats.Hatched = (data.Stats.Hatched or 0) + 1
	if starter and data.Starter ~= "Hatched" then
		data.Starter = "Hatched"
		table.insert(data.Equipped, id)
	end
	hatching[player] = true
	log:info(`chocou {entry.Type} na {slot}: {player.UserId} -> {species} {element or "-"} {size} ({rarity})`)
	SyncService.fxAll("EggHatch", {
		UserId = player.UserId,
		Slot = slot,
		Egg = entry.Type,
		Species = species,
		Element = element,
		Size = size,
		Rarity = rarity,
		CreatureId = id,
		New = isNew,
		Full = full,
		Reveal = reveal,
	})
	-- O Runan só aparece no time no fim da cena, para não estragar a revelação.
	task.delay(reveal, function()
		hatching[player] = nil
		local now = DataService.get(player)
		if not player.Parent or not now or not now.Creatures[id] then
			return
		end
		if starter then
			FollowerService.refresh(player)
			TeamService.refresh(player)
		else
			InventoryService.autoEquip(player, id)
		end
		SyncService.push(player)
	end)
	SyncService.push(player)
end

local function unlock(player: Player, rawSlot: unknown)
	local slot = slotIndex(rawSlot)
	local data = DataService.get(player)
	if not data or not slot then
		return
	end
	local eggs = data.Eggs
	local rule = Eggs.Incubators.Unlock[slot]
	if slot ~= eggs.Unlocked + 1 or not rule or not nearIncubator(player, slot) then
		return
	end
	if (data.Tamer.Level or 1) < rule.Level then
		SyncService.notify(player, "egg.n.needLevel", { Level = rule.Level }, "error")
		SyncService.fx(player, "PurchaseFailed")
		return
	end
	if not EconomyService.trySpend(data, rule.Cost) then
		SyncService.notify(player, "n.noGold", nil, "error")
		SyncService.fx(player, "PurchaseFailed")
		return
	end
	eggs.Unlocked = slot
	log:info(`liberou a incubadora {slot}: {player.UserId}`)
	SyncService.fx(player, "IncubatorUnlocked", { Slot = slot })
	SyncService.push(player)
	Events.GoldChanged:Fire(player, data.Gold, -rule.Cost)
end

local function buy(player: Player, rawType: unknown)
	local typeId = Guard.oneOf(rawType, TYPE_IDS)
	local data = DataService.get(player)
	local def = typeId and Eggs.Types[typeId]
	if not data or not def or not def.Price then
		return
	end
	if Eggs.bagCount(data.Eggs.Bag) >= Eggs.BagMax then
		SyncService.notify(player, "egg.n.bagFull", { Max = Eggs.BagMax }, "error")
		SyncService.fx(player, "PurchaseFailed")
		return
	end
	if not EconomyService.trySpend(data, def.Price) then
		SyncService.notify(player, "n.noGold", nil, "error")
		SyncService.fx(player, "PurchaseFailed")
		return
	end
	data.Stats.Bought = (data.Stats.Bought or 0) + 1
	EggService.grantEgg(player, def.Id, "Shop")
	SyncService.fx(player, "EggBought", { Type = def.Id, Cost = def.Price })
	Events.GoldChanged:Fire(player, data.Gold, -def.Price)
end

-- Vitória sobre um selvagem (CombatService): o chefe PODE soltar (não é garantido); os outros, bem raro.
function EggService.onVictory(player: Player, species: string, variant: string?, rarity: string, boss: boolean, position: Vector3?)
	local D = Eggs.Drops
	if boss then
		if rng:NextNumber() < D.BossChance then
			local typeId = Eggs.pickWeighted(D.Boss, rng:NextNumber())
			if typeId then
				EggService.grantEgg(player, typeId, "Boss", position)
			end
		end
		return
	end
	if rng:NextNumber() >= (D.WildChance[rarity] or 0) then
		return
	end
	local element = Formulas.elementOf({ Species = species, Element = variant })
	EggService.grantEgg(player, Eggs.ByElement[element] or "Forest", "Drop", position)
end

-- Ancião do tutorial: onde ele está (NPC "Anciao" da vila).
function EggService.elderPosition(): Vector3?
	local world = workspace:FindFirstChild("World")
	local hub = world and world:FindFirstChild("Hub")
	local npcs = hub and hub:FindFirstChild("NPCs")
	local elder = npcs and npcs:FindFirstChild("Anciao")
	return if elder and elder:IsA("Model") then elder:GetPivot().Position else nil
end

-- Fim da conversa com o Ancião: o Ovo do Domador vai para a bolsa (Gift -> Egg).
local function takeEgg(player: Player)
	local data = DataService.get(player)
	if not data or data.Starter ~= "Gift" or not near(player, EggService.elderPosition(), Eggs.ElderRange) then
		return
	end
	data.Starter = "Egg"
	data.Eggs.Bag.Starter = (data.Eggs.Bag.Starter or 0) + 1
	log:info(`ovo entregue pelo Ancião: {player.UserId}`)
	SyncService.fx(player, "EggGiven", {})
	SyncService.push(player)
end

-- SÓ STUDIO (DevReset): libera um novo pedido na hora, mesmo no meio da cena anterior.
function EggService.forget(player: Player)
	hatching[player] = nil
end

function EggService.Start()
	Remote.on("HatchEgg", { capacity = 3, refill = 0.5 }, hatch)
	Remote.on("TakeEgg", { capacity = 2, refill = 0.5 }, takeEgg)
	Remote.on("IncubateEgg", { capacity = 4, refill = 1 }, incubate)
	Remote.on("UnlockIncubator", { capacity = 2, refill = 0.5 }, unlock)
	Remote.on("BuyEgg", { capacity = 5, refill = 2 }, buy)
	Players.PlayerRemoving:Connect(function(player)
		hatching[player] = nil
	end)
end

return EggService
