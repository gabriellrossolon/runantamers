--!strict
-- Espelho local do estado do jogador vindo do servidor (somente leitura no cliente).

local Shared = game:GetService("ReplicatedStorage").Shared
local Net = require(Shared.Net)
local Commands = require(script.Parent.Parent.Lib.Commands)
local Signal = require(Shared.Util.Signal)

local StateController = {}
StateController.data = nil :: any
StateController.Changed = Signal.new() -- (data, previous)

function StateController.Init()
	Net.event("StateSync").OnClientEvent:Connect(function(snapshot)
		local previous = StateController.data
		StateController.data = snapshot
		StateController.Changed:Fire(snapshot, previous)
	end)
end

function StateController.Start()
	Commands.requestState()
end

-- Espera o primeiro snapshot.
function StateController.await(): any
	while not StateController.data do
		StateController.Changed:Wait()
	end
	return StateController.data
end

return StateController
