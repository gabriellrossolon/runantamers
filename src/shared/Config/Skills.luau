--!strict
-- Poderes das criaturas (GDD §2b). PROVISÓRIO.
-- Modelos reaproveitados por várias espécies; cada espécie escolhe 1 poder leve (slot 1) e 1 forte (slot 2).
-- Dano = poder da criatura × Damage. Heal cura fração da vida máxima. Shield anula o próximo golpe avisado.
-- Strategy (ARCHITECTURE.md §9): Kind = forma de entrega (visual e comportamento); os efeitos (Damage,
-- Heal, Shield) são estratégias independentes aplicadas pelo SkillService. Novo poder = só dados aqui.

export type SkillDef = {
	Id: string,
	Slot: number, -- 1 = leve (Q), 2 = forte (F)
	Kind: string, -- Projectile | Area | Dash | Heal | Shield
	Damage: number,
	Cooldown: number,
	Heal: number?,
	Shield: number?, -- segundos de escudo
	Hits: number?, -- só visual (quantos projéteis/golpes)
}

local Skills: { [string]: SkillDef } = {
	Bolt = { Id = "Bolt", Slot = 1, Kind = "Projectile", Damage = 3, Cooldown = 4 },
	Burst = { Id = "Burst", Slot = 1, Kind = "Area", Damage = 3, Cooldown = 4.5 },
	Dash = { Id = "Dash", Slot = 1, Kind = "Dash", Damage = 3.5, Cooldown = 5 },
	Heal = { Id = "Heal", Slot = 1, Kind = "Heal", Damage = 0, Cooldown = 8, Heal = 0.35 },
	Shield = { Id = "Shield", Slot = 1, Kind = "Shield", Damage = 1.5, Cooldown = 7, Shield = 6 },
	Nova = { Id = "Nova", Slot = 2, Kind = "Area", Damage = 10, Cooldown = 15 },
	Barrage = { Id = "Barrage", Slot = 2, Kind = "Projectile", Damage = 10, Cooldown = 15, Hits = 5 },
	Rush = { Id = "Rush", Slot = 2, Kind = "Dash", Damage = 11, Cooldown = 16, Hits = 3 },
}

-- Espécie -> { poder 1, poder 2 }
local BySpecies: { [string]: { string } } = {
	Mossy = { "Bolt", "Nova" },
	Shroom = { "Heal", "Barrage" },
	Bark = { "Shield", "Rush" },
	Grumble = { "Burst", "Rush" },
	Sylvar = { "Bolt", "Barrage" },
	Prickle = { "Bolt", "Barrage" },
	Sandbit = { "Dash", "Nova" },
	Djinn = { "Shield", "Barrage" },
	Quartz = { "Burst", "Nova" },
	Scarab = { "Dash", "Rush" },
	Ember = { "Bolt", "Nova" },
	Magmo = { "Burst", "Rush" },
	Phantom = { "Dash", "Barrage" },
	Oculus = { "Shield", "Nova" },
	Ignis = { "Bolt", "Nova" },
	Void = { "Burst", "Nova" },
}

local function forSpecies(speciesId: string): { string }
	return BySpecies[speciesId] or { "Bolt", "Nova" }
end

return { ById = Skills, BySpecies = BySpecies, forSpecies = forSpecies }
