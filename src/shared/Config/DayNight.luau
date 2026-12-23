--!strict
-- Ciclo de dia e noite (dono, 22/12/2026; exceção no MVP). O horário é um só para todos: sai do relógio do
-- servidor (Shared/Util/WorldClock), então é noite na cidade, na floresta e em qualquer servidor ao mesmo tempo.
-- Horas do jogo de 0 a 24. A noite dura menos que o dia (dono, 22/12/2026): o relógio anda mais rápido
-- à noite, para que as horas do jogo (e o visual de cada hora) continuem as mesmas.

export type Period = "Day" | "Night"

local DayNight = {
	DayMinutes = 14, -- PROVISÓRIO: minutos reais do dia (de NightEnd até NightStart)
	NightMinutes = 6, -- PROVISÓRIO: minutos reais da noite (de NightStart até NightEnd)
	NightStart = 19, -- hora do jogo em que começa a noite (spawn noturno)
	NightEnd = 5, -- hora do jogo em que a noite acaba
	-- Espécies com horário (lista aprovada pelo dono, 22/12/2026). Quem não está aqui aparece a qualquer
	-- hora. Uma espécie fora do horário não nasce; a raridade sem candidata no momento cai para a de baixo
	-- (regra que o spawn já tinha): de dia não há Lendário selvagem, a chance vai para os Épicos.
	Species = {
		Wick = "Night", -- vela: brilha no escuro
		Loom = "Night",
		Eclipse = "Night", -- único Lendário selvagem: só à noite
		Bloomback = "Day", -- flor: abre de dia
		Sylvar = "Day",
	} :: { [string]: Period },
	-- Selvagem fora do horário vai embora só quando ninguém está perto (não some na cara do jogador) e
	-- nunca no meio de uma luta. A vaga volta com o atraso normal de respawn do bioma.
	LeaveAwayFromPlayers = 70, -- studs
	LeaveCheck = 2, -- segundos entre conferências
}

function DayNight.isNightHour(hours: number): boolean
	return hours >= DayNight.NightStart or hours < DayNight.NightEnd
end

-- A espécie pode aparecer agora?
function DayNight.allowed(species: string, night: boolean): boolean
	local period = DayNight.Species[species]
	return period == nil or (period == "Night") == night
end

return DayNight
