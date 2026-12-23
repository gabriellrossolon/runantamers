--!strict
-- Nível e XP das criaturas (decisão do dono, 19/12/2026: abre exceção ao MVP.md, que deixava
-- níveis para depois; o nível do Domador vem numa etapa seguinte).
-- • Selvagens nascem num nível sorteado dentro da faixa do bioma/sub-bioma.
-- • Capturada, a criatura vem no nível em que foi encontrada.
-- • Vencer (derrotar ou domar) dá XP igual para todo o time equipado.
-- • Nível maior = mais força e mais vida (selvagens e do jogador).
-- Todos os números: PROVISÓRIO.

local Levels = {}

Levels.Max = 50

-- Crescimento por nível acima do 1 (fração da base).
Levels.StrengthPerLevel = 0.045
Levels.HpPerLevel = 0.05

-- Faixas de nível dos selvagens: sub-bioma (Config.ForestZones) primeiro, depois bioma.
Levels.Zones = {
	-- 22/12/2026: em degraus pela distância do portal (borda sul) até o chefe (ponta norte). PROVISÓRIO.
	Bloom = { 1, 4 }, -- Cerejeiras: em volta do portal
	Fen = { 4, 8 }, -- Brejo
	Peaks = { 4, 8 }, -- Pinheiral
	Dew = { 6, 10 }, -- Orvalho (miolo)
	Amber = { 9, 13 },
	Moon = { 9, 13 },
	Falls = { 10, 15 },
	Caps = { 10, 15 },
	Gorge = { 14, 19 },
	Hollow = { 14, 19 },
	Ruins = { 14, 19 },
	Crown = { 20, 20 }, -- miniboss Runebark
} :: { [string]: { number } }

Levels.Biomes = {
	Forest = { 1, 5 },
	Desert = { 15, 25 },
	Volcano = { 25, 35 },
	Hub = { 1, 1 },
} :: { [string]: { number } }

-- XP base por vitória, pela raridade do selvagem (cresce com o nível dele).
Levels.XpBase = {
	Common = 10, Uncommon = 14, Rare = 22, Epic = 34, Legendary = 55, Secret = 80,
} :: { [string]: number }
Levels.XpPerWildLevel = 0.18 -- +18% de XP por nível do selvagem acima do 1
Levels.TameXpShare = 1 -- domar dá o mesmo XP que derrotar

-- Faixa (mín, máx) para um bioma/sub-bioma.
function Levels.range(biome: string?, zone: string?): (number, number)
	local r = (zone and Levels.Zones[zone]) or (biome and Levels.Biomes[biome]) or { 1, 1 }
	return r[1], r[2]
end

-- XP para ir do nível L ao L+1.
function Levels.xpToNext(level: number): number
	return math.floor(12 * level ^ 1.6 + 8)
end

-- Soma XP e sobe quantos níveis couberem. Devolve (nível, xp restante, níveis subidos).
-- No nível máximo o XP fica zerado.
function Levels.addXp(level: number, xp: number, amount: number): (number, number, number)
	local ups = 0
	xp += math.max(amount, 0)
	while level < Levels.Max and xp >= Levels.xpToNext(level) do
		xp -= Levels.xpToNext(level)
		level += 1
		ups += 1
	end
	if level >= Levels.Max then
		level, xp = Levels.Max, 0
	end
	return level, xp, ups
end

-- Multiplicadores de atributo pelo nível.
function Levels.strengthMult(level: number?): number
	return 1 + Levels.StrengthPerLevel * (math.max(level or 1, 1) - 1)
end

function Levels.hpMult(level: number?): number
	return 1 + Levels.HpPerLevel * (math.max(level or 1, 1) - 1)
end

-- XP de uma vitória contra um selvagem desta raridade e nível.
function Levels.xpReward(rarity: string, wildLevel: number?): number
	local base = Levels.XpBase[rarity] or 10
	return math.max(1, math.round(base * (1 + Levels.XpPerWildLevel * (math.max(wildLevel or 1, 1) - 1))))
end

-- Nível do Domador (pedido do dono, 19/12/2026): ganha XP nas mesmas vitórias do time e cada nível
-- dá 1 ponto na árvore (Config.Talents). PROVISÓRIO.
Levels.Tamer = {
	Max = 30,
	XpShare = 1, -- XP do Domador por vitória = xpReward do selvagem × isto
	PointsPerLevel = 1,
}

function Levels.tamerXpToNext(level: number): number
	return math.floor(25 * level ^ 1.45 + 25)
end

-- Pontos da árvore que um Domador deste nível tem no total.
function Levels.tamerPoints(level: number): number
	return (math.clamp(level, 1, Levels.Tamer.Max) - 1) * Levels.Tamer.PointsPerLevel
end

-- Mesmo que addXp, na curva do Domador.
function Levels.addTamerXp(level: number, xp: number, amount: number): (number, number, number)
	local ups = 0
	xp += math.max(amount, 0)
	while level < Levels.Tamer.Max and xp >= Levels.tamerXpToNext(level) do
		xp -= Levels.tamerXpToNext(level)
		level += 1
		ups += 1
	end
	if level >= Levels.Tamer.Max then
		level, xp = Levels.Tamer.Max, 0
	end
	return level, xp, ups
end

return Levels
