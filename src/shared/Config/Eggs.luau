--!strict
-- Ovos (Rework, dono 22/12/2026; exceção ao MVP §15). Mecânica recorrente de coleção:
-- obter (ninhos na Floresta, drops, loja da Mel, tutorial) → incubar numa Incubadora Rúnica física do
-- Jardim dos Ovos → esperar (o tempo corre offline) → chocar com cena → Runan Nv. 1, 1★, 1º estágio,
-- com tamanho, variante e Potencial Natural sorteados no servidor.
--
-- Sorteio (transparente, como pede o Roblox para gacha): primeiro a RARIDADE pelas chances do ovo
-- (Odds, em %), depois um resultado da lista daquela raridade, todos com a mesma chance. Raridade sem
-- resultado na lista sai da conta e as outras são renormalizadas: Eggs.odds() devolve as chances
-- efetivas, que são as mostradas na tela.
--   * Universal: espécies do jogo (fora Exclude); a variante elemental sorteia depois, como na natureza
--     (Config.Variants.roll, multiplicada por VariantBoost).
--   * Elemental: espécies daquele elemento + VARIANTES daquele elemento de outras espécies (dono). A
--     raridade de uma variante é o Tier dela. Ex.: Ovo Ígneo → Wick ou Mossy/Bark/Grumble Ígneos.
-- Tudo PROVISÓRIO (tempos, chances, preços, níveis): aguardando o dono.

local Species = require(script.Parent.Species)
local Variants = require(script.Parent.Variants)
local Rarities = require(script.Parent.Rarities)

export type EggType = {
	Id: string,
	Order: number, -- ordem nas listas
	Category: string, -- "Starter" | "Universal" | "Elemental" (futuro: "Biome", "Event")
	Tier: string, -- raridade do OVO (Config.Rarities): cor da moldura e tempo; não fixa a do Runan
	Element: string?, -- só nos elementais
	Incubation: number, -- segundos
	Odds: { [string]: number }, -- % por raridade do resultado (antes de tirar as vazias)
	VariantBoost: number?, -- universais: multiplica a chance de variante elemental
	Pool: { string }?, -- lista fechada de espécies (só o Starter); nil = automática
	Color: Color3, -- cor do brilho/luz do ovo (a raridade do Runan pinta a cena depois)
	Price: number?, -- Essência na loja da Mel (nil = não vende)
}

export type Entry = { Species: string, Element: string?, Rarity: string }

local rgb = Color3.fromRGB
local Eggs = {}

Eggs.Tiers = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Secret" }

-- Fora de todos os ovos (dono, 22/12/2026): o chefe só sai do chefe.
Eggs.Exclude = { Runebark = true } :: { [string]: boolean }

local ELEMENTAL_ODDS = { Common = 45, Uncommon = 30, Rare = 18, Epic = 6, Legendary = 1 }

