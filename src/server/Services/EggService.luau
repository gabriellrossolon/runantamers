--!strict
-- Ovo inicial (GDD §3 e §17): o jogador vai ao altar do Jardim dos Ovos e choca o ovo reservado a ele.
-- O sorteio e a concessão acontecem aqui, no pedido (nada se perde se ele sair no meio).
-- A criatura só aparece no time no fim da cena (Config.Eggs.Reveal), para não estragar a revelação.

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Log = require(Shared.Util.Log)
local Remote = require(script.Parent.Parent.Lib.Remote)
local DataService = require(script.Parent.DataService)
local SyncService = require(script.Parent.SyncService)
local FollowerService = require(script.Parent.FollowerService)
local TeamService = require(script.Parent.TeamService)
local InventoryService = require(script.Parent.InventoryService)

local log = Log.new("EggService")

type EggDef = typeof(Config.Eggs.Starter)

local EggService = {}

local hatching: { [Player]: boolean } = {}
local rng = Random.new()

function EggService.altarPosition(): Vector3?
	local world = workspace:FindFirstChild("World")
	local hub = world and world:FindFirstChild("Hub")
	local shrine = hub and hub:FindFirstChild("Shrine")
	local altar = shrine and shrine:FindFirstChild("Altar")
	return if altar and altar:IsA("Model") then altar:GetPivot().Position else nil
end

-- Sorteia a espécie do ovo pelo peso da raridade de cada uma.
function EggService.roll(egg: EggDef?, random: Random?): string
	local def = egg or Config.Eggs.Starter
	local r = random or rng
	local total = 0
	for _, species in def.Pool do
		total += def.RarityWeights[Config.Species.ById[species].Rarity] or 0
	end
	local pick = r:NextNumber(0, total)
	for _, species in def.Pool do
		pick -= def.RarityWeights[Config.Species.ById[species].Rarity] or 0
		if pick <= 0 then
			return species
		end
	end
	return def.Pool[#def.Pool]
end

local function hatch(player: Player)
	local data = DataService.get(player)
	if not data or data.Starter ~= "Egg" or hatching[player] then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local altar = EggService.altarPosition()
	if not root or not altar or (root.Position - altar).Magnitude > Config.Eggs.AltarRange then
		return
	end
	local species = EggService.roll()
	local id = InventoryService.grantStarter(player, species)
	if not id then
		return
	end
	hatching[player] = true
	data.Starter = "Hatched"
	table.insert(data.Equipped, id)
	local rarity = Config.Species.ById[species].Rarity
	log:info(`ovo chocado: {player.UserId} -> {species} ({rarity})`)
	SyncService.fxAll("EggHatch", {
		UserId = player.UserId,
		Species = species,
		Rarity = rarity,
		CreatureId = id,
		Reveal = Config.Eggs.Reveal,
	})
	local token = id
	task.delay(Config.Eggs.Reveal, function()
		hatching[player] = nil
		local now = DataService.get(player)
		if player.Parent and now and now.Creatures[token] then
			FollowerService.refresh(player)
			TeamService.refresh(player)
			SyncService.push(player)
		end
	end)
end

-- Ancião do tutorial: onde ele está (NPC "Anciao" da vila).
function EggService.elderPosition(): Vector3?
	local world = workspace:FindFirstChild("World")
	local hub = world and world:FindFirstChild("Hub")
	local npcs = hub and hub:FindFirstChild("NPCs")
	local elder = npcs and npcs:FindFirstChild("Anciao")
	return if elder and elder:IsA("Model") then elder:GetPivot().Position else nil
end

-- Fim da conversa com o Ancião: o ovo vai para a bolsa do jogador (Gift -> Egg).
local function takeEgg(player: Player)
	local data = DataService.get(player)
	if not data or data.Starter ~= "Gift" then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local elder = EggService.elderPosition()
	if not root or not elder or (root.Position - elder).Magnitude > Config.Eggs.ElderRange then
		return
	end
	data.Starter = "Egg"
	log:info(`ovo entregue pelo Ancião: {player.UserId}`)
	SyncService.fx(player, "EggGiven", {})
	SyncService.push(player)
end

-- SÓ STUDIO (DevReset): libera um novo pedido na hora, mesmo no meio da cena anterior.
function EggService.forget(player: Player)
	hatching[player] = nil
end

function EggService.Start()
	Remote.on("HatchEgg", { capacity = 2, refill = 0.5 }, hatch)
	Remote.on("TakeEgg", { capacity = 2, refill = 0.5 }, takeEgg)
	game:GetService("Players").PlayerRemoving:Connect(function(player)
		hatching[player] = nil
	end)
end

return EggService
