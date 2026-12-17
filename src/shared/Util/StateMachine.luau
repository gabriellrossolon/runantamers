--!strict
-- Máquina de estados finita (ARCHITECTURE.md §3). Usada em sessões de batalha, domesticação e
-- criaturas selvagens no lugar de flags concorrentes.
--   local fsm = StateMachine.new("Wild", {
--       Available = { To = { "Reserved" } },
--       Reserved = { To = { "Available", "Captured" }, Enter = function(ctx) end, Exit = function(ctx) end },
--       Captured = { To = {} },
--   }, "Available", context)
--   fsm:transition("Reserved")  -- valida; retorna false se a transição não é permitida
--   fsm:is("Reserved")
-- Cada estado pode ter Enter(ctx, from), Update(ctx, dt) e Exit(ctx, to). Ao sair de um estado, os
-- recursos registrados com fsm:own(...) durante ele são limpos (Trove do estado).

local Trove = require(script.Parent.Trove)

export type StateDef<C> = {
	To: { string },
	Enter: ((ctx: C, from: string?) -> ())?,
	Update: ((ctx: C, dt: number) -> ())?,
	Exit: ((ctx: C, to: string) -> ())?,
}

export type Machine<C> = {
	Name: string,
	State: string,
	Context: C,
	is: (self: Machine<C>, state: string) -> boolean,
	can: (self: Machine<C>, state: string) -> boolean,
	transition: (self: Machine<C>, state: string) -> boolean,
	update: (self: Machine<C>, dt: number) -> (),
	own: (self: Machine<C>, item: any) -> any,
	destroy: (self: Machine<C>) -> (),
}

local StateMachine = {}
StateMachine.__index = StateMachine

function StateMachine.new<C>(name: string, states: { [string]: StateDef<C> }, initial: string, context: C): Machine<C>
	assert(states[initial], `{name}: estado inicial desconhecido {initial}`)
	for id, def in states do
		for _, to in def.To do
			assert(states[to], `{name}: {id} -> {to} aponta para estado inexistente`)
		end
	end
	local self = setmetatable({
		Name = name,
		State = initial,
		Context = context,
		_states = states,
		_trove = Trove.new(),
		_dead = false,
	}, StateMachine)
	local enter = states[initial].Enter
	if enter then
		enter(context, nil)
	end
	return self :: any
end

function StateMachine:is(state: string): boolean
	return self.State == state
end

function StateMachine:can(state: string): boolean
	if self._dead then
		return false
	end
	return table.find(self._states[self.State].To, state) ~= nil
end

function StateMachine:transition(state: string): boolean
	if not self:can(state) then
		return false
	end
	local from = self.State
	local exit = self._states[from].Exit
	if exit then
		exit(self.Context, state)
	end
	self._trove:clean()
	self.State = state
	local enter = self._states[state].Enter
	if enter then
		enter(self.Context, from)
	end
	return true
end

function StateMachine:update(dt: number)
	if self._dead then
		return
	end
	local update = self._states[self.State].Update
	if update then
		update(self.Context, dt)
	end
end

-- Recurso que pertence ao estado atual (conexão, thread, instância, função de limpeza).
function StateMachine:own(item: any): any
	return self._trove:add(item)
end

function StateMachine:destroy()
	if self._dead then
		return
	end
	self._dead = true
	self._trove:clean()
end

return StateMachine
