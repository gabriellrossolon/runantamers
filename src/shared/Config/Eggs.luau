--!strict
-- Ovos (GDD §3 e §17). No MVP há um só ovo universal; o primeiro é grátis e chocado no
-- altar do Jardim dos Ovos. A raridade da criatura vem da espécie (Config.Species).
-- PROVISÓRIO: os pesos aguardam o dono (GDD: "probabilidades definidas posteriormente").

export type EggDef = {
	Pool: { string }, -- espécies que podem sair
	RarityWeights: { [string]: number }, -- peso de cada espécie conforme a raridade dela
}

return {
	Starter = {
		Pool = { "Mossy", "Shroom", "Bark", "Grumble", "Bloomback", "Sylvar" },
		RarityWeights = { Common = 55, Uncommon = 28, Rare = 12, Epic = 4, Legendary = 1 }, -- PROVISÓRIO
	} :: EggDef,
	ElderRange = 22, -- distância máxima (studs) do Ancião para receber o ovo no fim da conversa
	AltarRange = 18, -- distância máxima (studs) do altar para pedir a eclosão
	HoldTime = 2.2, -- PROVISÓRIO: segundos segurando E (ou o dedo) para chocar; soltar antes cancela
	Reveal = 10, -- segundos de cena até a criatura entrar no time (o cliente usa o mesmo tempo)
}
