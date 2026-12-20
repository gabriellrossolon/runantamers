--!strict
-- Biomas (GDD §3). PROVISÓRIO. Open = jogável agora (E1: só a Floresta; os outros chegam como mundos).

export type BiomeDef = {
	Id: string,
	Order: number,
	Open: boolean,
	Power: number, -- multiplica força, vida e recompensa dos monstros do bioma
	MaxActiveSpawns: number,
	-- População viva mantida no bioma (pedido do dono, 18/12/2026): sorteia um alvo entre Min e Max e
	-- repõe cada criatura derrotada/domada depois de RespawnDelay, num ponto longe dos jogadores.
	Population: { Min: number, Max: number },
	Pack: { Chance: number, Min: number, Max: number, Radius: number }?,
	SpawnAwayFromPlayers: number, -- studs mínimos entre o ponto novo e qualquer jogador
	RespawnDelay: NumberRange, -- segundos
	RarityWeights: { [string]: number },
	SecretChance: number, -- chance por spawn de virar criatura secreta (Void)
	-- Área do bioma no place dele: pontos de spawn extras espalhados por toda ela (fora do acampamento).
	Area: { Center: Vector3, Radius: number, Avoid: Vector3, AvoidRadius: number, Points: number, OuterOnly: boolean? }?,
}

local Biomes: { [string]: BiomeDef } = {
	Forest = {
		Id = "Forest",
		Order = 1,
		Open = true,
		Power = 1,
		MaxActiveSpawns = 95,
		Population = { Min = 85, Max = 95 }, -- 20/12/2026: ~9 por região externa (cotas em ForestZones.Share). PROVISÓRIO
		-- Grupos: às vezes nascem 1–2 companheiros da mesma espécie em pontos vizinhos (família/bando).
		Pack = { Chance = 0.45, Min = 1, Max = 2, Radius = 26 },
		SpawnAwayFromPlayers = 70,
		-- Pontos gerados no servidor. Com habitats do mapa (AuthoredHabitats, só as 3 zonas internas),
		-- gera só no anel externo (OuterOnly) para as 8 regiões de exploração terem Runans.
		Area = { Center = Vector3.new(0, 0, 144), Radius = 740, Avoid = Vector3.new(0, 0, 0), AvoidRadius = 45, Points = 170, OuterOnly = true },
		RespawnDelay = NumberRange.new(3, 6),
		RarityWeights = { Common = 60, Uncommon = 25, Rare = 10, Epic = 4, Legendary = 1 },
		SecretChance = 0.002,
	},
	Desert = {
		Id = "Desert",
		Order = 2,
		Open = false,
		Power = 3,
		MaxActiveSpawns = 10,
		Population = { Min = 8, Max = 10 },
		SpawnAwayFromPlayers = 70,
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
		Population = { Min = 8, Max = 10 },
		SpawnAwayFromPlayers = 70,
		RespawnDelay = NumberRange.new(6, 12),
		RarityWeights = { Common = 60, Uncommon = 25, Rare = 10, Epic = 4, Legendary = 1 },
		SecretChance = 0.002,
	},
}

return Biomes
