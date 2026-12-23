--!strict
return {
	-- 22/12/2026 (dono: "entro na floresta e as sombras só carregam depois de ~10 s"): a tela da viagem
	-- só abre com tudo até 150 studs da chegada já carregado (árvore ainda não carregada aparece como
	-- versão simplificada, sem sombra). Precisa ficar dentro de workspace.StreamingMinRadius (160 no place).
	CoreRadius = 150,
	AssetRadius = 150,
	SceneTime = 1.65,
	SceneFrames = 36,
	QuietTime = 1.1,
	SettleTime = 0.48,
	Timeout = 21,
	FadeIn = 0.36,
	FadeOut = 0.82,
}
