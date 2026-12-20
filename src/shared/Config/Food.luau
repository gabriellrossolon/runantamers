--!strict
-- Comida (GDD §4): domar exige dar comida. 3 tipos × 4 qualidades. PROVISÓRIO: preços e bônus.
-- Id do item = Tipo .. Qualidade (ex.: "Veg1", "Sweet3").
-- Gosto por espécie em Config.Species (Tastes): favorito facilita, "não gosta" dificulta o minigame.

export type FoodType = { Id: string, Icon: string, Art: string, Color: Color3 }
export type Quality = { Index: number, Color: Color3, Stars: number }
-- Icon = emoji (texto corrido); Art = ícone da folha de arte (Config.UiArt, "Food_" .. Id). FoodType.Art = o da qualidade 1.
export type Item = { Id: string, Type: string, Quality: number, Price: number?, Icon: string, Art: string, Color: Color3 }

local rgb = Color3.fromRGB

local Types: { FoodType } = {
	{ Id = "Veg", Art = "Food_Veg1", Icon = "🥕", Color = rgb(255, 150, 60) },
	{ Id = "Meat", Art = "Food_Meat1", Icon = "🍖", Color = rgb(220, 95, 80) },
	{ Id = "Sweet", Art = "Food_Sweet1", Icon = "🍯", Color = rgb(255, 205, 70) },
}

local Qualities: { Quality } = {
	{ Index = 1, Color = rgb(205, 205, 205), Stars = 1 },
	{ Index = 2, Color = rgb(110, 215, 110), Stars = 2 },
	{ Index = 3, Color = rgb(90, 165, 255), Stars = 3 },
	{ Index = 4, Color = rgb(255, 190, 60), Stars = 4 },
}

-- Preço no Mercado (ouro). nil = não vende (vem de coleta, drop ou expedição).
local Prices: { [number]: number? } = { 12, 45, nil, nil }

-- Ícone por item (tipo × qualidade).
local Icons: { [string]: { string } } = {
	Veg = { "🥕", "🎃", "🍠", "🌟" },
	Meat = { "🍗", "🥩", "🍖", "🔥" },
	Sweet = { "🍯", "🥧", "🍰", "🍬" },
}

local List: { Item } = {}
local ById: { [string]: Item } = {}
for _, t in Types do
	for _, q in Qualities do
		local item: Item = { Id = t.Id .. q.Index, Type = t.Id, Quality = q.Index, Price = Prices[q.Index], Icon = Icons[t.Id][q.Index], Art = `Food_{t.Id}{q.Index}`, Color = t.Color }
		table.insert(List, item)
		ById[item.Id] = item
	end
end

return {
	Types = Types,
	Qualities = Qualities,
	List = List,
	ById = ById,
	Starter = { Veg1 = 3, Sweet1 = 3, Meat1 = 2 }, -- perfil novo (e migrado da v1)
	StackLimit = 99,
	-- Minigame (GDD §4). Multiplica a janela de acerto e soma rodadas.
	Taste = {
		Love = { Window = 1.45, Rounds = -1 },
		Like = { Window = 1, Rounds = 0 },
		Dislike = { Window = 0.7, Rounds = 1 },
	},
	-- Qualidade só dá bônus: +X na janela por nível de qualidade acima da "ideal" da raridade (e −X abaixo, com piso).
	QualityWindowStep = 0.1,
	QualityWindowFloor = 0.8,
	-- Chance de cair Carne ao derrotar, por raridade do monstro; qualidade = mín(raridade, 4).
	-- Coleta no mundo (GDD §4): arbustos e plantas do mapa por nome do modelo. Colheita pessoal:
	-- cada jogador tem a própria recarga por planta (os outros continuam vendo os frutos deles).
	-- Coleta de frutos no mapa: fora do MVP (dono, 17/12/2026; ver POS_MVP.md). Código mantido, desligado.
	Forage = {
		Enabled = false,
		Cooldown = 120, -- s até a planta dar fruto de novo para o mesmo jogador
		Sources = {
			RF_Bush_Flowering_01 = "Sweet",
			RF_Bush_Flowering_02 = "Sweet",
			RF_Plant_BroadLeaf_01 = "Veg",
			RF_Plant_BroadLeaf_02 = "Veg",
		},
		Quality = { { Q = 1, Weight = 80 }, { Q = 2, Weight = 17 }, { Q = 3, Weight = 3 } },
		MaxAmount = 2,
		MaxDistance = 14,
	},
}
