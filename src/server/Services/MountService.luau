--!strict
-- Montaria do Domador (Config.Mount). O servidor é a fonte de quem está montado: atributo "Mounted"
-- no Player, que todos os clientes leem para desenhar o Disco Rúnico embaixo dele.
-- Regras: só fora de luta, vivo, fora de viagem de portal; cooldown curto entre conjurar e dispensar.
-- Desmonta sozinho ao entrar em luta, desmaiar, viajar ou trocar de personagem.
-- A velocidade fica no cliente (como a corrida); o disco não dá vantagem em combate nem na economia.

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Remote = require(script.Parent.Parent.Lib.Remote)

local MountService = {}

local lastToggle: { [Player]: number } = {}

local function blocked(player: Player): boolean
	return player:GetAttribute("BattleTarget") ~= nil
		or player:GetAttribute("TamerDown") == true
		or player:GetAttribute("PortalTravel") == true
end

local function alive(player: Player): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0 and character:FindFirstChild("HumanoidRootPart") ~= nil
end

function MountService.isMounted(player: Player): boolean
	return player:GetAttribute("Mounted") == true
end

function MountService.dismount(player: Player)
	if player:GetAttribute("Mounted") then
		player:SetAttribute("Mounted", nil)
	end
end

local function request(player: Player, want: unknown)
	if type(want) ~= "boolean" then
		return
	end
	if want == MountService.isMounted(player) then
		return
	end
	if not want then
		MountService.dismount(player)
		return
	end
	local now = os.clock()
	if now - (lastToggle[player] or -math.huge) < Config.Mount.Cooldown then
		return
	end
	if blocked(player) or not alive(player) then
		return
	end
	lastToggle[player] = now
	player:SetAttribute("Mounted", true)
end

local function watch(player: Player)
	for _, name in { "BattleTarget", "TamerDown", "PortalTravel" } do
		player:GetAttributeChangedSignal(name):Connect(function()
			if blocked(player) then
				MountService.dismount(player)
			end
		end)
	end
	player.CharacterAdded:Connect(function()
		MountService.dismount(player)
	end)
	player.CharacterRemoving:Connect(function()
		MountService.dismount(player)
	end)
end

function MountService.Start()
	Remote.on("Mount", { capacity = 4, refill = 2 }, request)
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastToggle[player] = nil
	end)
end

return MountService
