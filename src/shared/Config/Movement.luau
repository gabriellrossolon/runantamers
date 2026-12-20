--!strict
-- Movimento do jogador. PROVISÓRIO: ajustar em playtest.
-- Aplicado no cliente (Humanoid.WalkSpeed); captura já valida distância no servidor.

return {
	WalkSpeed = 20, -- PROVISÓRIO (padrão Roblox = 16)
	SprintSpeed = 32, -- PROVISÓRIO
	SprintFovOffset = 10, -- só visual
	-- Esquiva do Domador (GDD §2b): impulso curto na direção do movimento para sair das áreas de golpe.
	-- O deslocamento é do cliente (o personagem é dele); o servidor valida o cooldown e dá uma janela
	-- curta de invencibilidade contra o golpe avisado. PROVISÓRIO: tudo aguarda playtest.
	Dodge = {
		Distance = 13, -- studs
		Duration = 0.4, -- s de impulso (velocidade cai até parar)
		IFrames = 0.35, -- s de invencibilidade no servidor a partir da esquiva
		CooldownCombat = 1.1, -- s em combate
		CooldownExplore = 0.45, -- s fora de combate (GDD: menor; hoje a tecla só esquiva em combate)
		AnimationId = "rbxassetid://108721038221536", -- rolamento (gerado e publicado pelo dono)
		AnimationSpeed = 3.3, -- clipe de 1,85 s fica com ~0,56 s
	},
}
