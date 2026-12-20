--!strict
-- Montaria do Domador (decisão do dono, 19/12/2026): um Disco Rúnico que todo Domador tem e
-- conjura a qualquer hora fora de luta. Depois podem vir outras montarias ou skins.
-- O servidor só decide QUEM está montado (atributo "Mounted" no Player); a velocidade é aplicada no
-- cliente, como a corrida (Config.Movement). O visual é só de cliente. PROVISÓRIO: tudo aguarda playtest.

return {
	Speed = 40, -- PROVISÓRIO: andar = 20, correr = 32
	BoostSpeed = 52, -- PROVISÓRIO: segurando Shift/L1 em cima do disco
	BoostFovOffset = 14, -- só visual
	Lift = 1.6, -- studs que o Domador sobe (o disco fica embaixo dos pés)
	Cooldown = 0.8, -- s entre conjurar e dispensar (servidor)
	Radius = 3.1, -- raio visual do disco
	Color = Color3.fromRGB(150, 110, 255), -- violeta arcano
	Glow = Color3.fromRGB(98, 226, 255), -- ciano das runas
}
