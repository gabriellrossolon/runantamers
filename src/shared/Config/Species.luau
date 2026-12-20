--!strict
-- Catálogo de espécies (GDD §6). Visual = placeholder procedural até os modelos do Meshy.
-- Para usar modelo real: Model com o Id da espécie em ReplicatedStorage/Assets/Creatures (ver CreatureVisual).
-- As 3 exclusivas do altar ainda não têm nome (pendente) e ficam fora do catálogo.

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

-- Raridades da Floresta revistas pelo dono em 19/12/2026 (um degrau abaixo; Runebark segue Lendário, é o chefe).
local list: { SpeciesDef } = {
	def("Mossy", "Forest", "Common", "Ball", rgb(120, 205, 90), rgb(70, 140, 50), Vector3.new(3, 2.4, 3)),
	def("Shroom", "Forest", "Common", "Cylinder", rgb(235, 80, 70), rgb(250, 240, 220), Vector3.new(2.6, 3, 2.6)),
	def("Bark", "Forest", "Uncommon", "Block", rgb(140, 100, 60), rgb(230, 200, 120), Vector3.new(2.8, 3.4, 1.6)),
	def("Grumble", "Forest", "Rare", "Block", rgb(115, 125, 115), rgb(90, 175, 80), Vector3.new(4, 4.4, 3.2)),
	def("Bloomback", "Forest", "Rare", "Ball", rgb(208, 83, 216), rgb(168, 212, 72), Vector3.new(3.27, 3, 3.66)),
	def("Runebark", "Forest", "Legendary", "Block", rgb(103, 62, 35), rgb(168, 240, 68), Vector3.new(6, 4.5, 5)),
	def("Sylvar", "Forest", "Epic", "Ball", rgb(170, 255, 205), rgb(255, 255, 255), Vector3.new(3.2, 3.6, 3.2)),

	def("Prickle", "Desert", "Common", "Cylinder", rgb(80, 160, 90), rgb(240, 120, 160), Vector3.new(2.2, 3.4, 2.2)),
	def("Sandbit", "Desert", "Uncommon", "Block", rgb(220, 190, 130), rgb(180, 140, 90), Vector3.new(2.6, 2.2, 2.6)),
	def("Djinn", "Desert", "Rare", "Ball", rgb(80, 140, 255), rgb(255, 210, 90), Vector3.new(2.8, 3.4, 2.8)),
	def("Quartz", "Desert", "Epic", "Block", rgb(240, 200, 255), rgb(255, 255, 255), Vector3.new(2.6, 4, 2.6)),
	def("Scarab", "Desert", "Legendary", "Ball", rgb(40, 160, 150), rgb(255, 200, 60), Vector3.new(3.6, 2.4, 4)),

	def("Ember", "Volcano", "Common", "Ball", rgb(255, 130, 40), rgb(255, 230, 90), Vector3.new(2.4, 2.8, 2.4)),
	def("Magmo", "Volcano", "Uncommon", "Block", rgb(70, 55, 50), rgb(255, 100, 30), Vector3.new(3.2, 2.8, 3.2)),
	def("Phantom", "Volcano", "Rare", "Ball", rgb(220, 220, 240), rgb(120, 90, 200), Vector3.new(2.6, 3.6, 2.6)),
	def("Oculus", "Volcano", "Epic", "Ball", rgb(250, 245, 235), rgb(200, 40, 60), Vector3.new(3.4, 3.4, 3.4)),
	def("Ignis", "Volcano", "Legendary", "Cylinder", rgb(255, 80, 50), rgb(255, 200, 80), Vector3.new(3, 4.6, 3)),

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
	Prickle = { "Veg", "Sweet", "Meat" },
	Sandbit = { "Meat", "Veg", "Sweet" },
	Djinn = { "Sweet", "Meat", "Veg" },
	Quartz = { "Veg", "Sweet", "Meat" },
	Scarab = { "Meat", "Sweet", "Veg" },
	Ember = { "Meat", "Sweet", "Veg" },
	Magmo = { "Meat", "Veg", "Sweet" },
	Phantom = { "Sweet", "Meat", "Veg" },
	Oculus = { "Meat", "Sweet", "Veg" },
	Ignis = { "Meat", "Veg", "Sweet" },
	Void = { "Sweet", "Meat", "Veg" },
}

-- Afinidade elemental base (Config/Elements; decisão do dono, 19/12/2026). Elemento raro (Arcano,
-- Vazio, Astral) só a partir de Épico. Fora do MVP: PROVISÓRIO.
local elements: { [string]: string } = {
	Mossy = "Sylvan", Shroom = "Sylvan", Bark = "Sylvan", Sylvar = "Sylvan", Runebark = "Sylvan",
	Grumble = "Titanic", Void = "Void",
	Bloomback = "Sylvan",
	Prickle = "Sylvan", Sandbit = "Titanic", Djinn = "Igneous", Quartz = "Arcane", Scarab = "Astral",
	Ember = "Igneous", Magmo = "Igneous", Phantom = "Abyssal", Oculus = "Arcane", Ignis = "Igneous",
}

local ById: { [string]: SpeciesDef } = {}
for _, s in list do
	s.Element = elements[s.Id] or "Sylvan"
	local t = tastes[s.Id] or { "Veg", "Sweet", "Meat" }
	s.Tastes = { Love = t[1], Like = t[2], Dislike = t[3] }
	ById[s.Id] = s
end

return { List = list, ById = ById }
