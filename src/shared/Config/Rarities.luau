--!strict
-- Raridades e dificuldade de captura por raridade.
-- PROVISÓRIO: números não aprovados (GDD §13). Ajustar após testes.

export type RarityDef = {
	Id: string,
	Index: number,
	Color: Color3,
	Resistance: number, -- acertos = teto(resistência / poder do equipamento)
	ZoneWidth: number, -- largura da zona de acerto (fração 0..1 da barra)
	IndicatorPeriod: number, -- segundos para o indicador ir e voltar
	MaxFailures: number, -- erros permitidos antes da criatura fugir
	BaseStrength: number, -- força base (dano do ataque básico = força × Combat.PowerPerRate × bioma)
}

-- BaseStrength revisto em 21/12/2026 (dono). Antes ia de 1 a 16 (Lendário 1★ Nv. 1 batia um Comum 5★
-- Nv. 50). Regra do dono: na MESMA estrela, Lendário ≈ 2–2,5× o Comum NO GERAL (força e vida:
-- Combat.CreatureHpByRarity segue a mesma proporção, então o PWR fica 2,25×). As estrelas (5★ = 4,4×)
-- deixam o Comum 5★ acima de um Lendário 2★ (3,3×) e abaixo de um 3★ (4,7×); um Lendário 5★ continua
-- 2,25× mais forte que ele. Chegar a 5★ pede
-- 81 cópias de 1★: viável em Comum, quase impossível em Lendário. PROVISÓRIO.
local Rarities: { [string]: RarityDef } = {
	Common = { Id = "Common", Index = 1, Color = Color3.fromRGB(205, 205, 205), Resistance = 40, ZoneWidth = 0.24, IndicatorPeriod = 1.8, MaxFailures = 4, BaseStrength = 1 },
	Uncommon = { Id = "Uncommon", Index = 2, Color = Color3.fromRGB(110, 215, 110), Resistance = 60, ZoneWidth = 0.2, IndicatorPeriod = 1.6, MaxFailures = 4, BaseStrength = 1.3 },
	Rare = { Id = "Rare", Index = 3, Color = Color3.fromRGB(90, 165, 255), Resistance = 100, ZoneWidth = 0.16, IndicatorPeriod = 1.4, MaxFailures = 3, BaseStrength = 1.6 },
	Epic = { Id = "Epic", Index = 4, Color = Color3.fromRGB(190, 105, 255), Resistance = 160, ZoneWidth = 0.13, IndicatorPeriod = 1.2, MaxFailures = 3, BaseStrength = 1.9 },
	Legendary = { Id = "Legendary", Index = 5, Color = Color3.fromRGB(255, 190, 60), Resistance = 240, ZoneWidth = 0.1, IndicatorPeriod = 1.0, MaxFailures = 2, BaseStrength = 2.25 },
	Secret = { Id = "Secret", Index = 6, Color = Color3.fromRGB(255, 70, 120), Resistance = 300, ZoneWidth = 0.09, IndicatorPeriod = 0.9, MaxFailures = 2, BaseStrength = 2.6 },
}

return Rarities
