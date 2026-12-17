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

local Rarities: { [string]: RarityDef } = {
	Common = { Id = "Common", Index = 1, Color = Color3.fromRGB(205, 205, 205), Resistance = 40, ZoneWidth = 0.24, IndicatorPeriod = 1.8, MaxFailures = 4, BaseStrength = 1 },
	Uncommon = { Id = "Uncommon", Index = 2, Color = Color3.fromRGB(110, 215, 110), Resistance = 60, ZoneWidth = 0.2, IndicatorPeriod = 1.6, MaxFailures = 4, BaseStrength = 2 },
	Rare = { Id = "Rare", Index = 3, Color = Color3.fromRGB(90, 165, 255), Resistance = 100, ZoneWidth = 0.16, IndicatorPeriod = 1.4, MaxFailures = 3, BaseStrength = 4 },
	Epic = { Id = "Epic", Index = 4, Color = Color3.fromRGB(190, 105, 255), Resistance = 160, ZoneWidth = 0.13, IndicatorPeriod = 1.2, MaxFailures = 3, BaseStrength = 8 },
	Legendary = { Id = "Legendary", Index = 5, Color = Color3.fromRGB(255, 190, 60), Resistance = 240, ZoneWidth = 0.1, IndicatorPeriod = 1.0, MaxFailures = 2, BaseStrength = 16 },
	Secret = { Id = "Secret", Index = 6, Color = Color3.fromRGB(255, 70, 120), Resistance = 300, ZoneWidth = 0.09, IndicatorPeriod = 0.9, MaxFailures = 2, BaseStrength = 30 },
}

return Rarities
