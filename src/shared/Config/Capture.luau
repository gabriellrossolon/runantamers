--!strict
-- Regras de captura (GDD §4). PROVISÓRIO.

return {
	MaxStartDistance = 16, -- studs entre jogador e criatura para iniciar
	LeashDistance = 40, -- afastar-se mais que isso cancela a captura
	SessionTimeout = 25, -- segundos até a criatura fugir
	ChooseTimeout = 20, -- segundos para escolher a comida
	-- Rodadas do minigame de alimentar por raridade (gosto soma/subtrai; mínimo 2). PROVISÓRIO.
	FeedRounds = { Common = 3, Uncommon = 3, Rare = 4, Epic = 4, Legendary = 5, Secret = 5 },
	MaxZoneWidth = 0.6,
	AttemptCooldown = 0.18, -- intervalo mínimo entre tentativas
	BaseLatencyTolerance = 0.08, -- janela extra (s) além do ping medido
	MaxLatencyTolerance = 0.35, -- teto da janela por ping
	ZoneMargin = 0.06, -- distância mínima da zona às bordas da barra
	-- Anúncio para o servidor inteiro (aviso + raio de luz) ao capturar algo raro.
	AnnounceMinRarity = 4, -- índice da raridade (4 = Épico)
	AnnounceMutations = true, -- qualquer mutação diferente de Normal também anuncia
}
