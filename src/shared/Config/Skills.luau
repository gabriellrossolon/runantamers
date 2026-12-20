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

	-- Bloomback — defesa e investidas.
	QuillFan = { Id = "QuillFan", Slot = 1, Kind = "Projectile", Damage = 3.2, Cooldown = 4.5, Hits = 3, Travel = .28, Interval = .1, Slow = 2, VfxAs = "Barrage" },
	BudShell = { Id = "BudShell", Slot = 2, Kind = "Shield", Damage = 0, Cooldown = 12, Shield = 5, Heal = .18, VfxAs = "Shield" },
	BriarRoll = { Id = "BriarRoll", Slot = 3, Kind = "Dash", Damage = 11, Cooldown = 16, Hits = 3, Travel = .22, Interval = .41, Ramp = 1.4, Heavy = true, VfxAs = "Rush" },
	-- Mossy — Suporte.
	Seed = { Id = "Seed", Slot = 1, Kind = "Projectile", Damage = 3, Cooldown = 4, Travel = 0.3, TeamHeal = 0.04 },
	Bloom = { Id = "Bloom", Slot = 2, Kind = "Regen", Damage = 0, Cooldown = 11, Hits = 5, Travel = 0.25, Interval = 0.8, TeamHeal = 0.06 },
	Garden = { Id = "Garden", Slot = 3, Kind = "Summon", Damage = 10, Cooldown = 16, Hits = 6, Travel = 0.7, Interval = 1, Heavy = true },
	-- Shroom — Corrosivo.
	Spore = { Id = "Spore", Slot = 1, Kind = "Projectile", Damage = 2.6, Cooldown = 4, Travel = 0.34, Poison = 1 },
	ToxicCloud = { Id = "ToxicCloud", Slot = 2, Kind = "Zone", Damage = 3, Cooldown = 10, Hits = 4, Travel = 0.45, Interval = 0.9, Poison = 1 },
	FungalBlast = { Id = "FungalBlast", Slot = 3, Kind = "Erupt", Damage = 7, Cooldown = 15, Travel = 0.4, Detonate = 1.7, Heavy = true },
	-- Bark — Lutador.
	Branch = { Id = "Branch", Slot = 1, Kind = "Dash", Damage = 3.6, Cooldown = 4.5, Travel = 0.15 },
	BarkSkin = { Id = "BarkSkin", Slot = 2, Kind = "Shield", Damage = 0, Cooldown = 11, Shield = 6, Heal = 0.12 },
	ForestFury = { Id = "ForestFury", Slot = 3, Kind = "Dash", Damage = 12, Cooldown = 16, Hits = 4, Travel = 0.15, Interval = 0.22, Ramp = 1.2, Heavy = true, VfxAs = "Rush" },
	-- Grumble — Controlador.
	Pebble = { Id = "Pebble", Slot = 1, Kind = "Projectile", Damage = 3.2, Cooldown = 4.5, Travel = 0.32, Slow = 3 },
	RootSnare = { Id = "RootSnare", Slot = 2, Kind = "Erupt", Damage = 2, Cooldown = 12, Travel = 0.35, Root = 2.5 },
	Rockfall = { Id = "Rockfall", Slot = 3, Kind = "Rain", Damage = 11, Cooldown = 15, Hits = 5, Travel = 0.9, Interval = 0.2, Heavy = true },
	-- Sylvar — Atacante.
	Gust = { Id = "Gust", Slot = 1, Kind = "Projectile", Damage = 3.6, Cooldown = 4, Hits = 3, Travel = 0.22, Interval = 0.08 },
	HunterMark = { Id = "HunterMark", Slot = 2, Kind = "Hex", Damage = 1, Cooldown = 10, Travel = 0.3, Mark = 6 },
	StarBeam = { Id = "StarBeam", Slot = 3, Kind = "Beam", Damage = 12, Cooldown = 16, Hits = 6, Travel = 0.12, Interval = 0.5, Ramp = 1.5, Heavy = true },
	-- Void — Caos.
	Rift = { Id = "Rift", Slot = 1, Kind = "Projectile", Damage = 3.4, Cooldown = 4.5, Hits = 2, Travel = 0.2, Interval = 0.14 },
	VoidHex = { Id = "VoidHex", Slot = 2, Kind = "Hex", Damage = 1.5, Cooldown = 11, Travel = 0.3, Vulnerable = 6 },
	AbyssBeam = { Id = "AbyssBeam", Slot = 3, Kind = "Beam", Damage = 10, Cooldown = 16, Hits = 6, Travel = 0.12, Interval = 0.5, Drain = 0.5, Heavy = true },
	-- Runebark — Guardião (chefe).
	Thorns = { Id = "Thorns", Slot = 1, Kind = "Projectile", Damage = 3.4, Cooldown = 4.5, Hits = 2, Travel = 0.26, Interval = 0.12, Slow = 2 },
	SapGuard = { Id = "SapGuard", Slot = 2, Kind = "Shield", Damage = 1.5, Cooldown = 10, Shield = 4, Heal = .15, VfxAs = "Shield" },
	BriarSurge = { Id = "BriarSurge", Slot = 3, Kind = "Area", Damage = 10.5, Cooldown = 15, Travel = .28, Hits = 3, Interval = .28, Root = 1.5, Heavy = true, VfxAs = "Nova" },
}

