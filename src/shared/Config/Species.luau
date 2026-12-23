--!strict
-- Catálogo de espécies (GDD §6). Visual = placeholder procedural até os modelos do Meshy.
-- Para usar modelo real: Model com o Id da espécie em ReplicatedStorage/Assets/Creatures (ver CreatureVisual).
-- As 3 exclusivas do altar ainda não têm nome (pendente) e ficam fora do catálogo.
-- 21/12/2026 (dono): espécies sem modelo saíram do jogo (Deserto e Vulcão ficam vazios até ganharem bichos).
-- Quem tinha uma delas salva perde na migração (DataService remove espécie inexistente).

export type Shape = "Ball" | "Block" | "Cylinder"

export type SpeciesDef = {
	Id: string,
	Biome: string, -- "Any" = secreta, aparece em qualquer bioma
	Rarity: string,
	Visual: { Shape: Shape, Color: Color3, Accent: Color3, Size: Vector3 },
	Element: string?, -- afinidade elemental base (Config/Elements)
	Tastes: { Love: string, Like: string, Dislike: string }, -- tipos de Config.Food (GDD §4)
}

local rgb = Color3.fromRGB

local function def(id: string, biome: string, rarity: string, shape: Shape, color: Color3, accent: Color3, size: Vector3): SpeciesDef
	return { Id = id, Biome = biome, Rarity = rarity, Visual = { Shape = shape, Color = color, Accent = accent, Size = size }, Tastes = { Love = "Veg", Like = "Sweet", Dislike = "Meat" } }
end

-- Raridades revistas pelo dono em 21/12/2026 (pirâmide: 3 Comuns, 3 Incomuns, 2 Raros, 2 Épicos,
-- 1 Lendário selvagem + o chefe, 1 Secreto). Wick e Bloomback: Raro → Incomum; Sylvar: Épico → Raro;
-- Loom: Lendário → Épico. Eclipse é o único Lendário selvagem; Runebark segue Lendário (chefe).
local list: { SpeciesDef } = {
	def("Mossy", "Forest", "Common", "Ball", rgb(120, 205, 90), rgb(70, 140, 50), Vector3.new(3, 2.4, 3)),
	def("Shroom", "Forest", "Common", "Cylinder", rgb(235, 80, 70), rgb(250, 240, 220), Vector3.new(2.6, 3, 2.6)),
	def("Bark", "Forest", "Uncommon", "Block", rgb(140, 100, 60), rgb(230, 200, 120), Vector3.new(2.8, 3.4, 1.6)),
	def("Grumble", "Forest", "Rare", "Block", rgb(115, 125, 115), rgb(90, 175, 80), Vector3.new(4, 4.4, 3.2)),
	def("Bloomback", "Forest", "Uncommon", "Ball", rgb(208, 83, 216), rgb(168, 212, 72), Vector3.new(3.27, 3, 3.66)),
	def("Runebark", "Forest", "Legendary", "Block", rgb(103, 62, 35), rgb(168, 240, 68), Vector3.new(6, 4.5, 5)),
	def("Sylvar", "Forest", "Rare", "Ball", rgb(170, 255, 205), rgb(255, 255, 255), Vector3.new(3.2, 3.6, 3.2)),
	-- Linhas novas com modelo das 3 fases (dono, 21/12/2026: "se já temos os bichos, adicione-os").
	-- Elemento e gosto vêm das fichas do dono; raridade revista em 21/12/2026. PROVISÓRIO.
	def("Dewy", "Forest", "Common", "Ball", rgb(95, 205, 215), rgb(150, 235, 165), Vector3.new(2.4, 2.2, 2.4)),
	def("Wick", "Forest", "Uncommon", "Cylinder", rgb(255, 145, 60), rgb(255, 225, 120), Vector3.new(2.4, 3, 2.4)),
	def("Chime", "Forest", "Epic", "Ball", rgb(150, 115, 235), rgb(125, 235, 205), Vector3.new(2.4, 2.8, 2.4)),
	def("Loom", "Forest", "Epic", "Ball", rgb(230, 220, 250), rgb(175, 115, 255), Vector3.new(2.6, 2.8, 2.6)),
	def("Eclipse", "Forest", "Legendary", "Ball", rgb(45, 45, 95), rgb(255, 220, 120), Vector3.new(2.6, 3, 2.6)),



	def("Void", "Any", "Secret", "Ball", rgb(25, 15, 40), rgb(170, 90, 255), Vector3.new(3, 3, 3)),
}

-- Gosto por espécie: favorito, normal, não gosta (GDD §4). PROVISÓRIO.
local tastes: { [string]: { string } } = {
	Mossy = { "Veg", "Sweet", "Meat" },
	Bloomback = { "Sweet", "Veg", "Meat" },
	Shroom = { "Sweet", "Veg", "Meat" },
	Bark = { "Veg", "Meat", "Sweet" },
	Grumble = { "Meat", "Veg", "Sweet" },
	Sylvar = { "Sweet", "Veg", "Meat" },
	Dewy = { "Veg", "Sweet", "Meat" },
	Wick = { "Sweet", "Veg", "Meat" },
	Chime = { "Veg", "Sweet", "Meat" },
	Loom = { "Sweet", "Veg", "Meat" },
	Eclipse = { "Sweet", "Veg", "Meat" },
	Void = { "Sweet", "Meat", "Veg" },
}

-- Afinidade elemental base (Config/Elements; decisão do dono, 19/12/2026). Elemento raro (Arcano,
-- Vazio, Astral) só a partir de Épico. Fora do MVP: PROVISÓRIO.
local elements: { [string]: string } = {
	Mossy = "Sylvan", Shroom = "Sylvan", Bark = "Sylvan", Sylvar = "Sylvan", Runebark = "Sylvan",
	Grumble = "Titanic", Void = "Void",
	Bloomback = "Sylvan",
	Dewy = "Abyssal", Wick = "Igneous", Chime = "Arcane", Loom = "Arcane", Eclipse = "Astral",
}

local ById: { [string]: SpeciesDef } = {}
for _, s in list do
	s.Element = elements[s.Id] or "Sylvan"
	local t = tastes[s.Id] or { "Veg", "Sweet", "Meat" }
	s.Tastes = { Love = t[1], Like = t[2], Dislike = t[3] }
	ById[s.Id] = s
end

return { List = list, ById = ById }
