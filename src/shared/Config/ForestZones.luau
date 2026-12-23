--!strict
-- Ajustes iniciais. A espécie mantém os atributos normais depois da captura.
export type Zone = {
	-- Share = quantos Runans vivem ali ao mesmo tempo (22/12/2026: proporcional à área andável da
	-- região, ~1 a cada 9 mil studs²; o Orvalho, primeira impressão, um pouco mais cheio). PROVISÓRIO.
	Power: number, Reward: number, Share: number, Color: Color3,
	RarityWeights: { [string]: number }, SecretChance: number,
	VariantBoost: number?, -- multiplica a chance de variante elemental (1 = normal)
	MaxStars: number?, -- teto de estrelas dos selvagens daqui (nil = Config.Stars.WildMax)
	NoColossal: boolean?, -- true = não nasce Colosso aqui
}
local Forest = {}
Forest.Arena = Vector3.new(0,0,722)
Forest.Radius = 51
Forest.MapRadius = 768
Forest.LakeX = 565

function Forest.loopRadius(angle: number): number
	return 450 + 34*math.sin(3*angle) + 14*math.sin(7*angle)
end
-- Entrada da Floresta (22/12/2026, dono: "o jogador spawna no meio de tudo e não sabe pra onde ir").
-- O portal fica na borda sul, de costas para o paredão; o chefe fica na ponta norte. O mapa é livre,
-- mas semi-linear: quanto mais longe da entrada, mais perigoso. As paisagens não mudaram de lugar;
-- os degraus seguem a distância de cada uma até aqui (Cerejeiras ~200, Brejo/Pinheiral ~500,
-- Orvalho ~560, Âmbar/Lua ~800, Cascatas/Cogumelos ~835, Ravina/Sombria/Ruínas ~1.100, chefe ~1.280).
Forest.Entrance = Vector3.new(0, 0, -478)
Forest.EntranceClear = 58 -- raio sem Runans em volta do portal

-- Degraus (PROVISÓRIO). Lendário selvagem (Eclipse) só no último degrau. Loom (Épico) segue fora de
-- Lua e Cogumelos (Themes). Share = quantos Runans vivem ali (proporcional à área).
Forest.Zones = {
	-- 1. Começo seguro: Cerejeiras, em volta do portal. Só comuns 1★, sem Colosso.
	Bloom = { Power=1, Reward=1, Share=21, Color=Color3.fromRGB(255,195,224),
		RarityWeights={Common=100}, SecretChance=0, VariantBoost=1, MaxStars=1, NoColossal=true },
	-- 2. Primeiros desvios: Brejo (oeste) e Pinheiral (leste). No máximo 2★.
	Fen = { Power=1.08, Reward=1.2, Share=21, Color=Color3.fromRGB(138,235,188),
		RarityWeights={Common=72, Uncommon=28}, SecretChance=0, VariantBoost=1.3, MaxStars=2 },
	Peaks = { Power=1.08, Reward=1.2, Share=20, Color=Color3.fromRGB(193,235,255),
		RarityWeights={Common=72, Uncommon=28}, SecretChance=0, VariantBoost=1.3, MaxStars=2 },
	-- 3. Clareira do Orvalho, no miolo: primeiros raros. No máximo 2★.
	Dew = { Power=1.14, Reward=1.35, Share=18, Color=Color3.fromRGB(142,247,159),
		RarityWeights={Common=55, Uncommon=37, Rare=8}, SecretChance=.002, VariantBoost=1.6, MaxStars=2 },
	-- 4. Mata do meio para o norte: Âmbar, Lua, Cascatas e Cogumelos. Épicos aparecem.
	Amber = { Power=1.2, Reward=1.5, Share=10, Color=Color3.fromRGB(255,189,78),
		RarityWeights={Common=32, Uncommon=44, Rare=20, Epic=4}, SecretChance=.004, VariantBoost=1.9 },
	Moon = { Power=1.2, Reward=1.5, Share=10, Color=Color3.fromRGB(194,156,255),
		RarityWeights={Common=32, Uncommon=44, Rare=20, Epic=4}, SecretChance=.006, VariantBoost=1.9 },
	Falls = { Power=1.25, Reward=1.6, Share=21, Color=Color3.fromRGB(117,228,251),
		RarityWeights={Common=25, Uncommon=42, Rare=26, Epic=7}, SecretChance=.005, VariantBoost=2.2 },
	Caps = { Power=1.25, Reward=1.6, Share=22, Color=Color3.fromRGB(255,149,176),
		RarityWeights={Common=25, Uncommon=42, Rare=26, Epic=7}, SecretChance=.005, VariantBoost=2.2 },
	-- 5. Ponta norte, em volta do chefe: Ravina, Sombria e Ruínas.
	Gorge = { Power=1.35, Reward=1.8, Share=20, Color=Color3.fromRGB(255,182,115),
		RarityWeights={Common=12, Uncommon=38, Rare=35, Epic=14, Legendary=0.75}, SecretChance=.01, VariantBoost=2.6 },
	Hollow = { Power=1.35, Reward=1.8, Share=20, Color=Color3.fromRGB(176,166,239),
		RarityWeights={Common=12, Uncommon=38, Rare=35, Epic=14, Legendary=0.75}, SecretChance=.01, VariantBoost=2.6 },
	Ruins = { Power=1.35, Reward=1.8, Share=15, Color=Color3.fromRGB(223,224,163),
		RarityWeights={Common=12, Uncommon=38, Rare=35, Epic=14, Legendary=0.75}, SecretChance=.01, VariantBoost=2.6 },
	Crown = { Power=1, Reward=1, Share=0, Color=Color3.fromRGB(192,255,100),
		RarityWeights={}, SecretChance=0 },
} :: {[string]: Zone}

