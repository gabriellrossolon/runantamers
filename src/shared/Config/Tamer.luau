--!strict
-- Domador (GDD §5 "Morte do Domador", MVP §6). PROVISÓRIO: todos os números aguardam playtest.
-- A vida do Domador vive só no TamerService (servidor) e chega ao cliente pelos atributos
-- TamerHp / TamerMaxHp / TamerDown do Player.

return {
	MaxHp = 100,
	-- Dano do golpe avisado do selvagem no Domador, por raridade (× bioma). Pesado = × HeavyMultiplier.
	SlamDamage = { Common = 14, Uncommon = 16, Rare = 19, Epic = 23, Legendary = 28, Secret = 32 }, -- 21/12/2026: diferença menor (antes 14 → 50)
	HeavyMultiplier = 1.35,
	RegenDelay = 4, -- s sem levar dano (e fora de luta) até a vida voltar
	RegenPerSecond = 0.12, -- fração da vida máxima por segundo
	DeathGoldLoss = 0.1, -- fração do Gold perdida ao desmaiar
	DeathDuration = 4.2, -- s da cena de desmaio até voltar à cidade
	DeathAnimationId = "rbxassetid://94835687208936", -- cambaleia e cai de costas (gerada e publicada pelo dono)
	DeathAnimationHold = 2.25, -- s do clipe em que o corpo já está no chão (congela ali)
}
