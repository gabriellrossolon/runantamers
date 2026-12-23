--!strict
-- Poderes das criaturas (GDD §2b). PROVISÓRIO.
-- Categorias e kits: docs/PODERES.md. Cada espécie tem 3 poderes: comum (Q), utilidade (R), assinatura (F).
-- Dano = poder da criatura × Damage. Heal cura fração da vida máxima. Shield anula o próximo golpe avisado.
-- Status (veneno, lentidão, raiz, vulnerável, marca) usam os números de Config.Combat.Status.
-- Strategy (ARCHITECTURE.md §9): Kind = forma de entrega (visual e comportamento); os efeitos (Damage,
-- Heal, Shield) são estratégias independentes aplicadas pelo SkillService. Novo poder = só dados aqui.

export type SkillDef = {
	Id: string,
	Slot: number, -- 0 = entrada, 1 = comum (Q), 2 = utilidade (R), 3 = assinatura (F)
	Kind: string, -- entrega: Projectile | Beam | Dash | Area | Erupt | Hex | Rain | Zone | Summon | Regen | Heal | Shield
	Damage: number,
	Cooldown: number,
	Heavy: boolean?, -- assinatura: carga maior e efeitos grandes
	Heal: number?,
	Shield: number?, -- segundos de escudo
	Hits: number?, -- parcelas do dano total (ou pulsos da zona/raio/cura)
	Travel: number?, -- da soltura ao primeiro contato
	Interval: number?, -- entre contatos
	Ramp: number?, -- a última parcela vale (1 + Ramp) × a primeira (raio crescente, golpe final do combo)
	Drain: number?, -- fração do dano que volta como vida para a criatura
	TeamHeal: number?, -- fração da vida máxima curada em cada criatura viva do time, por contato
	Poison: number?, -- acúmulos de veneno por contato
	Slow: number?, -- segundos de lentidão
	Root: number?, -- segundos enraizado (interrompe o golpe avisado)
	Vulnerable: number?, -- segundos vulnerável
	Mark: number?, -- segundos de marca (próximo poder crítico)
	Detonate: number?, -- dano extra por acúmulo de veneno consumido (× poder da criatura)
	VfxAs: string?, -- efeito visual de outro poder
	Spread: boolean?, -- tiros em leque (visual)
	-- Efeitos de classe (Config/Classes, docs/CLASSES.md), em segundos. Time: Fortify, Empower, Haste,
	-- Thorns, Inspire (na soltura do poder). Selvagem: Weaken, Stun, Taunt (no contato).
	Fortify: number?,
	Empower: number?,
	Haste: number?,
	Thorns: number?,
	Inspire: number?,
	Weaken: number?,
	Stun: number?,
	Taunt: number?,
	Entry: string?, -- só entradas: como chega ao campo
	Arrive: number?, -- só entradas: segundos da plateia até o campo
}

-- Entregas que seguem valendo depois da troca de líder (o poder já saiu da criatura).
local Persist: { [string]: boolean } = { Projectile = true, Rain = true, Zone = true, Summon = true, Regen = true, Hex = true, Erupt = true }

