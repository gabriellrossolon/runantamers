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

function Commands.grimoire(id: string, slot: number)
	send("Grimoire",id,slot)
end

function Commands.special(slot:number, dir:Vector3?)
	send("Special",slot,dir)
end

-- Fusão (Santuário): a principal ganha +1★ consumindo as duas auxiliares.
function Commands.fuse(mainId: string, auxA: string, auxB: string)
	send("Fuse", mainId, auxA, auxB)
end

-- Montaria: conjurar (true) ou dispensar (false) o Disco Rúnico.
function Commands.mount(want: boolean)
	send("Mount", want)
end

-- Retorno à cidade: começar (true) ou cancelar (false) a canalização.
function Commands.recall(want: boolean)
	send("Recall", want)
end

-- Combate
function Commands.castSkill(slot: number)
	send("BattleSkill", slot)
end

-- Soltou o botão de um raio da criatura: corta a canalização.
function Commands.releaseSkill()
	send("BattleSkill", "Release")
end

function Commands.channelSpell(active: boolean, finishing:boolean?)
	send("BattleSpell", if not active then "Cancel" elseif finishing then "Finish" else "Begin")
end

-- Tecla F com o selvagem atordoado: executa na hora (o servidor valida).
function Commands.execute()
	send("Execute")
end

function Commands.castSpell(direction: Vector3)
	send("BattleSpell", direction)
end

function Commands.switchCreature(teamIndex: number)
	send("BattleSwap", teamIndex)
end

-- Boneco de treino: elemento do meu boneco (nil = sem elemento) e encerrar a luta com ele.
function Commands.setDummyElement(elementId: string?)
	send("DummyElement", elementId or "None")
end

function Commands.stopDummy()
	send("DummyStop")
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

function Commands.favorite(creatureId: string, on: boolean)
	send("Favorite", creatureId, on)
end

function Commands.setTeam(ids: { string })
	send("SetTeam", ids)
end

function Commands.teamPreset(action: string, index: number)
	send("TeamPreset", action, index)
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

function Commands.portalReady(token: number, success: boolean)
	send("PortalReady", token, success)
end

-- Esquiva do Domador
function Commands.dodge()
	send("Dodge")
end

-- Ovos (Config.Eggs): incubadoras do Jardim, ninhos da Floresta e loja da Mel.
function Commands.hatchEgg(slot: number)
	send("HatchEgg", slot)
end

function Commands.takeEgg()
	send("TakeEgg")
end

function Commands.incubateEgg(slot: number, typeId: string)
	send("IncubateEgg", slot, typeId)
end

function Commands.unlockIncubator(slot: number)
	send("UnlockIncubator", slot)
end

function Commands.buyEgg(typeId: string)
	send("BuyEgg", typeId)
end

function Commands.takeNest(index: number)
	send("TakeNest", index)
end

-- Hospital: tratar o time na cápsula (servidor valida tudo)
function Commands.heal(pod: Instance)
	send("Heal", pod)
end

-- Gacha de fusão no Laboratório (servidor valida e sorteia).
function Commands.labFuse(a: string, b: string)
	send("LabFuse", a, b)
end

function Commands.requestState()
	send("RequestState")
end

function Commands.devReset()
	send("DevReset")
end

-- Só Studio: atalhos de teste (ver DevService). Ex.: Commands.devGrant({ Creature = { Species = "Mossy", Variant = "Abyssal" } })
function Commands.learnTalent(nodeId: string)
	send("LearnTalent", nodeId)
end

function Commands.resetTalents()
	send("ResetTalents")
end

function Commands.devGrant(args: { [string]: any })
	send("DevGrant", args)
end

return Commands
