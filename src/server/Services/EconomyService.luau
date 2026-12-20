--!strict
-- Economia (GDD §5): Moedas de Ouro e estoque de comida. Servidor decide tudo.
--   Ouro: ganhar (derrotar, vender criatura), gastar (Mercado). Comida: dar, tirar, comprar.
--   Remotes: BuyFood(foodId, quantidade), SellCreature(creatureId).

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Formulas = require(Shared.Util.Formulas)
local Guard = require(script.Parent.Parent.Lib.Guard)
local Remote = require(script.Parent.Parent.Lib.Remote)
local Events = require(script.Parent.Parent.Lib.Events)
local DataService = require(script.Parent.DataService)
local SyncService = require(script.Parent.SyncService)

local EconomyService = {}

local function validCost(cost: number): boolean
	return type(cost) == "number" and cost == cost and cost >= 0 and cost ~= math.huge
end

function EconomyService.addGold(player: Player, amount: number)
	local data = DataService.get(player)
	if not data or not validCost(amount) then
		return
	end
	amount = math.floor(amount)
	data.Gold += amount
	data.Stats.TotalGold += amount
	SyncService.push(player)
	Events.GoldChanged:Fire(player, data.Gold, amount)
end

-- Debita se houver saldo. Retorna true se debitou. Sem yields: atômico.
function EconomyService.trySpend(data: any, cost: number): boolean
	if not validCost(cost) or data.Gold < cost then
		return false
	end
	data.Gold -= cost
	return true
end

function EconomyService.foodCount(data: any, foodId: string): number
	return data.Food[foodId] or 0
end

-- Dá comida respeitando o limite da pilha. Retorna quanto entrou de fato.
function EconomyService.grantFood(player: Player, foodId: string, amount: number): number
	local data = DataService.get(player)
	if not data or not Config.Food.ById[foodId] then
		return 0
	end
	local have = data.Food[foodId] or 0
	local added = math.clamp(math.floor(amount), 0, Config.Food.StackLimit - have)
	if added > 0 then
		data.Food[foodId] = have + added
		SyncService.push(player)
	end
	return added
end

-- Tira 1 comida. Retorna true se tirou.
function EconomyService.takeFood(player: Player, foodId: string): boolean
	local data = DataService.get(player)
	local have = data and data.Food[foodId] or 0
	if not data or have <= 0 then
		return false
	end
	data.Food[foodId] = if have > 1 then have - 1 else nil
	SyncService.push(player)
	return true
end

local function buyFood(player: Player, rawId: unknown, rawQty: unknown)
	local foodId = Guard.string(rawId, 16)
	local qty = Guard.finite(rawQty)
	local data = DataService.get(player)
	local item = foodId and Config.Food.ById[foodId]
	if not data or not item or not item.Price or not qty then
		return
	end
	qty = math.clamp(math.floor(qty), 1, 10)
	local room = Config.Food.StackLimit - (data.Food[item.Id] or 0)
	qty = math.min(qty, room)
	if qty <= 0 then
		SyncService.notify(player, "n.foodFull", nil, "error")
		return
	end
	local cost = item.Price * qty
	if not EconomyService.trySpend(data, cost) then
		SyncService.notify(player, "n.noGold", nil, "error")
		SyncService.fx(player, "PurchaseFailed")
		return
	end
	data.Food[item.Id] = (data.Food[item.Id] or 0) + qty
	data.Stats.Bought = (data.Stats.Bought or 0) + qty
	SyncService.push(player)
	SyncService.fx(player, "FoodBought", { FoodId = item.Id, Amount = qty, Cost = cost })
	Events.GoldChanged:Fire(player, data.Gold, -cost)
end

local function sellCreature(player: Player, rawId: unknown)
	local id = Guard.creatureId(rawId)
	local data = DataService.get(player)
	local rec = id and data and data.Creatures[id]
	if not data or not rec or not id then
		return
	end
	if rec.Favorite then
		SyncService.notify(player, "n.favLocked", nil, "error") -- favorito não vende (tire a estrela antes)
		return
	end
	if rec.Protected or table.find(data.Equipped, id) then
		SyncService.notify(player, "n.cantSell", nil, "error")
		return
	end
	local price = Formulas.sellPrice(rec)
	data.Creatures[id] = nil
	data.Gold += price
	data.Stats.TotalGold += price
	data.Stats.Sold += 1
	SyncService.push(player)
	SyncService.fx(player, "CreatureSold", { Species = rec.Species, Amount = price })
	Events.GoldChanged:Fire(player, data.Gold, price)
	Events.CreatureSold:Fire(player, id, rec.Species, price)
end

function EconomyService.Start()
	Remote.on("BuyFood", { capacity = 6, refill = 3 }, buyFood)
	Remote.on("SellCreature", { capacity = 6, refill = 3 }, sellCreature)
end

return EconomyService
