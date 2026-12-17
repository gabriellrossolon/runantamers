--!strict
-- Fórmulas compartilhadas. O servidor usa para decidir; o cliente só para exibir.

local Config = require(script.Parent.Parent.Config)

local Species = Config.Species
local Rarities = Config.Rarities
local Variants = Config.Variants
local Biomes = Config.Biomes

export type CreatureRecord = {
	Species: string,
	Mutation: string,
	Size: string,
	Protected: boolean?,
	At: number?,
}

-- Forma mínima de perfil usada pelas fórmulas (servidor = perfil real; cliente = snapshot).
export type ProfileLike = {
	Creatures: { [string]: CreatureRecord },
	Equipped: { string },
}

local Formulas = {}

function Formulas.hitsNeeded(resistance: number, power: number): number
	return math.max(1, math.ceil(resistance / math.max(power, 1)))
end

-- Força da criatura (base do dano). Raridade × bioma × mutação × tamanho.
function Formulas.creatureStrength(rec: CreatureRecord): number
	local sp = Species.ById[rec.Species]
	if not sp then
		return 0
	end
	local rarity = Rarities[sp.Rarity]
	local biome = Biomes[sp.Biome]
	local biomeMult = if biome then biome.Power else 1
	local mut = Variants.MutationById[rec.Mutation]
	local size = Variants.SizeById[rec.Size]
	return rarity.BaseStrength * biomeMult * (if mut then mut.Multiplier else 1) * (if size then size.Multiplier else 1)
end


-- Força somada do time (requisito de portais na E2).
function Formulas.teamStrength(profile: ProfileLike): number
	local total = 0
	for _, id in profile.Equipped do
		local rec = profile.Creatures[id]
		if rec then
			total += Formulas.creatureStrength(rec)
		end
	end
	return total
end

-- Batalha (GDD §2b). Poder = dano/s do ataque básico da criatura em campo.
function Formulas.creaturePower(rec: CreatureRecord): number
	return Formulas.creatureStrength(rec) * Config.Combat.PowerPerRate
end

function Formulas.creatureMaxHp(rec: CreatureRecord): number
	local sp = Species.ById[rec.Species]
	if not sp then
		return 100
	end
	local biome = Biomes[sp.Biome]
	local size = Variants.SizeById[rec.Size]
	local base = Config.Combat.CreatureHpByRarity[sp.Rarity] or 100
	return math.floor(base * (if biome then biome.Power else 1) * (if size then size.Multiplier else 1))
end

local function biomeMult(biomeId: string): number
	local biome = Biomes[biomeId]
	return if biome then biome.Power else 1
end

function Formulas.wildMaxHp(speciesId: string, sizeId: string, biomeId: string): number
	local sp = Species.ById[speciesId]
	local base = sp and Config.Combat.HpByRarity[sp.Rarity] or 60
	local size = Variants.SizeById[sizeId]
	return math.floor(base * biomeMult(biomeId) * (if size then size.Multiplier else 1))
end

function Formulas.defeatReward(speciesId: string, mutationId: string, biomeId: string): number
	local sp = Species.ById[speciesId]
	local base = sp and Config.Combat.DefeatReward[sp.Rarity] or 10
	local mut = Variants.MutationById[mutationId]
	return math.floor(base * biomeMult(biomeId) * (if mut then mut.Multiplier else 1))
end

-- Time fixo (GDD §2b): 3 criaturas.
function Formulas.slots(_profile: ProfileLike?): number
	return Config.Combat.TeamSize
end

function Formulas.isBiomeOpen(biomeId: string): boolean
	local biome = Biomes[biomeId]
	return biome ~= nil and biome.Open
end

-- Preço de venda (ouro). 0 = não vende.
function Formulas.sellPrice(rec: CreatureRecord): number
	local sp = Species.ById[rec.Species]
	if not sp then
		return 0
	end
	local base = Config.Economy.SellPrice[sp.Rarity] or 0
	local mut = Variants.MutationById[rec.Mutation]
	return math.floor(base * (if mut then mut.Multiplier else 1))
end

-- Gosto da espécie por um tipo de comida: "Love" | "Like" | "Dislike".
function Formulas.taste(speciesId: string, foodType: string): string
	local sp = Species.ById[speciesId]
	if not sp then
		return "Like"
	end
	if sp.Tastes.Love == foodType then
		return "Love"
	elseif sp.Tastes.Dislike == foodType then
		return "Dislike"
	end
	return "Like"
end

-- Minigame de alimentar (GDD §4): multiplicador da janela de acerto e rodadas extras.
-- Qualidade só ajuda: ideal = mín(índice da raridade, 4); cada nível acima soma, abaixo tira até o piso.
function Formulas.feedModifiers(speciesId: string, foodId: string): (number, number, string)
	local Food = Config.Food
	local item = Food.ById[foodId]
	local sp = Species.ById[speciesId]
	if not item or not sp then
		return 1, 0, "Like"
	end
	local taste = Formulas.taste(speciesId, item.Type)
	local t = Food.Taste[taste]
	local ideal = math.min(Rarities[sp.Rarity].Index, 4)
	local q = math.max(Food.QualityWindowFloor, 1 + (item.Quality - ideal) * Food.QualityWindowStep)
	return t.Window * q, t.Rounds, taste
end

-- Posição do indicador (0..1) em onda triangular a partir do início da sessão.
function Formulas.indicator(now: number, startTime: number, period: number): number
	local p = ((now - startTime) % period) / period
	return if p < 0.5 then p * 2 else 2 - p * 2
end

-- Sorteio por peso a partir de lista {Id, Weight}.
function Formulas.pickWeighted<T>(items: { T }, weightOf: (T) -> number, roll01: number): T
	local total = 0
	for _, item in items do
		total += math.max(weightOf(item), 0)
	end
	local target = roll01 * total
	for _, item in items do
		target -= math.max(weightOf(item), 0)
		if target < 0 then
			return item
		end
	end
	return items[#items]
end

-- Ordena IDs de criaturas: equipadas primeiro, depois mais fortes.
function Formulas.sortedCreatureIds(profile: ProfileLike): { string }
	local equipped = {}
	for _, id in profile.Equipped do
		equipped[id] = true
	end
	local ids = {}
	for id in profile.Creatures do
		table.insert(ids, id)
	end
	table.sort(ids, function(a, b)
		local ea, eb = equipped[a] == true, equipped[b] == true
		if ea ~= eb then
			return ea
		end
		local ra, rb = Formulas.creatureStrength(profile.Creatures[a]), Formulas.creatureStrength(profile.Creatures[b])
		if ra ~= rb then
			return ra > rb
		end
		return a < b
	end)
	return ids
end

return Formulas
