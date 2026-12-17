--!strict
-- Persistência. Chave por UserId (RTBF): "User_<UserId>".

return {
	StoreName = "PlayerData_v1",
	KeyPrefix = "User_",
	SchemaVersion = 4, -- v2: energia vira Gold; sai cristal/melhorias; entra Food · v3: 3 tamanhos; sai fusão · v4: ovo inicial (Starter)
	AutosaveInterval = 90, -- segundos
	SessionLockTimeout = 300, -- trava não renovada há mais que isso = servidor caiu; pode ser tomada
	LoadAttempts = 6,
	SaveAttempts = 3,
}
