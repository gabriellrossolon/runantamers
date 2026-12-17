--!strict
-- Signal leve em Luau puro (sem BindableEvent).

export type Connection = { Connected: boolean, Disconnect: (self: Connection) -> () }

local Signal = {}
Signal.__index = Signal

export type Signal<T...> = typeof(setmetatable({} :: { _handlers: { [any]: (T...) -> () } }, Signal))

function Signal.new<T...>(): Signal<T...>
	return setmetatable({ _handlers = {} }, Signal) :: any
end

function Signal.Connect<T...>(self: Signal<T...>, fn: (T...) -> ()): Connection
	local key = {}
	self._handlers[key] = fn
	local conn = { Connected = true } :: any
	function conn.Disconnect(c)
		c.Connected = false
		self._handlers[key] = nil
	end
	return conn
end

function Signal.Fire<T...>(self: Signal<T...>, ...: T...)
	for _, fn in self._handlers do
		task.spawn(fn, ...)
	end
end

function Signal.Once<T...>(self: Signal<T...>, fn: (T...) -> ()): Connection
	local conn
	conn = self:Connect(function(...)
		conn:Disconnect()
		fn(...)
	end)
	return conn
end

function Signal.Wait<T...>(self: Signal<T...>): T...
	local thread = coroutine.running()
	self:Once(function(...)
		task.spawn(thread, ...)
	end)
	return coroutine.yield()
end

return Signal
