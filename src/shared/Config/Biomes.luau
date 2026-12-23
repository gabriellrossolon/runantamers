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
	-- Floresta: os pontos são gerados por região (PointsPerRunan × ForestZones.Share), somados aos do mapa.
	Area: { Center: Vector3, Radius: number, Avoid: Vector3, AvoidRadius: number, Points: number, PointsPerRunan: number? }?,
}

local Biomes: { [string]: BiomeDef } = {
	Forest = {
		Id = "Forest",
		Order = 1,
		Open = true,
		Power = 1,
		-- 22/12/2026 (dono: "tem áreas com alguns bichos e áreas completamente vazias"): eram 86 Runans
		-- para ~1,75 milhão de studs² (um a cada ~140 studs). Agora ~200, um a cada ~90 studs; cota por
		-- região em ForestZones.Share (soma 198). PROVISÓRIO
		MaxActiveSpawns = 198,
		Population = { Min = 190, Max = 198 },
		-- Grupos: às vezes nascem 1–2 companheiros da mesma espécie em pontos vizinhos (família/bando).
		Pack = { Chance = 0.45, Min = 1, Max = 2, Radius = 26 },
		SpawnAwayFromPlayers = 70,
		-- Pontos gerados no servidor em todas as regiões (as internas também, além dos 72 do mapa):
		-- 3 pontos principais por Runan da cota, para sempre sobrar ponto livre longe dos jogadores.
		Area = { Center = Vector3.new(0, 0, 144), Radius = 740, Avoid = Vector3.new(0, 0, -478), AvoidRadius = 58, Points = 0, PointsPerRunan = 3 },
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
		RarityWeights = {}, -- sem bichos com modelo ainda (dono, 21/12/2026)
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
		RarityWeights = {}, -- sem bichos com modelo ainda (dono, 21/12/2026)
		SecretChance = 0.002,
	},
}

return Biomes
