--!strict
-- Ajustes iniciais. A espécie mantém os atributos normais depois da captura.
export type Zone = {
	Power: number, Reward: number, Share: number, Color: Color3,
	RarityWeights: { [string]: number }, SecretChance: number,
	VariantBoost: number?, -- multiplica a chance de variante elemental (1 = normal)
}
local Forest = {}
Forest.Arena = Vector3.new(0,0,722)
Forest.Radius = 51
Forest.MapRadius = 768
Forest.LakeX = 565

function Forest.loopRadius(angle: number): number
	return 450 + 34*math.sin(3*angle) + 14*math.sin(7*angle)
end
-- Pesos refeitos em 19/12/2026 com as raridades novas (um degrau abaixo), mantendo os mesmos bichos em cada zona. PROVISÓRIO.
Forest.Zones = {
	Dew = { Power=1, Reward=1, Share=5, Color=Color3.fromRGB(142,247,159),
		RarityWeights={Common=100}, SecretChance=0, VariantBoost=1 },
	Amber = { Power=1.12, Reward=1.25, Share=4, Color=Color3.fromRGB(255,189,78),
		RarityWeights={Common=68, Uncommon=32}, SecretChance=0, VariantBoost=1.3 },
	Moon = { Power=1.25, Reward=1.6, Share=4, Color=Color3.fromRGB(194,156,255),
		RarityWeights={Common=14, Uncommon=62, Rare=21, Epic=3}, SecretChance=.0075, VariantBoost=1.6 },
	-- Anel externo (20/12/2026, pedido do dono: "a maioria dos locais a gente não acha bicho"):
	-- as 8 regiões de exploração também têm Runans. Mais longe = mais forte, mais raro e mais variante.
	-- Lado leste/sul (Cachoeiras, Pântano, Jardim) mais calmo; Desfiladeiro, Ruínas, Oco, Cogumelos e
	-- Picos mais perigosos. PROVISÓRIO.
	Falls = { Power=1.15, Reward=1.35, Share=7, Color=Color3.fromRGB(117,228,251),
		RarityWeights={Common=55, Uncommon=35, Rare=10}, SecretChance=.003, VariantBoost=2 },
	Fen = { Power=1.15, Reward=1.35, Share=7, Color=Color3.fromRGB(138,235,188),
		RarityWeights={Common=55, Uncommon=35, Rare=10}, SecretChance=.003, VariantBoost=2 },
	Bloom = { Power=1.15, Reward=1.35, Share=7, Color=Color3.fromRGB(255,195,224),
		RarityWeights={Common=50, Uncommon=35, Rare=12, Epic=3}, SecretChance=.003, VariantBoost=2 },
	Caps = { Power=1.25, Reward=1.6, Share=7, Color=Color3.fromRGB(255,149,176),
		RarityWeights={Common=35, Uncommon=40, Rare=20, Epic=5}, SecretChance=.005, VariantBoost=2.2 },
	Gorge = { Power=1.3, Reward=1.7, Share=7, Color=Color3.fromRGB(255,182,115),
		RarityWeights={Common=20, Uncommon=45, Rare=28, Epic=7}, SecretChance=.006, VariantBoost=2.4 },
	Ruins = { Power=1.3, Reward=1.7, Share=7, Color=Color3.fromRGB(223,224,163),
		RarityWeights={Common=20, Uncommon=45, Rare=28, Epic=7}, SecretChance=.008, VariantBoost=2.4 },
	Hollow = { Power=1.35, Reward=1.8, Share=7, Color=Color3.fromRGB(176,166,239),
		RarityWeights={Common=15, Uncommon=40, Rare=33, Epic=12}, SecretChance=.01, VariantBoost=2.6 },
	Peaks = { Power=1.35, Reward=1.8, Share=7, Color=Color3.fromRGB(193,235,255),
		RarityWeights={Common=15, Uncommon=40, Rare=33, Epic=12}, SecretChance=.01, VariantBoost=2.6 },
	Crown = { Power=1, Reward=1, Share=0, Color=Color3.fromRGB(192,255,100),
		RarityWeights={}, SecretChance=0 },
} :: {[string]: Zone}

