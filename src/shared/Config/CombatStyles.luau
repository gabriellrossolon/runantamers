--!strict
-- Estilos de combate dos Runans (A2, dono 22/12/2026; docs/ESTILOS.md). Muda como o ataque básico
-- sai, onde o Runan fica e como se mexe na luta. NÃO muda o dano por segundo:
--   * Ritmo: o intervalo do básico × Rhythm, e o dano de cada golpe × Rhythm (DPS igual).
--   * Estilo: só posição, movimento e visual. Poderes (Q/R/F) não mudam.
-- O estilo pode mudar por fase (Filhote, Jovem, Adulto); a classe (Config/Classes) não muda.
-- Comportamento no cliente: Lib/FighterBrain (FSM parametrizada por estas tabelas). PROVISÓRIO.

export type StyleId = "Melee" | "Ranged" | "Hybrid"
export type StyleDef = {
	Range: number, -- studs a mais que a distância de corpo a corpo (BattleLayout.fighter)
	ShotRange: number?, -- Híbrido: distância extra para o tiro
	Pattern: { string }, -- sequência dos golpes: "Melee" (bote) ou "Shot" (tiro)
	Reposition: NumberRange?, -- de quanto em quanto tempo anda de lado (s)
	Step: number?, -- rad de giro em volta do selvagem em cada reposicionamento
}
export type SpeciesStyle = { Rhythm: string, Shot: string, Stages: { StyleId } }

local CombatStyles = {}

CombatStyles.Styles = {
	Melee = { Range = 0, Pattern = { "Melee" } },
	Ranged = { Range = 5, Pattern = { "Shot" }, Reposition = NumberRange.new(2.6, 4.2), Step = 0.5 },
	-- Dois botes de perto, recua e atira; volta.
	Hybrid = { Range = 0, ShotRange = 4, Pattern = { "Melee", "Melee", "Shot" } },
} :: { [StyleId]: StyleDef }

-- Intervalo e dano de cada golpe (o produto, DPS, fica igual).
CombatStyles.Rhythms = { Slow = 1.3, Normal = 1, Fast = 0.75 } :: { [string]: number }

-- Shot = aparência do tiro (Lib/ShotFx). Stages = estilo no Filhote, Jovem e Adulto.
CombatStyles.BySpecies = {
	Bark = { Rhythm = "Slow", Shot = "Rock", Stages = { "Melee", "Melee", "Melee" } },
	Bloomback = { Rhythm = "Slow", Shot = "Thorn", Stages = { "Melee", "Melee", "Melee" } },
	Runebark = { Rhythm = "Slow", Shot = "Thorn", Stages = { "Melee", "Melee", "Melee" } },
	Grumble = { Rhythm = "Slow", Shot = "Rock", Stages = { "Melee", "Hybrid", "Hybrid" } },
	Shroom = { Rhythm = "Normal", Shot = "Spore", Stages = { "Ranged", "Melee", "Melee" } },
	Loom = { Rhythm = "Normal", Shot = "Silk", Stages = { "Ranged", "Ranged", "Ranged" } },
	Mossy = { Rhythm = "Normal", Shot = "Seed", Stages = { "Ranged", "Ranged", "Hybrid" } },
	Chime = { Rhythm = "Normal", Shot = "Note", Stages = { "Ranged", "Ranged", "Ranged" } },
	Sylvar = { Rhythm = "Fast", Shot = "Wind", Stages = { "Melee", "Hybrid", "Hybrid" } },
	Dewy = { Rhythm = "Fast", Shot = "Water", Stages = { "Ranged", "Ranged", "Hybrid" } },
	Void = { Rhythm = "Fast", Shot = "Shadow", Stages = { "Melee", "Melee", "Hybrid" } },
	Wick = { Rhythm = "Normal", Shot = "Fire", Stages = { "Ranged", "Ranged", "Hybrid" } },
	Eclipse = { Rhythm = "Normal", Shot = "Moon", Stages = { "Ranged", "Ranged", "Ranged" } },
} :: { [string]: SpeciesStyle }

local DEFAULT: SpeciesStyle = { Rhythm = "Normal", Shot = "Orb", Stages = { "Melee", "Melee", "Melee" } }

function CombatStyles.species(speciesId: string?): SpeciesStyle
	return speciesId and CombatStyles.BySpecies[speciesId] or DEFAULT
end

-- Estilo da espécie nesta fase (1 = Filhote).
function CombatStyles.styleOf(speciesId: string?, stage: number?): StyleId
	local s = CombatStyles.species(speciesId).Stages
	return s[math.clamp(math.floor(stage or 1), 1, #s)]
end

function CombatStyles.def(speciesId: string?, stage: number?): StyleDef
	return CombatStyles.Styles[CombatStyles.styleOf(speciesId, stage)]
end

function CombatStyles.rhythm(speciesId: string?): number
	return CombatStyles.Rhythms[CombatStyles.species(speciesId).Rhythm] or 1
end

-- Tipo do golpe número n (1, 2, 3...) da sequência do estilo.
function CombatStyles.kindAt(speciesId: string?, stage: number?, n: number): string
	local pattern = CombatStyles.def(speciesId, stage).Pattern
	return pattern[((math.max(1, n) - 1) % #pattern) + 1]
end

-- Distância extra da posição de luta para o próximo golpe.
function CombatStyles.range(speciesId: string?, stage: number?, kind: string?): number
	local d = CombatStyles.def(speciesId, stage)
	if kind == "Shot" and d.ShotRange then
		return d.ShotRange
	end
	return d.Range
end

return CombatStyles
