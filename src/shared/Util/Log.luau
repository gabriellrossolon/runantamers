--!strict
-- Logs com prefixo por módulo. Log.new("DataService"):info("...")

local RunService = game:GetService("RunService")

local SIDE = if RunService:IsServer() then "S" else "C"

export type Logger = {
	info: (self: Logger, ...any) -> (),
	warn: (self: Logger, ...any) -> (),
	error: (self: Logger, ...any) -> (),
}

local Log = {}

function Log.new(name: string): Logger
	local prefix = `[RunanTamers:{SIDE}:{name}]`
	return {
		info = function(_, ...)
			print(prefix, ...)
		end,
		warn = function(_, ...)
			warn(prefix, ...)
		end,
		error = function(_, ...)
			-- Não lança: registra com stack para não derrubar loops de serviço.
			warn(prefix, "ERRO:", ...)
			warn(debug.traceback(nil, 2))
		end,
	} :: any
end

return Log
