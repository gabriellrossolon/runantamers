--!strict
-- Comandos do jogador (ARCHITECTURE.md §11). Única porta entre a entrada (teclado, toque, botões) e o
-- servidor: os controllers chamam um comando com significado ("Atacar", "Usar poder 1") em vez de
-- disparar remotes. Cada comando só envia a INTENÇÃO; o servidor valida tudo e decide o resultado.
-- Trocar o teclado/botão de um comando, ou reaproveitá-lo num tutorial/replay, não mexe no servidor.

local Shared = game:GetService("ReplicatedStorage").Shared
local Net = require(Shared.Net)

local function send(remote: string, ...: any)
	Net.event(remote):FireServer(...)
end

local Commands = {}

-- Combate
function Commands.attack(spawnId: string) -- provocar um monstro (abre a luta)
	send("BattleTaunt", spawnId)
end

function Commands.castSkill(slot: number)
	send("BattleSkill", slot)
end

function Commands.castSpell(direction: Vector3)
	send("BattleSpell", direction)
end

function Commands.switchCreature(teamIndex: number)
	send("BattleSwap", teamIndex)
end

-- Domesticação
function Commands.feed(foodId: string)
	send("CaptureFeed", foodId)
end

function Commands.feedAttempt(sessionId: string)
	send("CaptureAttempt", sessionId)
end

function Commands.cancelCapture(sessionId: string)
	send("CaptureCancel", sessionId)
end

-- Equipe e economia
function Commands.equip(creatureId: string)
	send("Equip", creatureId)
end

function Commands.unequip(creatureId: string)
	send("Unequip", creatureId)
end

function Commands.sell(creatureId: string)
	send("SellCreature", creatureId)
end

function Commands.buyFood(foodId: string, amount: number)
	send("BuyFood", foodId, amount)
end

-- Sistema
function Commands.setSetting(key: string, value: any)
	send("SetSetting", key, value)
end

function Commands.portalCovered(token: any)
	send("PortalCovered", token)
end

-- Ovo inicial
function Commands.hatchEgg()
	send("HatchEgg")
end

function Commands.requestState()
	send("RequestState")
end

function Commands.devReset()
	send("DevReset")
end

return Commands
