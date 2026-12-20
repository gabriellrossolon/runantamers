--!strict
-- Batalha estilo "Palworld" (GDD §2b). PROVISÓRIO: todos os números aguardam playtest.
-- Time de 3; só 1 em campo. Poder da criatura P = produção/s × PowerPerRate.
--   Ataque básico: P dano/s automático. Poderes: P × multiplicador do poder (Config/Skills).
-- Vida do selvagem = HpByRarity × bioma (Power) × tamanho (Multiplier).
-- Vida da sua criatura = CreatureHpByRarity × bioma da espécie × tamanho.

return {
	TeamSize = 3,
	TeamPresets = 3, -- PROVISÓRIO: quantos times salvos no Estábulo
	HpByRarity = { Common = 170, Uncommon = 320, Rare = 700, Epic = 2000, Legendary = 6000, Secret = 9000 }, -- luta de ~12-15 s com o time inicial; Épico+ exige criatura forte (PROVISÓRIO)
	DefeatReward = { Common = 12, Uncommon = 30, Rare = 80, Epic = 220, Legendary = 600, Secret = 1200 },
	CreatureHpByRarity = { Common = 100, Uncommon = 130, Rare = 170, Epic = 230, Legendary = 320, Secret = 400 },
	WildSlamDamage = { Common = 20, Uncommon = 30, Rare = 45, Epic = 70, Legendary = 110, Secret = 150 }, -- golpe avisado (× bioma)
	WildChipFraction = 0.08, -- dano por segundo convertido em dano por bote
	CounterWindup = 0.24,
	CounterPeriod = 1.35,
	PowerPerRate = 6,
	CritChance = 0.12,
	CritMultiplier = 2,
	TickInterval = 0.5, -- regeneração e atualização de vida
	BasicPeriod = 1.35,
	HeavyRadius = 11,
	HeavyWindup = 1.55,
	-- Fuga por afastamento (pedido do dono, 19/12/2026: "o raio tá muito curto, nem dá pra saber
	-- quando sai"). Medido da borda do selvagem. Passou de LeashWarn × raio: aviso e círculo no chão.
	-- Passou do raio: LeashGrace s de contagem para voltar antes da luta acabar. PROVISÓRIO.
	LeashDistance = 70,
	LeashWarn = 0.8,
	LeashGrace = 3,
	StunThreshold = 0.3,
	StunDuration = 9,
	FinishHits = 2, -- apenas conjurações iniciadas após o atordoamento
	DefeatDuration = 1.65,
	RecoverTo = 0.55,
	BattleTimeout = 45,
	SlamInterval = 4.5, -- segundos entre golpes avisados
	SlamWindup = 1.3, -- tempo do círculo vermelho até o impacto
	SlamRadius = 7,
	-- Troca de líder em luta (pedido do dono, 18/12/2026): quem entra solta um ataque de entrada
	-- (Config.Skills.Entrance), por isso a troca tem recarga. PROVISÓRIO.
	SwapCooldown = 8,
	EntranceLeap = 0.62, -- s do salto da plateia até o campo (é a carga do ataque de entrada)
	-- Golpe avisado do selvagem (pedido do dono, 18/12/2026): mira a criatura em campo na maioria das
	-- vezes; o Domador vira alvo com esta chance. PROVISÓRIO.
	SlamOnTamerChance = 0.3,
	-- A criatura não consegue sair do círculo (só a troca a salva): o golpe nela pesa menos. PROVISÓRIO.
	SlamOnCreatureMultiplier = 0.6,
	-- Poderes com peso (leitura do combate): a criatura recua e carrega antes do golpe sair.
	-- PROVISÓRIO. Segundos de carga por entrega; a assinatura (Heavy, tecla F) carrega mais.
	SkillWindup = {
		Projectile = 0.65, Area = 0.85, Dash = 0.6, Heal = 0.55, Shield = 0.45,
		Beam = 0.55, Erupt = 0.55, Hex = 0.5, Rain = 0.7, Zone = 0.6, Summon = 0.65, Regen = 0.5,
	},
	-- Status dos poderes (docs/PODERES.md). PROVISÓRIO.
	Status = {
		PoisonMax = 5, -- acúmulos
		PoisonDuration = 6, -- s; cada novo acúmulo renova
		PoisonTick = 1, -- s entre pulsos
		PoisonPerStack = 0.32, -- × poder da criatura que envenenou, por acúmulo, por pulso
		SlowFactor = 0.5, -- lento: intervalo entre golpes do selvagem × (1 + isto)
		SlowWindup = 0.25, -- lento: aviso do golpe × (1 + isto)
		VulnerableBonus = 0.3, -- vulnerável: +30% de todo dano recebido
	},
	HeavySkillExtra = 0.35,
	SkillRecover = 0.45, -- respiro depois do impacto antes do ataque básico voltar
	RegenDelay = 3, -- segundos fora de luta até a vida começar a voltar
	RegenPerSecond = 0.08, -- fração da vida máxima por segundo
	-- Aproximação do selvagem depois de receber o primeiro Pulso.
	ChargeSpeed = 45, -- studs/s da investida
	ChargeStop = 15, -- para a esta distância do jogador (+ raio do monstro): a luta acontece na frente dele
	FirstStrike = 0.6, -- s até o monstro começar o primeiro golpe (ele tem a iniciativa)
	ReturnSpeed = 12, -- studs/s ao voltar para casa depois da luta
	-- Magia do domador (GDD §2b): Pulso de Essência. O jogador participa da luta.
	Spell = {
		ChargeHits = 2, -- acertos seguidos para armar o próximo tiro
		ChargedMultiplier = 1.75,
		ChargeTime = 0.68, -- segure até o selo fechar e solte para lançar
		ChargeGrace = 0.08, -- variação de latência entre início e soltura
		MaxHold = 8,
		MinFlight = 0.24,
		Cooldown = 0, -- sem recarga: o tempo de conjuração (ChargeTime) já limita (pedido do dono, 18/12/2026)
		DamageFrac = 0.035, -- fração da vida máxima do selvagem
		MinDamage = 3,
		Range = 80, -- alcance do projétil
		Speed = 95, -- studs/s do projétil (o dano chega quando ele chega)
		HitPadding = 1.5, -- folga da mira (studs além do tamanho do monstro)
		-- Ajuda de mira (dono, 20/12/2026: "trapacinha bem de leve, pra criança não se frustrar").
		-- Só no cliente: se a mira passa PERTO do bicho (zona em pixels além da silhueta), a magia entorta
		-- até a beirada do corpo (não o centro). Longe, nada muda. PROVISÓRIO.
		AimAssist = {
			Pixels = 38, -- margem extra em pixels (tela 1080p) fora da silhueta
			SilhouetteMul = 0.5, -- + metade do raio aparente do bicho
			MaxSilhouette = 80, -- teto dessa metade (bicho enorme na tela)
			TouchMul = 1.6, -- celular/controle: zona maior
			Edge = 0.45, -- até onde puxa: 45% do raio a partir do centro (acerta, mas não no meio)
		},
	},
	StarterSpecies = "Mossy", -- parceiro inicial de quem não tem nenhuma criatura
}
