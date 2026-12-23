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
	BattleState = "BattleState", -- {InBattle, Active, Team, Cd1, Cd2, Cd3, Swap, Shield, Deadline, Stunned} só para o dono
	-- C->S
	PortalCovered = "PortalCovered", -- tela opaca para a viagem autorizada
	PortalReady = "PortalReady", -- câmera e avatar assentados no destino
	RequestState = "RequestState",
	Equip = "Equip", -- (creatureId)
	Unequip = "Unequip", -- (creatureId)
	Favorite = "Favorite", -- (creatureId, boolean) marcar/desmarcar favorito
	SetTeam = "SetTeam", -- ({creatureId}) ordem nova do time (arrastar e soltar no Estábulo)
	TeamPreset = "TeamPreset", -- ("Save"|"Load", index)
	BuyFood = "BuyFood", -- (foodId, quantidade) comprar comida no Mercado
	SellCreature = "SellCreature", -- (creatureId) vender criatura fora do time
	CaptureFeed = "CaptureFeed", -- (foodId) comida escolhida para domar
	CaptureAttempt = "CaptureAttempt", -- (sessionId)
	CaptureCancel = "CaptureCancel", -- (sessionId)
	BattleSkill = "BattleSkill", -- (slot 1|2|3) usar poder da criatura em campo
	Execute = "Execute", -- () executar o selvagem atordoado (tecla F): vira Essência
	BattleSpell = "BattleSpell", -- "Begin" | "Cancel" | direção (Vector3) ao soltar
	BattleSwap = "BattleSwap", -- (índice no time 1..3) trocar criatura em campo
	SetSetting = "SetSetting", -- (key, value)
	Fuse = "Fuse", -- (principal, auxiliar1, auxiliar2) fusão no Santuário (servidor valida tudo)
	Mount = "Mount", -- (boolean) conjurar/dispensar o Disco Rúnico (servidor valida e marca "Mounted")
	Recall = "Recall", -- (boolean) começar/cancelar o retorno à cidade (servidor valida e marca "RecallState")
	Dodge = "Dodge", -- () esquiva do Domador (servidor valida cooldown e dá invencibilidade curta)
	Heal = "Heal", -- (cápsula) tratar o time numa cápsula do Hospital (servidor valida tag, distância e luta)
	LabFuse = "LabFuse", -- (idA, idB) gacha de fusão no Laboratório (servidor valida e sorteia)
	HatchEgg = "HatchEgg", -- (slot) chocar o ovo pronto da incubadora (servidor valida distância e tempo)
	TakeEgg = "TakeEgg", -- () receber o ovo do Ancião no fim da conversa do tutorial
	IncubateEgg = "IncubateEgg", -- (slot, tipo) pôr um ovo da bolsa numa incubadora livre
	UnlockIncubator = "UnlockIncubator", -- (slot) liberar a próxima incubadora (nível do Domador + Essência)
	BuyEgg = "BuyEgg", -- (tipo) comprar ovo na loja da Mel
	TakeNest = "TakeNest", -- (índice) pegar o ovo de um ninho da Floresta
	DummyElement = "DummyElement", -- (elementId | "None") elemento do meu boneco de treino
	DummyStop = "DummyStop", -- () encerrar a luta com o boneco de treino
	Grimoire = "Grimoire", -- aprender com a mestra ou equipar
	Special = "Special", -- espaço + direção, ou atualização da mira
	LearnTalent = "LearnTalent", -- (nó) subir um posto na árvore do Domador
	ResetTalents = "ResetTalents", -- () devolver todos os pontos (fora de luta)
	DevReset = "DevReset", -- () só Studio: zera o perfil para testar o tutorial
	DevGrant = "DevGrant", -- ({ Gold?, Food?, TamerHp?, Creature?, Xp?, TamerXp?, Clock? }) só Studio: atalhos de teste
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
