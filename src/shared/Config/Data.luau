--!strict
-- Persistência. Chave por UserId (RTBF): "User_<UserId>".

return {
	StoreName = "PlayerData_v1",
	KeyPrefix = "User_",
	SchemaVersion = 13, -- v13: Rework dos Ovos (Eggs: bolsa, incubadoras, ninhos) · v12: árvore refeita, pontos devolvidos; estrelas das magias (Grimoire.Stars) · v11: estágio de evolução (Stage, 1..3) · v10: Potencial Natural (Potential) · v9: estrelas das criaturas (Stars, 1..5) · v8: Grimório · v7: nível do Domador (Tamer) e árvore (Talents) · v6: nível e XP das criaturas (Level/Xp) · v5: mutações saem, entram variantes elementais (Element) · v2: energia vira Gold; sai cristal/melhorias; entra Food · v3: 3 tamanhos; sai fusão · v4: ovo inicial (Starter)
	AutosaveInterval = 90, -- segundos
	SessionLockTimeout = 300, -- trava não renovada há mais que isso = servidor caiu; pode ser tomada
	LoadAttempts = 6,
	SaveAttempts = 3,
	-- TEMPORÁRIO (pré-lançamento): libera o botão "Zerar progresso" fora do Studio, só para o dono do place
	-- (game.CreatorId). DESLIGAR (false) ANTES DE LANÇAR.
	DevResetLive = true,
}