-- Tema de cada sub-bioma (20/12/2026, pedido do dono: "cada sub-bioma mais propício a x tipo de bicho").
-- Favors: multiplica o peso da espécie (0 = não aparece ali). Elements: multiplica o peso das
-- variantes daquele elemento. Espécie/elemento fora da lista = 1. PROVISÓRIO.
Forest.Themes = {
	-- Orvalho: clareira do miolo, musgo e cogumelos.
	Dew = { Favors = { Mossy = 1.5, Dewy = 1.2 }, Elements = {} },
	-- Âmbar: mata quente e dourada; árvores vivas.
	Amber = { Favors = { Bark = 1.4, Wick = 1.8 }, Elements = { Igneous = 1.6 } },
	-- Lua: noite mágica; espíritos e cogumelos brilhantes.
	Moon = { Favors = { Sylvar = 1.6, Shroom = 1.3, Chime = 1.6, Loom = 0 }, Elements = { Arcane = 1.6, Astral = 1.5, Void = 1.3 } },
	-- Cachoeiras: água e musgo; variantes abissais.
	Falls = { Favors = { Mossy = 1.7, Sylvar = 1.3, Grumble = 0.6, Dewy = 2.5, Wick = 0.3 }, Elements = { Abyssal = 2.5 } },
	-- Pântano: lama, musgo e fungos.
	Fen = { Favors = { Mossy = 1.6, Shroom = 1.4, Dewy = 2, Wick = 0.4 }, Elements = { Abyssal = 1.8, Sylvan = 1.8 } },
	-- Jardim florido: espíritos da floresta.
	Bloom = { Favors = { Bloomback = 2.5, Sylvar = 2, Mossy = 1.2, Grumble = 0.5, Chime = 1.8, Loom = 0 }, Elements = { Sylvan = 2, Arcane = 1.4 } },
	-- Cogumelos gigantes: terra dos Shroom.
	Caps = { Favors = { Shroom = 3, Mossy = 0.4, Chime = 1.4, Loom = 0 }, Elements = { Arcane = 2.2 } },
	-- Desfiladeiro: pedra e calor; golens.
	Gorge = { Favors = { Grumble = 2.2, Bark = 1.2, Shroom = 0.4, Wick = 2.2 }, Elements = { Igneous = 2.2, Titanic = 1.8 } },
	-- Ruínas: pedra antiga e árvores velhas.
	Ruins = { Favors = { Grumble = 1.7, Bark = 1.7, Loom = 1.5 }, Elements = { Titanic = 2, Arcane = 1.5 } },
	-- Oco: mata escura e roxa; o Vazio ronda.
	Hollow = { Favors = { Shroom = 1.6, Sylvar = 1.4, Bark = 1.3, Loom = 2, Eclipse = 1.2 }, Elements = { Void = 2.5, Arcane = 1.5 } },
	-- Picos: alto e frio; golens e espíritos estelares.
	Peaks = { Favors = { Grumble = 2.2, Sylvar = 1.3, Mossy = 0.5, Eclipse = 2, Dewy = 0.4 }, Elements = { Astral = 2.2, Titanic = 1.6 } },
} :: {[string]: { Favors: {[string]: number}, Elements: {[string]: number} }}

-- Perigo mostrado no letreiro de entrada da zona, junto com a faixa de nível (Config.Levels.Zones).
-- 1 Tranquilo · 2 Desafiador · 3 Perigoso · 4 Muito perigoso (dono, 21/12/2026: "tomo um couro sem
-- entender nada"). A Coroa mostra "Santuário".
Forest.Danger = {
	Bloom = 1, Fen = 2, Peaks = 2, Dew = 2,
	Amber = 3, Moon = 3, Falls = 3, Caps = 3,
	Gorge = 4, Hollow = 4, Ruins = 4,
} :: {[string]: number}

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
	if not zone or not Forest.Zones[zone] or zone == "Crown" then return nil end
	local e = Forest.Entrance
	if (x-e.X)^2 + (z-e.Z)^2 < Forest.EntranceClear^2 then return nil end
	if z > 254 and math.abs(x)<18 then return nil end
	return zone
end
return Forest