local Skills: { [string]: SkillDef } = {
	-- Genéricos (espécies fora do MVP usam estes até ganharem kit próprio).
	Bolt = { Id = "Bolt", Slot = 1, Kind = "Projectile", Damage = 3, Cooldown = 4, Travel = 0.28 },
	Burst = { Id = "Burst", Slot = 1, Kind = "Area", Damage = 3, Cooldown = 4.5, Travel = 0.3 },
	Dash = { Id = "Dash", Slot = 1, Kind = "Dash", Damage = 3.5, Cooldown = 5, Travel = 0.15 },
	Heal = { Id = "Heal", Slot = 2, Kind = "Heal", Damage = 0, Cooldown = 9, Heal = 0.35 },
	Shield = { Id = "Shield", Slot = 2, Kind = "Shield", Damage = 1.5, Cooldown = 9, Shield = 6 },
	Nova = { Id = "Nova", Slot = 3, Kind = "Area", Damage = 10, Cooldown = 15, Travel = 0.45, Heavy = true },
	Barrage = { Id = "Barrage", Slot = 3, Kind = "Projectile", Damage = 10, Cooldown = 15, Hits = 5, Travel = 0.25, Interval = 0.09, Heavy = true },
	Rush = { Id = "Rush", Slot = 3, Kind = "Dash", Damage = 11, Cooldown = 16, Hits = 3, Travel = 0.15, Interval = 0.24, Heavy = true },

	-- Repertório compartilhado (dono, 22/12/2026; docs/PODERES.md). Vários bichos podem ter o mesmo poder:
	-- o dano escala com a força de cada um e a cara (cor, tipo do tiro) vem da espécie (CombatStyles.Shot).
	-- Buff/debuff só onde faz sentido; o resto é dano puro.
	-- Q (comum): quase todo dano puro.
	Strike = { Id = "Strike", Slot = 1, Kind = "Dash", Damage = 3.6, Cooldown = 4.5, Travel = .15 },
	Claws = { Id = "Claws", Slot = 1, Kind = "Dash", Damage = 3.1, Cooldown = 3.2, Hits = 3, Travel = .12, Interval = .12 },
	PowerShot = { Id = "PowerShot", Slot = 1, Kind = "Projectile", Damage = 3.8, Cooldown = 4, Travel = .25 },
	Volley = { Id = "Volley", Slot = 1, Kind = "Projectile", Damage = 3.1, Cooldown = 3.2, Hits = 3, Travel = .22, Interval = .08 },
	Fan = { Id = "Fan", Slot = 1, Kind = "Projectile", Damage = 3.4, Cooldown = 4.5, Hits = 3, Travel = .28, Interval = .1, Spread = true },
	VenomShot = { Id = "VenomShot", Slot = 1, Kind = "Projectile", Damage = 2.4, Cooldown = 3.2, Travel = .34, Poison = 1 },
	LifeSeed = { Id = "LifeSeed", Slot = 1, Kind = "Projectile", Damage = 3, Cooldown = 4, Travel = .3, TeamHeal = .04 },
	-- R (utilidade): aqui moram os efeitos de classe.
	BarkSkin = { Id = "BarkSkin", Slot = 2, Kind = "Shield", Damage = 0, Cooldown = 11, Shield = 6, Fortify = 6, Taunt = 6 },
	ThornShell = { Id = "ThornShell", Slot = 2, Kind = "Shield", Damage = 0, Cooldown = 12, Shield = 5, Thorns = 8 },
	Snare = { Id = "Snare", Slot = 2, Kind = "Erupt", Damage = 2, Cooldown = 12, Travel = .35, Root = 2.5 },
	ToxicCloud = { Id = "ToxicCloud", Slot = 2, Kind = "Zone", Damage = 3, Cooldown = 9, Hits = 4, Travel = .45, Interval = .9, Poison = 1, Weaken = 3 },
	Bloom = { Id = "Bloom", Slot = 2, Kind = "Regen", Damage = 0, Cooldown = 11, Hits = 5, Travel = .25, Interval = .8, TeamHeal = .06 },
	Harmony = { Id = "Harmony", Slot = 2, Kind = "Regen", Damage = 0, Cooldown = 12, Hits = 3, Travel = .25, Interval = .8, TeamHeal = .03, Haste = 8, Inspire = 8 },
	HunterMark = { Id = "HunterMark", Slot = 2, Kind = "Hex", Damage = 1, Cooldown = 10, Travel = .3, Mark = 6, Haste = 6 },
	PressureJet = { Id = "PressureJet", Slot = 2, Kind = "Beam", Damage = 3.5, Cooldown = 8, Hits = 3, Travel = .12, Interval = .3, Haste = 6 },
	Curse = { Id = "Curse", Slot = 2, Kind = "Hex", Damage = 1.5, Cooldown = 11, Travel = .3, Vulnerable = 6 },
	-- F (assinatura, Heavy): dano grande; efeito só quando é a cara do poder.
	Quake = { Id = "Quake", Slot = 3, Kind = "Area", Damage = 10.5, Cooldown = 15, Travel = .45, Taunt = 6, Heavy = true, VfxAs = "Nova" },
	Fury = { Id = "Fury", Slot = 3, Kind = "Dash", Damage = 12, Cooldown = 16, Hits = 4, Travel = .15, Interval = .22, Ramp = 1.2, Heavy = true, VfxAs = "Rush" },
	Rockfall = { Id = "Rockfall", Slot = 3, Kind = "Rain", Damage = 11, Cooldown = 15, Hits = 5, Travel = .9, Interval = .2, Stun = 1.2, Heavy = true },
	GiantWeb = { Id = "GiantWeb", Slot = 3, Kind = "Zone", Damage = 12, Cooldown = 17, Hits = 5, Travel = .5, Interval = .6, Root = 1, Heavy = true },
	ToxicBurst = { Id = "ToxicBurst", Slot = 3, Kind = "Erupt", Damage = 8, Cooldown = 14, Travel = .4, Detonate = 1.7, Heavy = true },
	Garden = { Id = "Garden", Slot = 3, Kind = "Summon", Damage = 10, Cooldown = 16, Hits = 6, Travel = .7, Interval = 1, Empower = 8, Heavy = true },
	Symphony = { Id = "Symphony", Slot = 3, Kind = "Zone", Damage = 10, Cooldown = 16, Hits = 5, Travel = .4, Interval = .6, Heavy = true },
	Tide = { Id = "Tide", Slot = 3, Kind = "Area", Damage = 9.5, Cooldown = 12, Hits = 5, Travel = .4, Interval = .22, Heavy = true, VfxAs = "Nova" },
	DrainBeam = { Id = "DrainBeam", Slot = 3, Kind = "Beam", Damage = 10, Cooldown = 16, Hits = 6, Travel = .12, Interval = .5, Drain = .5, Heavy = true },
	Explosion = { Id = "Explosion", Slot = 3, Kind = "Area", Damage = 11.5, Cooldown = 16, Hits = 2, Travel = .45, Interval = .35, Ramp = 1.3, Heavy = true, VfxAs = "Nova" },
	Bombard = { Id = "Bombard", Slot = 3, Kind = "Rain", Damage = 13, Cooldown = 17, Hits = 5, Travel = .9, Interval = .2, Heavy = true },
}

