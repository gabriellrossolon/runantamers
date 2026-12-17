--!strict
-- Biomas (GDD §3). PROVISÓRIO. Open = jogável agora (E1: só a Floresta; os outros chegam como mundos).

export type BiomeDef = {
	Id: string,
	Order: number,
	Open: boolean,
	Power: number, -- multiplica força, vida e recompensa dos monstros do bioma
	MaxActiveSpawns: number,
	RespawnDelay: NumberRange, -- segundos
	RarityWeights: { [string]: number },
	SecretChance: number, -- chance por spawn de virar criatura secreta (Void)
	-- Área do bioma no place dele: pontos de spawn extras espalhados por toda ela (fora do acampamento).
	Area: { Center: Vector3, Radius: number, Avoid: Vector3, AvoidRadius: number, Points: number }?,
}

local Biomes: { [string]: BiomeDef } = {
	Forest = {
		Id = "Forest",
		Order = 1,
		Open = true,
		Power = 1,
		MaxActiveSpawns = 18,
		Area = { Center = Vector3.new(0, 0, 140), Radius = 270, Avoid = Vector3.new(0, 0, 0), AvoidRadius = 45, Points = 45 },
		RespawnDelay = NumberRange.new(6, 12),
		RarityWeights = { Common = 60, Uncommon = 25, Rare = 10, Epic = 4, Legendary = 1 },
		SecretChance = 0.002,
	},
	Desert = {
		Id = "Desert",
		Order = 2,
		Open = false,
		Power = 3,
		MaxActiveSpawns = 10,
		RespawnDelay = NumberRange.new(6, 12),
		RarityWeights = { Common = 60, Uncommon = 25, Rare = 10, Epic = 4, Legendary = 1 },
		SecretChance = 0.002,
	},
	Volcano = {
		Id = "Volcano",
		Order = 3,
		Open = false,
		Power = 9,
		MaxActiveSpawns = 10,
		RespawnDelay = NumberRange.new(6, 12),
		RarityWeights = { Common = 60, Uncommon = 25, Rare = 10, Epic = 4, Legendary = 1 },
		SecretChance = 0.002,
	},
}

return Biomes