Eggs.Types = {
	-- Tutorial: o Ancião entrega; 10 s na incubadora para apresentar a mecânica.
	Starter = { Id = "Starter", Order = 0, Category = "Starter", Tier = "Common", Incubation = 10,
		Odds = { Common = 55, Uncommon = 28, Rare = 12, Epic = 4, Legendary = 1 },
		Pool = { "Mossy", "Shroom", "Bark", "Grumble", "Bloomback", "Sylvar" }, Color = rgb(150, 225, 255) },
	Forest = { Id = "Forest", Order = 1, Category = "Universal", Tier = "Common", Incubation = 10 * 60,
		Odds = { Common = 62, Uncommon = 27, Rare = 8, Epic = 2.5, Legendary = 0.45, Secret = 0.05 },
		VariantBoost = 1, Color = rgb(170, 230, 140), Price = 500 },
	Runic = { Id = "Runic", Order = 2, Category = "Universal", Tier = "Rare", Incubation = 60 * 60,
		Odds = { Common = 25, Uncommon = 40, Rare = 25, Epic = 8, Legendary = 1.8, Secret = 0.2 },
		VariantBoost = 2, Color = rgb(90, 200, 255) },
	Ancient = { Id = "Ancient", Order = 3, Category = "Universal", Tier = "Epic", Incubation = 4 * 60 * 60,
		Odds = { Uncommon = 25, Rare = 42, Epic = 25, Legendary = 7, Secret = 1 },
		VariantBoost = 3, Color = rgb(215, 120, 255) },
	Sylvan = { Id = "Sylvan", Order = 10, Category = "Elemental", Element = "Sylvan", Tier = "Uncommon", Incubation = 30 * 60,
		Odds = ELEMENTAL_ODDS, Color = rgb(120, 230, 90), Price = 1500 },
	Abyssal = { Id = "Abyssal", Order = 11, Category = "Elemental", Element = "Abyssal", Tier = "Uncommon", Incubation = 30 * 60,
		Odds = ELEMENTAL_ODDS, Color = rgb(70, 190, 245), Price = 1500 },
	Igneous = { Id = "Igneous", Order = 12, Category = "Elemental", Element = "Igneous", Tier = "Rare", Incubation = 45 * 60,
		Odds = ELEMENTAL_ODDS, Color = rgb(255, 130, 50), Price = 2500 },
	Titanic = { Id = "Titanic", Order = 13, Category = "Elemental", Element = "Titanic", Tier = "Rare", Incubation = 45 * 60,
		Odds = ELEMENTAL_ODDS, Color = rgb(225, 170, 95), Price = 2500 },
	-- Arcano e Astral são elementos raros (só Épico+): o ovo sempre dá Épico / Lendário.
	Arcane = { Id = "Arcane", Order = 14, Category = "Elemental", Element = "Arcane", Tier = "Epic", Incubation = 2 * 60 * 60,
		Odds = ELEMENTAL_ODDS, Color = rgb(235, 110, 230) },
	Astral = { Id = "Astral", Order = 15, Category = "Elemental", Element = "Astral", Tier = "Legendary", Incubation = 6 * 60 * 60,
		Odds = ELEMENTAL_ODDS, Color = rgb(255, 215, 110) },
} :: { [string]: EggType }

Eggs.List = {} :: { EggType }
for _, def in Eggs.Types do
	table.insert(Eggs.List, def)
end
table.sort(Eggs.List, function(a, b)
	return a.Order < b.Order
end)

Eggs.BagMax = 30 -- ovos na bolsa, somando todos os tipos (PROVISÓRIO)

-- Incubadoras físicas do Jardim dos Ovos (tag Incubator, atributo Slot). Cada jogador vê as SUAS.
-- A 1ª vem liberada; as outras pedem nível do Domador + Essência (dono: "Nível + Essência").
Eggs.Incubators = {
	Tag = "Incubator",
	Range = 13, -- studs do jogador até a incubadora para incubar/chocar/liberar
	Unlock = {
		{ Level = 1, Cost = 0 },
		{ Level = 5, Cost = 1000 },
		{ Level = 12, Cost = 4000 },
		{ Level = 20, Cost = 12000 },
	},
}

-- Cena: completa na 1ª vez de cada tipo e quando nasce Épico ou melhor; nas outras, curta e pulável.
Eggs.Reveal = 10 -- s da cena completa até o Runan entrar no time (o cliente usa o mesmo tempo)
Eggs.RevealShort = 4.2
Eggs.FullFromIndex = 4 -- Rarities.Index: Épico ou acima = cena completa
Eggs.HoldTime = 1.6 -- s segurando E para chocar (soltar antes cancela)

-- Tutorial (Ancião).
Eggs.ElderRange = 22

-- Ninhos na Floresta (dono): já estão lá quando você entra no bioma, em pontos sorteados (nunca fixos);
-- cada um tem recarga depois de pego, então sair e entrar não gera ovo. Pessoais (cada um vê os seus).
Eggs.Nests = {
	Active = 3, -- ninhos por jogador ao mesmo tempo
	Cooldown = 20 * 60, -- s para um ninho pego voltar (em outro lugar)
	Range = 11, -- studs para pegar
	MinSpacing = 90, -- distância mínima entre dois ninhos do mesmo jogador
	-- Tipo do ovo pela região onde o ninho caiu (pesos). Regiões calmas: Floresta; fundas: elementais
	-- e Rúnico; as mais perigosas podem ter Ancestral e Astral.
	ByZone = {
		Dew = { Forest = 85, Sylvan = 15 },
		Amber = { Forest = 70, Sylvan = 25, Igneous = 5 },
		Moon = { Forest = 45, Runic = 25, Arcane = 20, Astral = 3 },
		Falls = { Forest = 40, Abyssal = 55, Runic = 5 },
		Fen = { Forest = 30, Abyssal = 35, Sylvan = 30, Runic = 5 },
		Bloom = { Forest = 40, Sylvan = 50, Runic = 10 },
		Caps = { Forest = 30, Sylvan = 30, Arcane = 25, Runic = 15 },
		Gorge = { Forest = 20, Titanic = 40, Igneous = 25, Runic = 15 },
		Ruins = { Forest = 20, Titanic = 30, Arcane = 20, Runic = 25, Ancient = 5 },
		Hollow = { Forest = 15, Arcane = 25, Runic = 35, Ancient = 15, Astral = 10 },
		Peaks = { Forest = 15, Igneous = 20, Titanic = 25, Runic = 20, Ancient = 12, Astral = 8 },
	} :: { [string]: { [string]: number } },
}