-- Ataque de entrada (pedido do dono, 18/12/2026): ao trocar de líder na luta, quem entra vai da
-- plateia ao campo e já solta este golpe. Slot 0 = não ocupa botão. PROVISÓRIO.
-- Entry = como entra (docs/PODERES.md §5): Slam (salto esmagador), Meteor (cai do céu), Dash (investida
-- rasante), Sprout (mergulha e brota do chão), Rift (some numa fenda e reaparece). Arrive = segundos
-- da plateia até o campo (é a carga do golpe). O efeito liga a entrada ao kit da espécie.
local Entrances: { [string]: SkillDef } = {
	RoseLanding = { Id = "RoseLanding", Slot = 0, Kind = "Area", Damage = 5, Cooldown = 0, Travel = .32, VfxAs = "Nova", Entry = "Sprout", Arrive = .85, Thorns = 6 },
	SproutSlam = { Id = "SproutSlam", Slot = 0, Kind = "Area", Damage = 4, Cooldown = 0, Travel = 0.3, VfxAs = "Nova", Entry = "Sprout", Arrive = 0.85, TeamHeal = 0.08 },
	SporeAmbush = { Id = "SporeAmbush", Slot = 0, Kind = "Projectile", Damage = 4.5, Cooldown = 0, Hits = 2, Travel = 0.22, Interval = 0.14, VfxAs = "Barrage", Entry = "Sprout", Arrive = 0.85, Poison = 1 },
	RootQuake = { Id = "RootQuake", Slot = 0, Kind = "Area", Damage = 5, Cooldown = 0, Travel = 0.3, VfxAs = "Nova", Entry = "Slam", Arrive = 0.7, Fortify = 5, Taunt = 5 },
	Heartwood = { Id = "Heartwood", Slot = 0, Kind = "Area", Damage = 6, Cooldown = 0, Travel = .38, VfxAs = "Nova", Entry = "Slam", Arrive = 0.75, Fortify = 5 },
	BoulderDrop = { Id = "BoulderDrop", Slot = 0, Kind = "Area", Damage = 5.5, Cooldown = 0, Travel = 0.3, VfxAs = "Nova", Entry = "Meteor", Arrive = 0.9, Slow = 3 },
	GaleStrike = { Id = "GaleStrike", Slot = 0, Kind = "Dash", Damage = 5, Cooldown = 0, Hits = 2, Travel = 0.14, Interval = 0.2, VfxAs = "Rush", Entry = "Dash", Arrive = 0.42, Mark = 6 },
	Eclipse = { Id = "Eclipse", Slot = 0, Kind = "Area", Damage = 5.5, Cooldown = 0, Travel = 0.32, VfxAs = "Nova", Entry = "Rift", Arrive = 0.8, Vulnerable = 5 },
	DewSplash = { Id = "DewSplash", Slot = 0, Kind = "Area", Damage = 4, Cooldown = 0, Travel = .3, VfxAs = "Nova", Entry = "Sprout", Arrive = .8, Haste = 5 },
	CinderDrop = { Id = "CinderDrop", Slot = 0, Kind = "Area", Damage = 5.5, Cooldown = 0, Travel = .3, VfxAs = "Nova", Entry = "Meteor", Arrive = .9, Vulnerable = 4 },
	Resonance = { Id = "Resonance", Slot = 0, Kind = "Area", Damage = 5, Cooldown = 0, Travel = .3, VfxAs = "Nova", Entry = "Slam", Arrive = .75, Haste = 6 },
	SilkDescent = { Id = "SilkDescent", Slot = 0, Kind = "Area", Damage = 5.5, Cooldown = 0, Travel = .3, VfxAs = "Nova", Entry = "Meteor", Arrive = .9, Root = 1.5 },
	Moonrise = { Id = "Moonrise", Slot = 0, Kind = "Area", Damage = 6, Cooldown = 0, Travel = .32, VfxAs = "Nova", Entry = "Rift", Arrive = .8, Vulnerable = 4 },
	GrandEntrance = { Id = "GrandEntrance", Slot = 0, Kind = "Area", Damage = 5, Cooldown = 0, Travel = 0.3, VfxAs = "Nova", Entry = "Slam", Arrive = 0.7 },
}
for id, def in Entrances do
	Skills[id] = def
