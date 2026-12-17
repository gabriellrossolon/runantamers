--!strict
-- Formatação de números para exibição (só cliente; nunca converter de volta).

local Format = {}

local SUFFIXES = { "", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc" }

function Format.number(value: number, decimals: number?): string
	if value ~= value or value == math.huge or value == -math.huge then
		return "0"
	end
	local sign = if value < 0 then "-" else ""
	value = math.abs(value)
	if value < 1000 then
		return sign .. tostring(math.floor(value))
	end
	local d = decimals or 1
	local factor = 10 ^ d
	local index = 1
	local scaled = value
	while scaled >= 1000 and index < #SUFFIXES do
		scaled /= 1000
		index += 1
	end
	scaled = math.floor(scaled * factor) / factor
	-- Evita "1000.0K": sobe de sufixo quando o arredondamento chega a 1000.
	if scaled >= 1000 and index < #SUFFIXES then
		scaled /= 1000
		index += 1
	end
	local text = string.format(`%.{d}f`, scaled):gsub("%.?0+$", "")
	return sign .. text .. SUFFIXES[index]
end

function Format.rate(value: number): string
	if value < 10 and value % 1 ~= 0 then
		return string.format("%.1f", value)
	end
	return Format.number(value)
end

function Format.seconds(s: number): string
	s = math.max(0, math.floor(s))
	if s < 60 then
		return `{s}s`
	end
	return string.format("%d:%02d", s // 60, s % 60)
end

return Format