-- Drops (dono: o chefe PODE soltar, não é garantido; selvagem comum solta bem mais raro).
-- Selvagem: ovo do elemento dele (variante ou da espécie) se existir; senão, Ovo da Floresta.
Eggs.Drops = {
	BossChance = 0.3,
	Boss = { Runic = 60, Ancient = 30, Astral = 10 },
	WildChance = { Common = 0.004, Uncommon = 0.006, Rare = 0.012, Epic = 0.025, Legendary = 0.05, Secret = 0.08 },
}

-- Tipo pelo elemento (drop de selvagem).
Eggs.ByElement = {} :: { [string]: string }
for _, def in Eggs.Types do
	if def.Element then
		Eggs.ByElement[def.Element] = def.Id
	end
end

-- Resultados possíveis de um ovo (ordem estável: raridade, depois nome).
local poolCache: { [string]: { Entry } } = {}
function Eggs.pool(typeId: string): { Entry }
	local cached = poolCache[typeId]
	if cached then
		return cached
	end
	local def = Eggs.Types[typeId]
	local list: { Entry } = {}
	if def then
		if def.Pool then
			for _, id in def.Pool do
				local sp = Species.ById[id]
				if sp then
					table.insert(list, { Species = id, Rarity = sp.Rarity })
				end
			end
		elseif def.Category == "Elemental" then
			for _, sp in Species.List do
				if not Eggs.Exclude[sp.Id] then
					if sp.Element == def.Element then
						table.insert(list, { Species = sp.Id, Rarity = sp.Rarity })
					end
					for _, v in Variants.Elemental[sp.Id] or {} do
						if v.Element == def.Element then
							table.insert(list, { Species = sp.Id, Element = v.Element, Rarity = v.Tier })
						end
					end
				end
			end
		else
			for _, sp in Species.List do
				if not Eggs.Exclude[sp.Id] then
					table.insert(list, { Species = sp.Id, Rarity = sp.Rarity })
				end
			end
		end
	end
	table.sort(list, function(a, b)
		local ia, ib = Rarities[a.Rarity].Index, Rarities[b.Rarity].Index
		if ia ~= ib then
			return ia < ib
		end
		if a.Species ~= b.Species then
			return a.Species < b.Species
		end
		return (a.Element or "") < (b.Element or "")
	end)
	poolCache[typeId] = list
	return list
end

-- Chances efetivas (%) por raridade: tira as raridades sem resultado e renormaliza para 100.
function Eggs.odds(typeId: string): { [string]: number }
	local def = Eggs.Types[typeId]
	local present: { [string]: boolean } = {}
	for _, e in Eggs.pool(typeId) do
		present[e.Rarity] = true
	end
	local total = 0
	for tier, w in (def and def.Odds or {}) :: { [string]: number } do
		if present[tier] and w > 0 then
			total += w
		end
	end
	local out: { [string]: number } = {}
	if total <= 0 then
		return out
	end
	for tier, w in (def :: EggType).Odds do
		if present[tier] and w > 0 then
			out[tier] = w / total * 100
		end
	end
	return out
end

-- Chance (%) de o Runan vir com variante elemental (universais; elementais já vêm na lista).
function Eggs.variantChance(typeId: string): number
	local def = Eggs.Types[typeId]
	if not def or def.Category ~= "Universal" then
		return 0
	end
	local odds = Eggs.odds(typeId)
	local byTier: { [string]: { Entry } } = {}
	for _, e in Eggs.pool(typeId) do
		byTier[e.Rarity] = byTier[e.Rarity] or {}
		table.insert(byTier[e.Rarity], e)
	end
	local chance = 0
	for tier, pct in odds do
		local list = byTier[tier]
		for _, e in list do
			local w = 0
			for _, v in Variants.Elemental[e.Species] or {} do
				w += v.Weight
			end
			chance += pct / #list * math.min(1, w * (def.VariantBoost or 1) / 1000)
		end
	end
	return chance
