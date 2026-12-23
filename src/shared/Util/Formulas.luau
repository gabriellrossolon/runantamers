--!strict
-- Fórmulas compartilhadas. O servidor usa para decidir; o cliente só para exibir.

local Config = require(script.Parent.Parent.Config)

local Species = Config.Species
local Rarities = Config.Rarities
local Variants = Config.Variants
local Biomes = Config.Biomes

export type CreatureRecord = {
	Species: string,
	Size: string,
	Protected: boolean?,
	At: number?,
	Element: string?, -- variante elemental (Config/Variants); nil = elemento da espécie
	Level: number?, -- Config/Levels (nil = 1)
	Xp: number?, -- XP dentro do nível atual
	Stars: number?, -- Config/Stars, 1..5 (nil = 1)
	Potential: { [string]: number }?, -- Config/Attributes: sorteio 0..1 por atributo (nil = médio)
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

-- Força da criatura (base do dano). Raridade × bioma × tamanho × nível × estrelas.
-- Variante elemental luta na raridade dela (ex.: Mossy Abissal = Raro); antes multiplicava a força por
-- até 5× (Variants.TierMultiplier, que agora só vale para Gold e venda). 21/12/2026.
function Formulas.creatureStrength(rec: CreatureRecord): number
	local sp = Species.ById[rec.Species]
	if not sp then
		return 0
	end
	local rarity = Rarities[Formulas.rarityOf(rec)] or Rarities[sp.Rarity]
	local biome = Biomes[sp.Biome]
	local biomeMult = if biome then biome.Power else 1
	local size = Variants.SizeById[rec.Size]
	return rarity.BaseStrength * biomeMult * (if size then size.Multiplier else 1)
		* Config.Levels.strengthMult(rec.Level) * Config.Stars.mult(rec.Stars)
end


-- PWR do time (dono, 20/12/2026): soma do PWR de cada Runan equipado, o mesmo número que a HUD e o
-- Estábulo mostram. É o requisito dos portais (Config/Worlds.Required).
function Formulas.teamPower(profile: ProfileLike): number
	local total = 0
	for _, id in profile.Equipped do
		local rec = profile.Creatures[id]
		if rec then
			total += Formulas.stats(rec).Pwr
		end
	end
	return total
end

-- Força somada do time (escala interna; não aparece na tela).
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
-- Afinidade elemental da criatura (Config/Elements): a da variante, senão a da espécie.
function Formulas.elementOf(rec: { Species: string, Element: string? }?): string?
	if not rec then
		return nil
	end
	local sp = Config.Species.ById[rec.Species]
	return rec.Element or (if sp then sp.Element else nil)
end

-- Raridade mostrada: a da variante, senão a da espécie.
function Formulas.rarityOf(rec: { Species: string, Element: string? }): string
	local v = Variants.find(rec.Species, rec.Element)
	local sp = Species.ById[rec.Species]
	return if v then v.Tier elseif sp then sp.Rarity else "Common"
end

-- Atributo (Config/Attributes): perfil da espécie × Potencial (pesa mais com mais estrelas).
function Formulas.attrMult(rec: CreatureRecord, key: string): number
	local A = Config.Attributes
	local roll = if rec.Potential then rec.Potential[key] else nil
	local spread = A.Spread[Config.Stars.clamp(rec.Stars)] or 0
	return (A.profile(rec.Species)[key] or 1) * (1 + ((roll or 0.5) * 2 - 1) * spread)
end

-- DEF: o dano recebido é dividido por isto.
function Formulas.defMult(rec: CreatureRecord): number
	return Formulas.attrMult(rec, "Def")
end

-- SPD: divide o intervalo do básico, as recargas e acelera o passo do seguidor.
function Formulas.spdMult(rec: CreatureRecord): number
	local A = Config.Attributes
	return math.clamp(Formulas.attrMult(rec, "Spd"), A.SpdMin, A.SpdMax)
end

function Formulas.creaturePower(rec: CreatureRecord): number
	return Formulas.creatureStrength(rec) * Config.Combat.PowerPerRate * Formulas.attrMult(rec, "Atk")
end

-- Os 4 atributos + PWR, como aparecem na tela (MVP §8).
function Formulas.stats(rec: CreatureRecord): { Hp: number, Atk: number, Def: number, Spd: number, Pwr: number }
	local A = Config.Attributes
	local hp = Formulas.creatureMaxHp(rec)
	local atk = Formulas.creaturePower(rec)
	local def, spd = Formulas.defMult(rec), Formulas.spdMult(rec)
	return {
		Hp = hp,
		Atk = math.round(atk),
		Def = math.round(def * 100),
		Spd = math.round(spd * 100),
		Pwr = math.round(atk * spd * A.PwrAtk + hp * def * A.PwrHp),
	}
end

-- Nota geral do Potencial (média dos 4 sorteios) ou de um atributo.
function Formulas.potentialGrade(rec: CreatureRecord, key: string?): any
	local p = rec.Potential
	if not p then
		return Config.Attributes.grade(nil)
	end
	if key then
		return Config.Attributes.grade(p[key])
	end
	local sum, n = 0, 0
	for _, k in Config.Attributes.Keys do
		sum += p[k] or 0.5
		n += 1
	end
	return Config.Attributes.grade(sum / n)
end

function Formulas.creatureMaxHp(rec: CreatureRecord): number
	local sp = Species.ById[rec.Species]
	if not sp then
		return 100
	end
	local biome = Biomes[sp.Biome]
	local size = Variants.SizeById[rec.Size]
	local base = Config.Combat.CreatureHpByRarity[Formulas.rarityOf(rec)] or Config.Combat.CreatureHpByRarity[sp.Rarity] or 100
	return math.floor(base * (if biome then biome.Power else 1) * (if size then size.Multiplier else 1) * Config.Levels.hpMult(rec.Level) * Config.Stars.mult(rec.Stars)
		* Formulas.attrMult(rec, "Hp"))
end

local function biomeMult(biomeId: string): number
	local biome = Biomes[biomeId]
	return if biome then biome.Power else 1
end

function Formulas.wildMaxHp(speciesId: string, sizeId: string, biomeId: string, level: number?, stars: number?): number
	local sp = Species.ById[speciesId]
	local base = sp and Config.Combat.HpByRarity[sp.Rarity] or 60
	local size = Variants.SizeById[sizeId]
	return math.floor(base * biomeMult(biomeId) * (if size then size.Multiplier else 1) * Config.Levels.hpMult(level) * Config.Stars.mult(stars)
		* (Config.Attributes.profile(speciesId).Hp or 1))
end

function Formulas.defeatReward(speciesId: string, variant: string?, biomeId: string): number
	local sp = Species.ById[speciesId]
	local base = sp and Config.Combat.DefeatReward[sp.Rarity] or 10
	return math.floor(base * biomeMult(biomeId) * Variants.multiplier(speciesId, variant))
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
	return math.floor(base * Variants.multiplier(rec.Species, rec.Element) * Config.Stars.SellMult[Config.Stars.clamp(rec.Stars)])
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