end

local EntranceBySpecies: { [string]: string } = {
	Mossy = "SproutSlam",
	Bloomback = "RoseLanding",
	Shroom = "SporeAmbush",
	Bark = "RootQuake",
	Runebark = "Heartwood",
	Grumble = "BoulderDrop",
	Sylvar = "GaleStrike",
	Void = "Eclipse",
	Dewy = "DewSplash",
	Wick = "CinderDrop",
	Chime = "Resonance",
	Loom = "SilkDescent",
	Eclipse = "Moonrise",
}

local function entranceFor(speciesId: string): SkillDef
	return Skills[EntranceBySpecies[speciesId] or "GrandEntrance"]
end

-- Espécie -> { Q, R, F } (docs/PODERES.md). Escolha do repertório acima; repetir é permitido.
local BySpecies: { [string]: { string } } = {
	Bark = { "Strike", "BarkSkin", "Fury" },
	Bloomback = { "Strike", "ThornShell", "Fury" },
	Runebark = { "Strike", "BarkSkin", "Quake" },
	Grumble = { "Fan", "Snare", "Rockfall" },
	Shroom = { "VenomShot", "ToxicCloud", "ToxicBurst" },
	Loom = { "Fan", "Snare", "GiantWeb" },
	Mossy = { "LifeSeed", "Bloom", "Garden" },
	Chime = { "Volley", "Harmony", "Symphony" },
	Sylvar = { "Claws", "HunterMark", "Fury" },
	Dewy = { "Volley", "PressureJet", "Tide" },
	Void = { "Claws", "Curse", "DrainBeam" },
	Wick = { "PowerShot", "Curse", "Explosion" },
	Eclipse = { "PowerShot", "Curse", "Bombard" },
}

local function forSpecies(speciesId: string): { string }
	return BySpecies[speciesId] or { "Bolt", "Shield", "Nova" }
end

