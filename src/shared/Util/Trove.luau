--!strict
-- Ciclo de vida de recursos (ARCHITECTURE.md §18). Junta tudo que um objeto/sessão criou e limpa de
-- uma vez, sem erro se limpar duas vezes (idempotente).
--   local trove = Trove.new()
--   trove:add(conn)                       -- RBXScriptConnection: Disconnect
--   trove:add(instance)                   -- Instance: Destroy
--   trove:add(thread)                     -- thread (task.delay/spawn): task.cancel
--   trove:add(function() ... end)         -- função de limpeza
--   trove:add(tween)                      -- Tween: Cancel
--   trove:clean()                         -- limpa tudo (pode ser chamado de novo)

export type Trove = {
	add: (self: Trove, item: any) -> any,
	delay: (self: Trove, seconds: number, fn: (...any) -> (), ...any) -> thread,
	clean: (self: Trove) -> (),
	destroy: (self: Trove) -> (),
}

local Trove = {}
Trove.__index = Trove

function Trove.new(): Trove
	return setmetatable({ _items = {} }, Trove) :: any
end

function Trove:add(item: any): any
	table.insert(self._items, item)
	return item
end

-- task.delay que é cancelado se a trove for limpa antes (evita callbacks atrasados em sessão encerrada).
function Trove:delay(seconds: number, fn: (...any) -> (), ...: any): thread
	return self:add(task.delay(seconds, fn, ...))
end

local function cleanup(item: any)
	local kind = typeof(item)
	if kind == "RBXScriptConnection" then
		item:Disconnect()
	elseif kind == "Instance" then
		if item:IsA("Tween") then
			item:Cancel()
		end
		item:Destroy()
	elseif kind == "thread" then
		if coroutine.status(item) ~= "dead" and coroutine.running() ~= item then
			pcall(task.cancel, item)
		end
	elseif kind == "function" then
		item()
	elseif kind == "table" then
		if type(item.Destroy) == "function" then
			item:Destroy()
		elseif type(item.destroy) == "function" then
			item:destroy()
		elseif type(item.Disconnect) == "function" then
			item:Disconnect()
		end
	end
end

function Trove:clean()
	local items = self._items
	self._items = {}
	for i = #items, 1, -1 do
		local ok, err = pcall(cleanup, items[i])
		if not ok then
			warn("[Trove] falha ao limpar:", err)
		end
	end
end

Trove.destroy = Trove.clean

return Trove