-- Ataque de entrada (pedido do dono, 18/12/2026): ao trocar de líder na luta, quem entra vai da
-- plateia ao campo e já solta este golpe. Slot 0 = não ocupa botão. PROVISÓRIO.
-- Entry = como entra (docs/PODERES.md §5): Slam (salto esmagador), Meteor (cai do céu), Dash (investida
-- rasante), Sprout (mergulha e brota do chão), Rift (some numa fenda e reaparece). Arrive = segundos
-- da plateia até o campo (é a carga do golpe). O efeito liga a entrada ao kit da espécie.
local Entrances: { [string]: SkillDef } = {
	RoseLanding = { Id = "RoseLanding", Slot = 0, Kind = "Area", Damage = 5, Cooldown = 0, Travel = .32, VfxAs = "Nova", Entry = "Sprout", Arrive = .85, Root = 1.5 },
	SproutSlam = { Id = "SproutSlam", Slot = 0, Kind = "Area", Damage = 4, Cooldown = 0, Travel = 0.3, VfxAs = "Nova", Entry = "Sprout", Arrive = 0.85, TeamHeal = 0.08 },
	SporeAmbush = { Id = "SporeAmbush", Slot = 0, Kind = "Projectile", Damage = 4.5, Cooldown = 0, Hits = 2, Travel = 0.22, Interval = 0.14, VfxAs = "Barrage", Entry = "Sprout", Arrive = 0.85, Poison = 1 },
	RootQuake = { Id = "RootQuake", Slot = 0, Kind = "Area", Damage = 5, Cooldown = 0, Travel = 0.3, VfxAs = "Nova", Entry = "Slam", Arrive = 0.7, Shield = 4 },
	Heartwood = { Id = "Heartwood", Slot = 0, Kind = "Area", Damage = 6, Cooldown = 0, Travel = .38, VfxAs = "Nova", Entry = "Slam", Arrive = 0.75, Root = 1.5 },
	BoulderDrop = { Id = "BoulderDrop", Slot = 0, Kind = "Area", Damage = 5.5, Cooldown = 0, Travel = 0.3, VfxAs = "Nova", Entry = "Meteor", Arrive = 0.9, Slow = 3 },
	GaleStrike = { Id = "GaleStrike", Slot = 0, Kind = "Dash", Damage = 5, Cooldown = 0, Hits = 2, Travel = 0.14, Interval = 0.2, VfxAs = "Rush", Entry = "Dash", Arrive = 0.42, Mark = 6 },
	Eclipse = { Id = "Eclipse", Slot = 0, Kind = "Area", Damage = 5.5, Cooldown = 0, Travel = 0.32, VfxAs = "Nova", Entry = "Rift", Arrive = 0.8, Vulnerable = 5 },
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
}

local function entranceFor(speciesId: string): SkillDef
	return Skills[EntranceBySpecies[speciesId] or "GrandEntrance"]
end

-- Espécie -> { Q, R, F } (docs/PODERES.md).
local BySpecies: { [string]: { string } } = {
	Mossy = { "Seed", "Bloom", "Garden" },
	Bloomback = { "QuillFan", "BudShell", "BriarRoll" },
	Shroom = { "Spore", "ToxicCloud", "FungalBlast" },
	Bark = { "Branch", "BarkSkin", "ForestFury" },
	Runebark = { "Thorns", "SapGuard", "BriarSurge" },
	Grumble = { "Pebble", "RootSnare", "Rockfall" },
	Sylvar = { "Gust", "HunterMark", "StarBeam" },
	Void = { "Rift", "VoidHex", "AbyssBeam" },
	-- Fora do MVP: genéricos.
	Prickle = { "Bolt", "Shield", "Barrage" },
	Sandbit = { "Dash", "Heal", "Nova" },
	Djinn = { "Bolt", "Shield", "Barrage" },
	Quartz = { "Burst", "Shield", "Nova" },
	Scarab = { "Dash", "Shield", "Rush" },
	Ember = { "Bolt", "Heal", "Nova" },
	Magmo = { "Burst", "Shield", "Rush" },
	Phantom = { "Dash", "Heal", "Barrage" },
	Oculus = { "Bolt", "Shield", "Nova" },
	Ignis = { "Bolt", "Heal", "Nova" },
}

local function forSpecies(speciesId: string): { string }
	return BySpecies[speciesId] or { "Bolt", "Shield", "Nova" }
end

return { ById = Skills, BySpecies = BySpecies, Persist = Persist, SlotCount = 3, forSpecies = forSpecies, entranceFor = entranceFor }