end

local function pickWeighted(weights: { [string]: number }, r: number): string?
	local keys = {}
	local total = 0
	for k, w in weights do
		if w > 0 then
			table.insert(keys, k)
			total += w
		end
	end
	table.sort(keys)
	local target = r * total
	for _, k in keys do
		target -= weights[k]
		if target < 0 then
			return k
		end
	end
	return keys[#keys]
end
Eggs.pickWeighted = pickWeighted

-- Sorteio completo (servidor). Devolve espécie, elemento da variante (ou nil) e tamanho.
function Eggs.roll(typeId: string, rng: Random): (string, string?, string)
	local def = Eggs.Types[typeId] or Eggs.Types.Forest
	local tier = pickWeighted(Eggs.odds(def.Id), rng:NextNumber()) or "Common"
	local options = {}
	for _, e in Eggs.pool(def.Id) do
		if e.Rarity == tier then
			table.insert(options, e)
		end
	end
	local pick = options[rng:NextInteger(1, math.max(1, #options))] or Eggs.pool(def.Id)[1]
	local element = pick.Element
	if def.Category == "Universal" and not element then
		element = Variants.roll(pick.Species, rng:NextNumber(), def.VariantBoost)
	end
	local sizeWeights: { [string]: number } = {}
	for _, s in Variants.Sizes do
		sizeWeights[s.Id] = s.Weight
	end
	local size = if def.Category == "Starter" then "Normal" else (pickWeighted(sizeWeights, rng:NextNumber()) or "Normal")
	return pick.Species, element, size
end

-- Tipo de ovo do ninho numa região (nil = região sem ninho).
function Eggs.nestType(zone: string?, r: number): string?
	local weights = zone and Eggs.Nests.ByZone[zone]
	return if weights then pickWeighted(weights, r) else nil
end

-- Bolsa: total de ovos.
function Eggs.bagCount(bag: { [string]: number }?): number
	local n = 0
	for _, v in bag or {} do
		n += v
	end
	return n
end

-- Perfil limpo (DataService ao carregar). Formato:
--   { Bag = {tipo -> qtd}, Slots = {"1".."4" -> {Type, Ends}}, Unlocked = n, Nests = {"1".."3" -> os.time de
--     quando volta}, Seen = {tipo -> true} (já chocou um desse tipo: cena curta) }
function Eggs.restore(raw: any): any
	local src = if type(raw) == "table" then raw else {}
	local out = { Bag = {}, Slots = {}, Unlocked = 1, Nests = {}, Seen = {} }
	local total = 0
	if type(src.Bag) == "table" then
		for id, n in src.Bag do
			local v = tonumber(n)
			if Eggs.Types[id] and v and v == v and v >= 1 then
				v = math.min(math.floor(v), Eggs.BagMax - total)
				if v > 0 then
					out.Bag[id] = v
					total += v
				end
			end
		end
	end
	local unlocked = tonumber(src.Unlocked)
	out.Unlocked = math.clamp(math.floor(if unlocked and unlocked == unlocked then unlocked else 1), 1, #Eggs.Incubators.Unlock)
	if type(src.Slots) == "table" then
		for key, slot in src.Slots do
			local i = tonumber(key)
			local ends = type(slot) == "table" and tonumber(slot.Ends)
			if i and i == math.floor(i) and i >= 1 and i <= out.Unlocked and type(slot) == "table" and Eggs.Types[slot.Type] and ends and ends == ends then
				out.Slots[tostring(i)] = { Type = slot.Type, Ends = math.floor(ends) }
			end
		end
	end
	if type(src.Nests) == "table" then
		for key, at in src.Nests do
			local i, t = tonumber(key), tonumber(at)
			if i and i >= 1 and i <= Eggs.Nests.Active and t and t == t then
				out.Nests[tostring(math.floor(i))] = math.floor(t)
			end
		end
	end
	if type(src.Seen) == "table" then
		for id, on in src.Seen do
			if Eggs.Types[id] and on == true then
				out.Seen[id] = true
			end
		end
	end
	return out
end

return Eggs