-- Tema de cada sub-bioma (20/12/2026, pedido do dono: "cada sub-bioma mais propício a x tipo de bicho").
-- Favors: multiplica o peso da espécie (0 = não aparece ali). Elements: multiplica o peso das
-- variantes daquele elemento. Espécie/elemento fora da lista = 1. PROVISÓRIO.
Forest.Themes = {
	-- Orvalho: entrada calma, musgo e cogumelos.
	Dew = { Favors = { Mossy = 1.5 }, Elements = {} },
	-- Âmbar: mata quente e dourada; árvores vivas.
	Amber = { Favors = { Bark = 1.4 }, Elements = { Igneous = 1.6 } },
	-- Lua: noite mágica; espíritos e cogumelos brilhantes.
	Moon = { Favors = { Sylvar = 1.6, Shroom = 1.3 }, Elements = { Arcane = 1.6, Astral = 1.5, Void = 1.3 } },
	-- Cachoeiras: água e musgo; variantes abissais.
	Falls = { Favors = { Mossy = 1.7, Sylvar = 1.3, Grumble = 0.6 }, Elements = { Abyssal = 2.5 } },
	-- Pântano: lama, musgo e fungos.
	Fen = { Favors = { Mossy = 1.6, Shroom = 1.4 }, Elements = { Abyssal = 1.8, Sylvan = 1.8 } },
	-- Jardim florido: espíritos da floresta.
	Bloom = { Favors = { Bloomback = 2.5, Sylvar = 2, Mossy = 1.2, Grumble = 0.5 }, Elements = { Sylvan = 2, Arcane = 1.4 } },
	-- Cogumelos gigantes: terra dos Shroom.
	Caps = { Favors = { Shroom = 3, Mossy = 0.4 }, Elements = { Arcane = 2.2 } },
	-- Desfiladeiro: pedra e calor; golens.
	Gorge = { Favors = { Grumble = 2.2, Bark = 1.2, Shroom = 0.4 }, Elements = { Igneous = 2.2, Titanic = 1.8 } },
	-- Ruínas: pedra antiga e árvores velhas.
	Ruins = { Favors = { Grumble = 1.7, Bark = 1.7 }, Elements = { Titanic = 2, Arcane = 1.5 } },
	-- Oco: mata escura e roxa; o Vazio ronda.
	Hollow = { Favors = { Shroom = 1.6, Sylvar = 1.4, Bark = 1.3 }, Elements = { Void = 2.5, Arcane = 1.5 } },
	-- Picos: alto e frio; golens e espíritos estelares.
	Peaks = { Favors = { Grumble = 2.2, Sylvar = 1.3, Mossy = 0.5 }, Elements = { Astral = 2.2, Titanic = 1.6 } },
} :: {[string]: { Favors: {[string]: number}, Elements: {[string]: number} }}

-- Regiões de exploração, sem participação na rolagem de encontros.
Forest.Outer = { "Falls", "Gorge", "Ruins", "Hollow", "Caps", "Fen", "Bloom", "Peaks" }
Forest.Colors = {
	Falls = Color3.fromRGB(117,228,251),
	Gorge = Color3.fromRGB(255,182,115),
	Ruins = Color3.fromRGB(223,224,163),
	Hollow = Color3.fromRGB(176,166,239),
	Caps = Color3.fromRGB(255,149,176),
	Fen = Color3.fromRGB(138,235,188),
	Bloom = Color3.fromRGB(255,195,224),
	Peaks = Color3.fromRGB(193,235,255),
} :: {[string]: Color3}

function Forest.sector(x: number,z: number): string
	local angle = math.atan2(z-144,x) + .15*math.noise(x/164,z/164,1.7)
	return Forest.Outer[1 + math.floor(angle*4/math.pi+.5)%8]
end

-- A mata de raízes começa no fim dos pórticos e envolve a arena.
function Forest.inRoots(x: number,z: number): boolean
	local dz = z-Forest.Arena.Z
	return (x/119)^2 + (dz/133)^2 < 1 + .13*math.noise(x/55,z/55)
end

function Forest.at(pos: Vector3): string?
	local x,z = pos.X,pos.Z
	local r = math.sqrt(x*x+(z-144)^2)
	if r > Forest.MapRadius then return nil end
	if Forest.inRoots(x,z) then return "Crown" end
	if r > 305 + 24*math.noise(x/89,z/89) then return Forest.sector(x,z) end
	if z < 119 then return "Dew" end
	return if x>0 then "Amber" else "Moon"
end

function Forest.habitat(pos: Vector3): string?
	local zone = Forest.at(pos)
	local x,z = pos.X,pos.Z
	if not zone or not Forest.Zones[zone] or zone == "Crown" or x*x+z*z < 46^2 then return nil end
	if z > 254 and math.abs(x)<18 then return nil end
	return zone
end
return Forest
