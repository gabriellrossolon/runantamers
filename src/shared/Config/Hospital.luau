--!strict
-- Hospital da Cidade Central (MVP §14): cápsulas de cura (sem NPC) que deixam TODAS as criaturas do
-- jogador com a vida cheia, inclusive as desmaiadas. No mapa: modelos com a tag "HealPod".
-- PROVISÓRIO: grátis por enquanto; o dono ainda decide se o Hospital cobra (BALANCEAMENTO.md).

return {
	Tag = "HealPod", -- CollectionService: cada cápsula interativa
	Range = 12, -- distância máxima (studs) do jogador até a cápsula
	Duration = 2.8, -- segundos de tratamento (a cena do cliente usa o mesmo tempo)
	Cooldown = 3, -- segundos entre usos do mesmo jogador
}
