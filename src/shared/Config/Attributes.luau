--!strict
-- Atributos e Potencial Natural (MVP.md §8 e §10). Números PROVISÓRIOS.
-- HP e ATK partem da vida e da força que já existem (raridade × bioma × variante × tamanho ×
-- nível × estrelas); o perfil da espécie distribui entre os quatro atributos.
--   HP  → vida máxima.          ATK → dano (básico e poderes).
--   DEF → divide o dano recebido. SPD → intervalo do básico, recargas dos poderes e passo do seguidor.
-- Potencial: um sorteio 0..1 por atributo feito ao entrar na coleção (imutável, preservado na
-- ascensão). Vira um bônus de ±Spread[estrelas] no atributo: pesa mais com mais estrelas.

local Attributes = {}

Attributes.Keys = { "Hp", "Atk", "Def", "Spd" }

-- Perfil por espécie (1 = médio). PROVISÓRIO.
Attributes.Profiles = {
	Mossy = { Hp = 1.15, Atk = 0.9, Def = 1.1, Spd = 0.85 },
	Bloomback = { Hp = 1.05, Atk = 0.95, Def = 1.25, Spd = 0.85 },
	Shroom = { Hp = 0.95, Atk = 1.0, Def = 0.9, Spd = 1.2 }, -- Controlador veloz (dono, 22/12/2026)
	Bark = { Hp = 1.2, Atk = 0.9, Def = 1.2, Spd = 0.8 },
	Grumble = { Hp = 1.1, Atk = 1.15, Def = 1.05, Spd = 0.8 },
	Runebark = { Hp = 1.3, Atk = 1.1, Def = 1.2, Spd = 0.75 },
	Sylvar = { Hp = 0.9, Atk = 1.1, Def = 0.85, Spd = 1.25 },
	Void = { Hp = 1.0, Atk = 1.2, Def = 0.95, Spd = 1.1 },
	-- Fichas do dono (21/12/2026): Média/Alta/Baixa traduzidas para o perfil.
	Dewy = { Hp = 1.0, Atk = 1.0, Def = 0.85, Spd = 1.2 },
	Wick = { Hp = 1.0, Atk = 1.2, Def = 1.0, Spd = 0.8 },
	Chime = { Hp = 1.0, Atk = 1.15, Def = 1.0, Spd = 1.0 },
	Loom = { Hp = 1.0, Atk = 1.1, Def = 0.95, Spd = 1.15 },
	Eclipse = { Hp = 0.95, Atk = 1.25, Def = 0.95, Spd = 1.0 },
}
Attributes.Default = { Hp = 1, Atk = 1, Def = 1, Spd = 1 }

-- Quanto o Potencial mexe no atributo, por estrela (±). PROVISÓRIO.
Attributes.Spread = { 0.06, 0.08, 0.10, 0.13, 0.16 }

-- Notas: sorteio por atributo; a geral usa a média dos quatro.
Attributes.Grades = {
	{ Id = "D", Min = 0, Color = Color3.fromRGB(150, 150, 165) },
	{ Id = "C", Min = 0.2, Color = Color3.fromRGB(120, 220, 130) },
	{ Id = "B", Min = 0.4, Color = Color3.fromRGB(90, 180, 255) },
	{ Id = "A", Min = 0.6, Color = Color3.fromRGB(190, 120, 255) },
	{ Id = "S", Min = 0.8, Color = Color3.fromRGB(255, 190, 60) },
	{ Id = "S+", Min = 0.95, Color = Color3.fromRGB(255, 110, 90) },
}

-- PWR = poder mostrado (MVP §8): mistura ataque efetivo (ATK × SPD) e resistência (HP × DEF).
Attributes.PwrAtk = 3
Attributes.PwrHp = 0.3

-- Limites do SPD no combate (evita extremos com Potencial alto).
Attributes.SpdMin = 0.6
Attributes.SpdMax = 1.5

function Attributes.profile(speciesId: string): { [string]: number }
	return (Attributes.Profiles :: any)[speciesId] or Attributes.Default
end

function Attributes.grade(roll: number?): any
	local r = roll or 0.5
	local pick = Attributes.Grades[1]
	for _, g in Attributes.Grades do
		if r >= g.Min then
			pick = g
		end
	end
	return pick
end

-- Novo Potencial (servidor). rng: Random.
function Attributes.roll(rng: Random): { [string]: number }
	local p = {}
	for _, k in Attributes.Keys do
		p[k] = math.floor(rng:NextNumber() * 1000) / 1000
	end
	return p
end

return Attributes
