--!strict
-- Replica o estado do perfil para o dono (FireClient, nunca broadcast) e mantém leaderstats.
-- push(): snapshot completo (coalescido por frame).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Formulas = require(Shared.Util.Formulas)
local Remote = require(script.Parent.Parent.Lib.Remote)
local DataService = require(script.Parent.DataService)

local SyncService = {}

local pendingFull: { [Player]: boolean } = {}
local LEADERSTAT = "Ouro"

local function snapshot(data: any)
	return {
		Gold = data.Gold,
		Food = data.Food,
		Materials = data.Materials,
		Fusions = data.Fusions,
		Creatures = data.Creatures,
		Equipped = data.Equipped,
		TeamPresets = data.TeamPresets,
		Bestiary = data.Bestiary,
		Stats = data.Stats,
		Settings = data.Settings,
		Tamer = data.Tamer, -- { Level, Xp } do Domador
		Grimoire = data.Grimoire,
		Talents = data.Talents, -- nó -> posto
		Starter = data.Starter, -- "Gift" (falar com o Ancião), "Egg" (ovo na bolsa) ou "Hatched"
		Eggs = data.Eggs, -- bolsa, incubadoras (Ends em os.time), ninhos, tipos já chocados
		Slots = Formulas.slots(data),
	}
end

local function setLeaderstat(player: Player, gold: number)
	local stats = player:FindFirstChild("leaderstats")
	local value = stats and stats:FindFirstChild(LEADERSTAT)
	if value and value:IsA("IntValue") then
		value.Value = math.floor(gold)
	end
end

function SyncService.push(player: Player)
	pendingFull[player] = true
end

-- Compatibilidade: a economia agora vai no snapshot completo.
function SyncService.pushEconomy(player: Player)
	pendingFull[player] = true
end

-- Mensagem localizada no cliente. kind: "info" | "success" | "error" | "reward"
function SyncService.notify(player: Player, key: string, args: { [string]: any }?, kind: string?)
	Remote.fire("Notify", player, key, args or {}, kind or "info")
end

-- Efeito visual/sonoro. Só para o dono (fx) ou para todos (fxAll). Nunca afeta estado.
function SyncService.fx(player: Player, name: string, payload: { [string]: any }?)
	Remote.fire("Fx", player, name, payload or {})
end

function SyncService.fxAll(name: string, payload: { [string]: any }?)
	Remote.fireAll("Fx", name, payload or {})
end

function SyncService.Start()
	local function ensureLeaderstats(player: Player)
		if player:FindFirstChild("leaderstats") then
			return
		end
		local stats = Instance.new("Folder")
		stats.Name = "leaderstats"
		local gold = Instance.new("IntValue")
		gold.Name = LEADERSTAT
		gold.Parent = stats
		stats.Parent = player
		local data = DataService.get(player)
		if data then
			gold.Value = math.floor(data.Gold)
		end
	end
	Players.PlayerAdded:Connect(ensureLeaderstats)
	-- Jogadores que entraram antes do Start (comum no Studio).
	for _, player in Players:GetPlayers() do
		ensureLeaderstats(player)
	end

	DataService.onLoaded(function(player)
		SyncService.push(player)
		setLeaderstat(player, (DataService.get(player) :: any).Gold)
		SyncService.notify(player, "n.welcome", { name = player.DisplayName }, "info")
	end)

	Remote.on("RequestState", { capacity = 3, refill = 0.5 }, function(player)
		if DataService.get(player) then
			SyncService.push(player)
		end
	end)

	RunService.Heartbeat:Connect(function()
		for player in pendingFull do
			pendingFull[player] = nil
			local data = DataService.get(player)
			if data and player.Parent then
				Remote.fire("StateSync", player, snapshot(data))
				setLeaderstat(player, data.Gold)
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		pendingFull[player] = nil
	end)
end

return SyncService
