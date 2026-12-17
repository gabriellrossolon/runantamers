--!strict
-- Batalha estilo "Palworld" (GDD §2b). PROVISÓRIO: todos os números aguardam playtest.
-- Time de 3; só 1 em campo. Poder da criatura P = produção/s × PowerPerRate.
--   Ataque básico: P dano/s automático. Poderes: P × multiplicador do poder (Config/Skills).
-- Vida do selvagem = HpByRarity × bioma (Power) × tamanho (Multiplier).
-- Vida da sua criatura = CreatureHpByRarity × bioma da espécie × tamanho.

return {
	TeamSize = 3,
	HpByRarity = { Common = 170, Uncommon = 320, Rare = 700, Epic = 2000, Legendary = 6000, Secret = 9000 }, -- luta de ~12-15 s com o time inicial; Épico+ exige criatura forte (PROVISÓRIO)
	DefeatReward = { Common = 12, Uncommon = 30, Rare = 80, Epic = 220, Legendary = 600, Secret = 1200 },
	CreatureHpByRarity = { Common = 100, Uncommon = 130, Rare = 170, Epic = 230, Legendary = 320, Secret = 400 },
	WildSlamDamage = { Common = 20, Uncommon = 30, Rare = 45, Epic = 70, Legendary = 110, Secret = 150 }, -- golpe avisado (× bioma)
	WildChipFraction = 0.08, -- dano leve contínuo por segundo = golpe × isso
	PowerPerRate = 6,
	CritChance = 0.12,
	CritMultiplier = 2,
	TickInterval = 0.5, -- regeneração e atualização de vida
	BasicPeriod = 1.35,
	HeavyRadius = 11,
	HeavyWindup = 1.55,
	StartDistance = 22, -- studs (somado ao raio do monstro) para iniciar
	LeashDistance = 60,
	StunThreshold = 0.3,
	StunDuration = 9,
	RecoverTo = 0.55,
	BattleTimeout = 45,
	SlamInterval = 4.5, -- segundos entre golpes avisados
	SlamWindup = 1.3, -- tempo do círculo vermelho até o impacto
	SlamRadius = 7,
	SwapCooldown = 1.5,
	-- Poderes com peso (leitura do combate): a criatura recua e carrega antes do golpe sair.
	-- PROVISÓRIO. Segundos de carga por tipo; o poder forte (slot 2) carrega mais.
	SkillWindup = { Projectile = 0.65, Area = 0.85, Dash = 0.6, Heal = 0.55, Shield = 0.45 },
	HeavySkillExtra = 0.35,
	SkillRecover = 0.45, -- respiro depois do impacto antes do ataque básico voltar
	RegenDelay = 3, -- segundos fora de luta até a vida começar a voltar
	RegenPerSecond = 0.08, -- fração da vida máxima por segundo
	-- Provocar: o jogador provoca de longe, o monstro ruge, corre até ele e ataca primeiro.
	TauntRange = 40, -- studs (somado ao raio do monstro)
	TauntCooldown = 1.5,
	TauntWindup = 0.7, -- s de rugido antes de correr
	ChargeSpeed = 45, -- studs/s da investida
	ChargeStop = 15, -- para a esta distância do jogador (+ raio do monstro): a luta acontece na frente dele
	FirstStrike = 0.6, -- s até o monstro começar o primeiro golpe (ele tem a iniciativa)
	ReturnSpeed = 12, -- studs/s ao voltar para casa depois da luta
	-- Magia do domador (GDD §2b): Faísca Arcana. O jogador participa da luta.
	Spell = {
		Cooldown = 1.05, -- s
		DamageFrac = 0.035, -- fração da vida máxima do selvagem
		MinDamage = 3,
		Range = 80, -- alcance do projétil
		Speed = 140, -- studs/s do projétil (o dano chega quando ele chega)
		HitPadding = 1.5, -- folga da mira (studs além do tamanho do monstro)
	},
	StarterSpecies = "Mossy", -- parceiro inicial de quem não tem nenhuma criatura
}
