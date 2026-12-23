--!strict
-- Comportamento das criaturas selvagens fora de luta (pedido do dono, 18/12/2026). PROVISÓRIO.
-- FSM por criatura no WildAIService: Idle -> Patrol -> Idle; Alert -> (luta) para agressivas;
-- Flee -> Idle para passivas. Em luta/atordoada/domando, a IA fica parada (a reserva manda).

export type Temperament = "Aggressive" | "Passive"

return {
	-- Agressiva: avisa ("!") e abre a luta sozinha quando o Domador chega perto demais.
	-- Passiva: foge conforme o Domador se aproxima (a não ser que já esteja em luta).
	Temperament = {
		Mossy = "Passive",
		Bloomback = "Passive",
		Shroom = "Passive",
		Sylvar = "Passive",
		Runebark = "Aggressive",
		Bark = "Aggressive",
		Grumble = "Aggressive",
		Void = "Aggressive",
		Dewy = "Passive",
		Chime = "Passive",
		Wick = "Aggressive",
		Loom = "Aggressive",
		Eclipse = "Aggressive",
	} :: { [string]: Temperament },
	DefaultTemperament = "Passive" :: Temperament,

	Tick = 0.2, -- s entre decisões de quem tem jogador por perto
	FarTick = 1.5, -- s entre decisões de quem não tem jogador dentro de AwareRadius (LOD, ARCHITECTURE §20)
	AwareRadius = 90,
	NoticeMargin = 12, -- zona de curiosidade antes de reagir
	NoticeTime = 1.15,
	MaxHeightGap = 10,
	NoticeReset = 5,

	-- Patrulha em volta do ponto de nascimento.
	IdleTime = NumberRange.new(2.5, 6),
	PatrolRadius = 16,
	PatrolStep = NumberRange.new(6, 13), -- studs por trecho
	WalkSpeed = 6, -- studs/s

	-- Agressiva.
	AggroRadius = 13, -- studs do Domador até a criatura (borda do modelo). 20/12/2026: era 17 (dono: "só de passar já inicia")
	AlertTime = 2.5, -- s do "!" até avançar: precisa PERMANECER perto (era 0,75). Sair do raio + folga cancela. PROVISÓRIO
	AlertLeave = 4, -- folga além do AggroRadius para cancelar o alerta (13 + 4 = 17)
	AggroGrace = 8, -- s sem ser atacado depois de uma luta/domesticação acabar ou de chegar no bioma
	BusyBubble = 22, -- studs em volta de quem luta/doma onde as outras não patrulham. PROVISÓRIO

	-- Passiva.
	FleeRadius = 20,
	FleeDistance = NumberRange.new(14, 20), -- studs por arrancada
	FleeSpeed = 17, -- studs/s (o Domador anda a 20 e corre a 32: dá para alcançar)
	FleeRest = 0.35, -- s parada entre arrancadas
	HomeLeash = 55, -- nunca foge para além disto do ponto de nascimento
}
