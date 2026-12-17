--!strict
-- Contrato de rede: todos os RemoteEvents do jogo num lugar só.
-- Servidor cria em Init (Net.setup); cliente espera com Net.event.
-- Direção: C->S = pedido (intenção) | S->C = fato/estado.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Net = {}

Net.Names = {
	-- S->C
	StateSync = "StateSync", -- snapshot completo do perfil do jogador
	Notify = "Notify", -- (key, args, kind)
	Fx = "Fx", -- (fxName, payload) efeitos no mundo vistos por todos
	CaptureChooseFood = "CaptureChooseFood", -- {SpawnId, Species, Rarity, Deadline} abre o seletor de comida
	CaptureStarted = "CaptureStarted",
	CaptureUpdate = "CaptureUpdate",
	CaptureEnded = "CaptureEnded",
	BattleState = "BattleState", -- {InBattle, Active, Team, Cd1, Cd2, Swap, Shield, Deadline, Stunned} só para o dono
	-- C->S
	PortalCovered = "PortalCovered", -- tela opaca para a viagem autorizada
	RequestState = "RequestState",
	Equip = "Equip", -- (creatureId)
	Unequip = "Unequip", -- (creatureId)
	BuyFood = "BuyFood", -- (foodId, quantidade) comprar comida no Mercado
	SellCreature = "SellCreature", -- (creatureId) vender criatura fora do time
	CaptureFeed = "CaptureFeed", -- (foodId) comida escolhida para domar
	CaptureAttempt = "CaptureAttempt", -- (sessionId)
	CaptureCancel = "CaptureCancel", -- (sessionId)
	BattleTaunt = "BattleTaunt", -- (spawnId) provocar o monstro: ele corre até o jogador e a luta começa
	BattleSkill = "BattleSkill", -- (slot 1|2) usar poder da criatura em campo
	BattleSpell = "BattleSpell", -- (direção: Vector3) magia do jogador no alvo da luta
	BattleSwap = "BattleSwap", -- (índice no time 1..3) trocar criatura em campo
	SetSetting = "SetSetting", -- (key, value)
	HatchEgg = "HatchEgg", -- () chocar o ovo inicial no altar da praça
	DevReset = "DevReset", -- () só Studio: zera o perfil para testar o tutorial
	DevGrant = "DevGrant", -- ({ Gold?, Food? }) só Studio: atalhos de teste
}

local FOLDER_NAME = "Remotes"

function Net.setup()
	assert(RunService:IsServer(), "Net.setup só no servidor")
	local folder = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = FOLDER_NAME
		folder.Parent = ReplicatedStorage
	end
	for _, name in Net.Names do
		if not folder:FindFirstChild(name) then
			local remote = Instance.new("RemoteEvent")
			remote.Name = name
			remote.Parent = folder
		end
	end
end

function Net.event(name: string): RemoteEvent
	assert(Net.Names[name], `Remote desconhecido: {name}`)
	local folder = if RunService:IsServer()
		then ReplicatedStorage:FindFirstChild(FOLDER_NAME)
		else ReplicatedStorage:WaitForChild(FOLDER_NAME)
	assert(folder, "Remotes não configurados (Net.setup)")
	local remote = if RunService:IsServer() then folder:FindFirstChild(name) else folder:WaitForChild(name)
	return remote :: RemoteEvent
end

return Net
