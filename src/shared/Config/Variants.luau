--!strict
-- Variantes elementais e tamanhos (GDD §10 e §11). Decisão do dono (19/12/2026): as mutações
-- (Golden, Crystal...) saíram; no lugar, a mesma espécie em outro elemento, só onde faz sentido.
-- Cada variante tem raridade própria (Tier), chance própria e visual próprio (Looks), sem refazer
-- o modelo: tinta na textura, contorno, luz e aura de partículas (cliente, Lib/VariantFx).
-- Pesos, multiplicadores e quais espécies ganham quais elementos: PROVISÓRIO.

export type VariantDef = {
	Element: string, -- elemento da variante (Config/Elements)
	Tier: string, -- raridade da variante (Config/Rarities); elemento raro só em Épico ou acima
	Weight: number, -- chance por nascimento, em 1/1000
}

export type LookDef = {
	Tint: Color3, -- multiplica a textura (SurfaceAppearance.Color)
	Fill: Color3, -- cor do brilho por cima do corpo (Highlight)
	FillAlpha: number, -- 0 = sem brilho, 1 = cor chapada
	Outline: Color3,
	Light: Color3,
}

export type SizeDef = { Id: string, Multiplier: number, Scale: number, Weight: number }

local rgb = Color3.fromRGB

-- Quais espécies ganham quais elementos. Ideia de cada uma (para o visual e para o GDD):
local Elemental: { [string]: { VariantDef } } = {
	Bloomback = {
		{ Element = "Arcane", Tier = "Epic", Weight = 30 },
		{ Element = "Astral", Tier = "Legendary", Weight = 12 },
	},
	-- Musgo de pântano (encharcado, bolhas) e musgo em brasa (brasas subindo).
	Mossy = {
		{ Element = "Abyssal", Tier = "Rare", Weight = 55 },
		{ Element = "Igneous", Tier = "Rare", Weight = 40 },
	},
	-- Cogumelo bioluminescente de caverna alagada e cogumelo encantado de círculo de fadas.
	Shroom = {
		{ Element = "Abyssal", Tier = "Rare", Weight = 45 },
		{ Element = "Arcane", Tier = "Epic", Weight = 15 },
	},
	-- Tronco em brasa (madeira queimando por dentro) e tronco petrificado.
	Bark = {
		{ Element = "Igneous", Tier = "Epic", Weight = 30 },
		{ Element = "Titanic", Tier = "Epic", Weight = 30 },
	},
	-- Golem de magma e golem tomado pelo musgo.
	Grumble = {
		{ Element = "Igneous", Tier = "Legendary", Weight = 20 },
		{ Element = "Sylvan", Tier = "Epic", Weight = 30 },
	},
	-- Espírito da floresta feito de estrelas, e o espírito corrompido pelo Vazio.
	-- (Runebark não entra: é o miniboss único da Coroa e nasce sempre normal.)
	Sylvar = {
		{ Element = "Astral", Tier = "Legendary", Weight = 20 },
		{ Element = "Void", Tier = "Secret", Weight = 6 },
	},
}

-- Visual por elemento da variante. Tint claro para não escurecer a textura; o Fill dá a cor de longe.
local Looks: { [string]: LookDef } = {
	Abyssal = { Tint = rgb(105, 165, 255), Fill = rgb(25, 105, 255), FillAlpha = 0.45, Outline = rgb(120, 220, 255), Light = rgb(60, 160, 255) },
	Igneous = { Tint = rgb(255, 140, 95), Fill = rgb(255, 75, 20), FillAlpha = 0.4, Outline = rgb(255, 200, 80), Light = rgb(255, 120, 40) },
	Sylvan = { Tint = rgb(175, 255, 150), Fill = rgb(90, 220, 60), FillAlpha = 0.3, Outline = rgb(200, 255, 120), Light = rgb(120, 230, 80) },
	Titanic = { Tint = rgb(165, 162, 158), Fill = rgb(150, 145, 140), FillAlpha = 0.62, Outline = rgb(235, 200, 145), Light = rgb(230, 170, 100) },
	Arcane = { Tint = rgb(255, 170, 245), Fill = rgb(235, 70, 215), FillAlpha = 0.32, Outline = rgb(255, 160, 255), Light = rgb(240, 90, 230) },
	Void = { Tint = rgb(150, 120, 200), Fill = rgb(60, 20, 120), FillAlpha = 0.45, Outline = rgb(180, 110, 255), Light = rgb(140, 70, 255) },
	Astral = { Tint = rgb(255, 225, 160), Fill = rgb(255, 195, 70), FillAlpha = 0.45, Outline = rgb(255, 250, 210), Light = rgb(255, 225, 140) },
}

-- Multiplicador de Gold e venda por raridade da variante. (Força: a variante luta na raridade dela,
-- Rarities.BaseStrength; ver Formulas.creatureStrength. 21/12/2026.)
local TierMultiplier: { [string]: number } = {
	Common = 1, Uncommon = 1.5, Rare = 2, Epic = 3, Legendary = 5, Secret = 8,
}

-- Três tamanhos (GDD §11): Pequeno, Normal e Colosso. Valores PROVISÓRIOS (BALANCEAMENTO §6).
local Sizes: { SizeDef } = {
	{ Id = "Small", Multiplier = 0.8, Scale = 0.75, Weight = 150 },
	{ Id = "Normal", Multiplier = 1, Scale = 1, Weight = 760 },
	{ Id = "Colossal", Multiplier = 2, Scale = 1.8, Weight = 90 },
}

local SizeById: { [string]: SizeDef } = {}
for _, s in Sizes do
	SizeById[s.Id] = s
end

-- Variante de uma espécie num elemento (nil = não existe, ou é o elemento da própria espécie).
local function find(speciesId: string, element: string?): VariantDef?
	if not element then
		return nil
	end
	for _, v in Elemental[speciesId] or {} do
		if v.Element == element then
			return v
		end
	end
	return nil
end

-- Sorteio da variante ao nascer: o elemento da variante, ou nil (normal). roll01 em [0, 1).
-- boost (opcional) multiplica a chance (zonas mais fundas: Config.ForestZones VariantBoost).
-- elements (opcional): multiplicador por elemento (tema do sub-bioma, Config.ForestZones.Themes).
local function roll(speciesId: string, roll01: number, boost: number?, elements: { [string]: number }?): string?
	local target = roll01 * 1000 / math.max(boost or 1, 0.01)
	for _, v in Elemental[speciesId] or {} do
		target -= v.Weight * (if elements then elements[v.Element] or 1 else 1)
		if target < 0 then
			return v.Element
		end
	end
	return nil
end

local function multiplier(speciesId: string, element: string?): number
	local v = find(speciesId, element)
	return if v then TierMultiplier[v.Tier] or 1 else 1
end

return {
	Elemental = Elemental,
	Looks = Looks,
	TierMultiplier = TierMultiplier,
	Sizes = Sizes,
	SizeById = SizeById,
	find = find,
	roll = roll,
	multiplier = multiplier,
}
