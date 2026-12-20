--!strict
-- Laboratório de Fusão: gacha (Config/Lab, dono 20/12/2026). Servidor decide tudo.
-- Pedido: LabFuse(idA, idB). Valida: perto do console (tag Config.Lab.Tag), fora de luta/captura,
-- recarga, os dois do jogador e diferentes, nível ≥ MinLevel, nada protegido/favorito, Núcleo e
-- essência. Resultado (atômico, sem yields): os pais somem, nasce o sorteado, Fx "LabFusion" para todos
-- (a cutscene do dono é pulável; os outros veem a máquina). Também solta Núcleos (chefe/raros).

local HttpService = game:GetService("HttpService")
local CollectionService = game:GetService("CollectionService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Formulas = require(Shared.Util.Formulas)
local Log = require(Shared.Util.Log)
local Remote = require(script.Parent.Parent.Lib.Remote)
local Guard = require(script.Parent.Parent.Lib.Guard)
local Events = require(script.Parent.Parent.Lib.Events)
local DataService = require(script.Parent.DataService)
local SyncService = require(script.Parent.SyncService)
local FollowerService = require(script.Parent.FollowerService)
local TeamService = require(script.Parent.TeamService)

local log = Log.new("LabService")
local Lab = Config.Lab
local LabService = {}
local rng = Random.new()
local last: { [Player]: number } = {}

local function console(player: Player): BasePart?
	local root = Guard.root(player)
	if not root then return nil end
	for _, tagged in CollectionService:GetTagged(Lab.Tag) do
		local part = if tagged:IsA("BasePart") then tagged elseif tagged:IsA("Model") then tagged.PrimaryPart else nil
		if part and part:IsDescendantOf(workspace) and (part.Position - root.Position).Magnitude <= Lab.Range then
			return part
		end
	end
	return nil
end

local function busy(player: Player): boolean
	if player:GetAttribute("BattleTarget") ~= nil or player:GetAttribute("TamerDown") or player:GetAttribute("PortalTravel") then
		return true
	end
	local CaptureService = require(script.Parent.CaptureService) :: any
	return CaptureService.isCapturing(player)
end

function LabService.cores(data: any): number
	return data and data.Materials and data.Materials[Lab.Core] or 0
end

function LabService.grantCore(player: Player, n: number): number
	local data = DataService.get(player)
	if not data or n <= 0 then return 0 end
	data.Materials = data.Materials or {}
	local before = data.Materials[Lab.Core] or 0
	local after = math.min(Lab.CoreMax, before + n)
	data.Materials[Lab.Core] = after
	local got = after - before
	if got > 0 then
		SyncService.fx(player, "CoreFound", { N = after, Got = got }) -- o cliente avisa e faz o efeito
		SyncService.push(player)
	end
	return got
end

-- Vitória sobre um selvagem: o chefe sempre solta; Raro ou melhor tem chance.
function LabService.onVictory(player: Player, rarity: string, boss: boolean)
	if boss then
		LabService.grantCore(player, Lab.CoreDrop.Boss)
	elseif Lab.RareTiers[rarity] and rng:NextNumber() < Lab.CoreDrop.RareChance then
		LabService.grantCore(player, 1)
	end
end

-- Valida sem mexer. Devolve a chave do erro ou nil.
local function check(data: any, a: string, b: string): string?
	if a == b then return "lab.err.same" end
	local ra, rb = data.Creatures[a], data.Creatures[b]
	if not ra or not rb then return "lab.err.missing" end
	if (ra.Level or 1) < Lab.MinLevel or (rb.Level or 1) < Lab.MinLevel then return "lab.err.level" end
	if ra.Protected or rb.Protected then return "lab.err.protected" end
	if ra.Favorite or rb.Favorite then return "n.favLocked" end
	if LabService.cores(data) < 1 then return "lab.err.core" end
	local cost = Lab.Cost[Lab.highest(Formulas.rarityOf(ra), Formulas.rarityOf(rb))] or 0
	if (data.Gold or 0) < cost then return "lab.err.gold" end
	return nil
end

-- Sorteio: raridade pelas odds efetivas, depois espécie (mesmo elemento dos pais pesa mais).
local function roll(ra: any, rb: any): string
	local list = Config.Species.List
	local odds = Lab.odds(list, Lab.highest(Formulas.rarityOf(ra), Formulas.rarityOf(rb)))
	local total = 0
	for _, w in odds do total += w end
	local pick = rng:NextNumber() * total
	local tier = "Common"
	for _, t in Lab.Tiers do
		local w = odds[t]
		if w then
			tier = t
			pick -= w
			if pick <= 0 then break end
		end
	end
	local pool = Lab.pool(list, tier)
	local ea, eb = Formulas.elementOf(ra), Formulas.elementOf(rb)
	local weights, sum = {}, 0
	for i, id in pool do
		local el = Config.Species.ById[id].Element
		weights[i] = if el == ea or el == eb then Lab.ElementWeight else 1
		sum += weights[i]
	end
	pick = rng:NextNumber() * sum
	for i, id in pool do
		pick -= weights[i]
		if pick <= 0 then return id end
	end
	return pool[#pool] or ra.Species
end

local function fuse(player: Player, rawA: unknown, rawB: unknown)
	local a, b = Guard.creatureId(rawA), Guard.creatureId(rawB)
	local data = DataService.get(player)
	if not a or not b or not data then return end
	local now = os.clock()
	if now - (last[player] or -math.huge) < Lab.Cooldown then return end
	if busy(player) then
		SyncService.notify(player, "lab.err.busy", nil, "error")
		return
	end
	local machine = console(player)
	if not machine then
		SyncService.notify(player, "lab.err.far", nil, "error")
		return
	end
	local err = check(data, a, b)
	if err then
		SyncService.notify(player, err, { n = Lab.MinLevel }, "error")
		return
	end

	-- Daqui até o push não há yield.
	last[player] = now
	local ra, rb = data.Creatures[a], data.Creatures[b]
	local cost = Lab.Cost[Lab.highest(Formulas.rarityOf(ra), Formulas.rarityOf(rb))] or 0
	data.Gold -= cost
	data.Materials[Lab.Core] -= 1
	if data.Materials[Lab.Core] <= 0 then data.Materials[Lab.Core] = nil end
	local species = roll(ra, rb)
	local parents = {}
	for _, id in { a, b } do
		local rec = data.Creatures[id]
		table.insert(parents, { Species = rec.Species, Element = rec.Element, Size = rec.Size, Stage = rec.Stage, Level = rec.Level })
		data.Creatures[id] = nil
		local slot = table.find(data.Equipped, id)
		if slot then table.remove(data.Equipped, slot) end
	end
	-- Potencial: sorteado, mas nunca abaixo do melhor dos pais em cada atributo.
	local potential = Config.Attributes.roll(rng)
	for key, v in potential do
		local pa = ra.Potential and ra.Potential[key] or 0
		local pb = rb.Potential and rb.Potential[key] or 0
		potential[key] = math.max(v, pa, pb)
	end
	local id = HttpService:GenerateGUID(false)
	local size = if rng:NextNumber() < 0.1 then "Colossal" else "Normal"
	local level = math.clamp(math.floor(((ra.Level or 1) + (rb.Level or 1)) / 2), 1, Config.Levels.Max)
	data.Creatures[id] = {
		Species = species, Element = nil, Size = size, Protected = false, At = os.time(),
		Level = level, Xp = 0, Stars = 1, Potential = potential, Fused = true,
		-- Já nasce no estágio do nível (a cutscene da fusão mostra a forma final; sem evolução logo depois).
		Stage = Config.Evolution.target(species, level, 1),
	}
	local entry = data.Bestiary[species]
	local isNew = entry == nil or (entry.Count or 0) == 0
	if not entry then
		entry = { Count = 0, Variants = {} }
		data.Bestiary[species] = entry
	end
	entry.Count += 1
	entry.Variants[`{Config.Species.ById[species].Element}|{size}`] = true
	data.Fusions[species] = (data.Fusions[species] or 0) + 1
	data.Stats.LabFusions = (data.Stats.LabFusions or 0) + 1
	if #data.Equipped < Config.Combat.TeamSize then
		table.insert(data.Equipped, id)
	end

	FollowerService.refresh(player)
	TeamService.refresh(player)
	SyncService.push(player)
	Events.GoldChanged:Fire(player, data.Gold, -cost)
	SyncService.fxAll("LabFusion", {
		UserId = player.UserId,
		CreatureId = id,
		Species = species,
		Rarity = Config.Species.ById[species].Rarity,
		Size = size,
		Level = level,
		Stage = data.Creatures[id].Stage,
		IsNew = isNew,
		Parents = parents,
		Machine = machine.Position,
	})
	log:info(`{player.UserId} fusão: {ra.Species}+{rb.Species} → {species}`)
end

function LabService.Start()
	Remote.on("LabFuse", { capacity = 2, refill = 0.5 }, fuse)
	game:GetService("Players").PlayerRemoving:Connect(function(player)
		last[player] = nil
	end)
end

return LabService
