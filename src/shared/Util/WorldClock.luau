--!strict
-- Relógio do mundo (Config.DayNight). Calculado do relógio do servidor (workspace:GetServerTimeNow(), que o
-- cliente também enxerga sincronizado): servidor e clientes chegam à mesma hora sem mandar nada pela rede.
-- Uma volta = DayMinutes de dia (NightEnd → NightStart) + NightMinutes de noite (NightStart → NightEnd).
-- No Studio, o DevGrant { Clock = h } muda a hora pelo atributo ClockOffset do workspace.

local Config = require(script.Parent.Parent.Config)

local WorldClock = {}

type Parts = { cycle: number, dayLen: number, nightLen: number, dayHours: number, nightHours: number }

local function parts(): Parts
	local dn = Config.DayNight
	local dayHours = dn.NightStart - dn.NightEnd
	return {
		dayLen = dn.DayMinutes * 60,
		nightLen = dn.NightMinutes * 60,
		cycle = (dn.DayMinutes + dn.NightMinutes) * 60,
		dayHours = dayHours,
		nightHours = 24 - dayHours,
	}
end

local function offset(): number
	local value = workspace:GetAttribute("ClockOffset")
	return if type(value) == "number" then value else 0
end

-- Segundos desde o começo da volta (o começo é o fim da noite).
local function position(p: Parts): number
	return (workspace:GetServerTimeNow() + offset()) % p.cycle
end

local function hoursAt(pos: number, p: Parts): number
	local dn = Config.DayNight
	if pos < p.dayLen then
		return dn.NightEnd + pos / p.dayLen * p.dayHours
	end
	return (dn.NightStart + (pos - p.dayLen) / p.nightLen * p.nightHours) % 24
end

local function positionOf(hours: number, p: Parts): number
	local dn = Config.DayNight
	if hours >= dn.NightEnd and hours < dn.NightStart then
		return (hours - dn.NightEnd) / p.dayHours * p.dayLen
	end
	return p.dayLen + ((hours - dn.NightStart) % 24) / p.nightHours * p.nightLen
end

-- Hora do jogo, de 0 a 24.
function WorldClock.hours(): number
	local p = parts()
	return hoursAt(position(p), p)
end

function WorldClock.isNight(): boolean
	return Config.DayNight.isNightHour(WorldClock.hours())
end

-- ClockOffset que faz agora ser a hora `target` (usado só pelo DevService).
function WorldClock.offsetFor(target: number): number
	local p = parts()
	local delta = (positionOf(target % 24, p) - position(p)) % p.cycle
	return (offset() + delta) % p.cycle
end

return WorldClock
