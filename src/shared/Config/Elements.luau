--!strict
-- Afinidades elementais (MVP §9, GDD §9). Decisão do dono, 19/12/2026.
-- Ciclo de 7: cada elemento vence o próximo e perde para o anterior. Assim cada um tem 1 vantagem,
-- 1 fraqueza e 5 relações neutras (contando ele mesmo), como pede o MVP.
--   Abissal → Ígneo → Silvestre → Titânico → Arcano → Vazio → Astral → Abissal
-- Arcano, Vazio e Astral são raros: só em espécies Épicas para cima e, nas variantes (próxima etapa),
-- com chance menor. Raro não é mais forte: só mais difícil de achar e com visual especial.

export type ElementDef = {
	Id: string,
	Color: Color3,
	Rare: boolean,
	Beats: string, -- o elemento que este vence
}

local rgb = Color3.fromRGB

local CYCLE = { "Abyssal", "Igneous", "Sylvan", "Titanic", "Arcane", "Void", "Astral" }

local COLORS: { [string]: Color3 } = {
	Abyssal = rgb(45, 135, 245), -- azul do fundo do mar
	Igneous = rgb(255, 105, 45), -- laranja de brasa
	Sylvan = rgb(105, 210, 75), -- verde de folha
	Titanic = rgb(195, 145, 85), -- pedra e terra
	Arcane = rgb(235, 95, 210), -- magenta de runa
	Void = rgb(120, 65, 225), -- violeta fundo
	Astral = rgb(255, 210, 95), -- ouro de estrela
}
local RARE = { Arcane = true, Void = true, Astral = true }

-- Arte dos ícones: uma folha só (assets/ui/elements/El_Sheet.png), 4x2 células de 256 px, nesta ordem.
-- Sem Sheet, o jogo desenha os ícones por código (UI/ElementBadge), então nunca fica buraco.
local Icons = {
	Sheet = "rbxassetid://86935243230945" :: string?, -- El_Sheet.png, enviada em 19/12/2026 (autorizado pelo dono).
	Cell = 256,
	Columns = 4,
	Order = { "Sylvan", "Igneous", "Abyssal", "Titanic", "Arcane", "Void", "Astral", "Neutral" },
}

-- Multiplicadores de dano. PROVISÓRIO (MVP §9: "serão definidos posteriormente").
local Multiplier = { Strong = 1.5, Neutral = 1, Weak = 0.67 }

local ById: { [string]: ElementDef } = {}
local List: { ElementDef } = {}
for i, id in CYCLE do
	local def: ElementDef = { Id = id, Color = COLORS[id], Rare = RARE[id] == true, Beats = CYCLE[i % #CYCLE + 1] }
	ById[id] = def
	table.insert(List, def)
end

-- Relação do ataque de `attacker` contra `defender`: "Strong" | "Weak" | "Neutral".
local function relation(attacker: string?, defender: string?): string
	local a = attacker and ById[attacker]
	local d = defender and ById[defender]
	if not a or not d then
		return "Neutral"
	end
	if a.Beats == d.Id then
		return "Strong"
	elseif d.Beats == a.Id then
		return "Weak"
	end
	return "Neutral"
end

local function multiplier(attacker: string?, defender: string?): number
	return Multiplier[relation(attacker, defender)]
end

return { List = List, ById = ById, Cycle = CYCLE, Multiplier = Multiplier, Icons = Icons, relation = relation, multiplier = multiplier }