-- Despertar Rúnico (A3, dono 22/12/2026; docs/DESPERTAR.md): 4º poder (Slot 4, tecla T), sem recarga.
-- Sai com a Energia Rúnica cheia (Config.Combat.Awakening). Versão turbinada dos efeitos da classe; os
-- efeitos de equipe continuam depois da troca. PROVISÓRIO.
local Awakenings: { [string]: SkillDef } = {
	-- Guardião
	RootBastion = { Id = "RootBastion", Slot = 4, Kind = "Shield", Damage = 0, Cooldown = 0, Shield = 8, Heal = .15, Fortify = 10, Taunt = 10, Heavy = true, VfxAs = "Shield" },
	BloomFortress = { Id = "BloomFortress", Slot = 4, Kind = "Shield", Damage = 0, Cooldown = 0, Shield = 6, Heal = .2, Thorns = 12, Heavy = true, VfxAs = "Shield" },
	AncientHeart = { Id = "AncientHeart", Slot = 4, Kind = "Shield", Damage = 0, Cooldown = 0, Shield = 8, Heal = .15, Fortify = 10, Taunt = 8, Heavy = true, VfxAs = "Shield" },
	-- Controlador
	Earthquake = { Id = "Earthquake", Slot = 4, Kind = "Area", Damage = 20, Cooldown = 0, Hits = 3, Travel = .4, Interval = .3, Stun = 1.5, Slow = 6, Heavy = true, VfxAs = "Nova" },
	Pestilence = { Id = "Pestilence", Slot = 4, Kind = "Zone", Damage = 12, Cooldown = 0, Hits = 6, Travel = .45, Interval = .6, Poison = 1, Weaken = 8, Heavy = true },
	SilkCocoon = { Id = "SilkCocoon", Slot = 4, Kind = "Hex", Damage = 14, Cooldown = 0, Travel = .35, Root = 4, Weaken = 8, Heavy = true },
	-- Suporte
	SacredGrove = { Id = "SacredGrove", Slot = 4, Kind = "Regen", Damage = 0, Cooldown = 0, Hits = 7, Travel = .3, Interval = .8, TeamHeal = .05, Empower = 10, Heavy = true },
	GrandConcert = { Id = "GrandConcert", Slot = 4, Kind = "Zone", Damage = 14, Cooldown = 0, Hits = 4, Travel = .4, Interval = .5, Inspire = 10, Haste = 10, Empower = 10, Heavy = true },
	-- Duelista
	WindDance = { Id = "WindDance", Slot = 4, Kind = "Dash", Damage = 22, Cooldown = 0, Hits = 8, Travel = .15, Interval = .12, Ramp = .6, Haste = 10, Heavy = true, VfxAs = "Rush" },
	SwiftTide = { Id = "SwiftTide", Slot = 4, Kind = "Projectile", Damage = 20, Cooldown = 0, Hits = 6, Travel = .25, Interval = .12, Haste = 8, Heavy = true, VfxAs = "Barrage" },
	-- Assaltante
	VoidCollapse = { Id = "VoidCollapse", Slot = 4, Kind = "Erupt", Damage = 24, Cooldown = 0, Hits = 4, Travel = .4, Interval = .25, Vulnerable = 8, Drain = .5, Heavy = true },
	Supernova = { Id = "Supernova", Slot = 4, Kind = "Area", Damage = 28, Cooldown = 0, Travel = .5, Heavy = true, VfxAs = "Nova" },
	Moonfall = { Id = "Moonfall", Slot = 4, Kind = "Rain", Damage = 24, Cooldown = 0, Hits = 6, Travel = .9, Interval = .2, Mark = 6, Heavy = true },
}
for id, def in Awakenings do
	Skills[id] = def
end

local AwakeningBySpecies: { [string]: string } = {
	Bark = "RootBastion", Bloomback = "BloomFortress", Runebark = "AncientHeart",
	Grumble = "Earthquake", Shroom = "Pestilence", Loom = "SilkCocoon",
	Mossy = "SacredGrove", Chime = "GrandConcert",
	Sylvar = "WindDance", Dewy = "SwiftTide",
	Void = "VoidCollapse", Wick = "Supernova", Eclipse = "Moonfall",
}

local function awakeningFor(speciesId: string): SkillDef?
	local id = AwakeningBySpecies[speciesId]
	return if id then Skills[id] else nil
end

return {
	ById = Skills, BySpecies = BySpecies, Persist = Persist, SlotCount = 3, forSpecies = forSpecies, entranceFor = entranceFor,
	AwakeningSlot = 4, AwakeningBySpecies = AwakeningBySpecies, awakeningFor = awakeningFor,
}
