--!strict
-- Hospital (MVP §14): o jogador usa uma cápsula de cura (tag Config.Hospital.Tag) e todas as suas
-- criaturas voltam com a vida cheia, desmaiadas inclusive. Cliente só pede ("Heal", cápsula);
-- aqui valida tag, distância, luta e recarga. Cena para todos: Fx "Healed".

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Remote = require(script.Parent.Parent.Lib.Remote)
local Guard = require(script.Parent.Parent.Lib.Guard)
local DataService = require(script.Parent.DataService)
local SyncService = require(script.Parent.SyncService)
local TeamService = require(script.Parent.TeamService)

local Cfg = Config.Hospital

local HospitalService = {}

local nextUse: { [Player]: number } = {}
local busy: { [Instance]: Player } = {} -- cápsula ocupada -> quem está usando

local function podCenter(pod: Instance): Vector3?
	if pod:IsA("Model") then
		return pod:GetPivot().Position
	elseif pod:IsA("BasePart") then
		return pod.Position
	end
	return nil
end

local function heal(player: Player, podArg: unknown)
	if typeof(podArg) ~= "Instance" then
		return
	end
	local pod = podArg :: Instance
	if not CollectionService:HasTag(pod, Cfg.Tag) or not pod:IsDescendantOf(workspace) then
		return
	end
	local data = DataService.get(player)
	local root = Guard.root(player)
	local center = podCenter(pod)
	if not data or not root or not center or (root.Position - center).Magnitude > Cfg.Range then
		return
	end
	local t = os.clock()
	if (nextUse[player] or 0) > t or player:GetAttribute("Healing") then
		return
	end
	local CombatService = require(script.Parent.CombatService) :: any
	if CombatService.isBattling(player) then
		SyncService.notify(player, "n.hospital.battle", nil, "error")
		return
	end
	if next(data.Creatures) == nil then
		SyncService.notify(player, "n.hospital.none", nil, "info")
		return
	end
	if not TeamService.needsCare(player) then
		nextUse[player] = t + 1
		SyncService.fx(player, "HealFull", { Pod = pod })
		SyncService.notify(player, "n.hospital.full", nil, "info")
		return
	end
	local other = busy[pod]
	if other and other.Parent then
		SyncService.notify(player, "n.hospital.busy", nil, "error")
		return
	end
	busy[pod] = player
	nextUse[player] = t + Cfg.Duration + Cfg.Cooldown
	player:SetAttribute("Healing", true)
	SyncService.fxAll("Healed", { UserId = player.UserId, Pod = pod, Duration = Cfg.Duration })
	task.delay(Cfg.Duration, function()
		if busy[pod] == player then
			busy[pod] = nil
		end
		if not player.Parent then
			return
		end
		player:SetAttribute("Healing", nil)
		local revived, healed = TeamService.restoreAll(player)
		SyncService.fx(player, "HealDone", { Pod = pod, Revived = revived, Healed = healed })
		if revived > 0 then
			SyncService.notify(player, "n.hospital.revived", { n = revived }, "success")
		else
			SyncService.notify(player, "n.hospital.healed", nil, "success")
		end
		SyncService.push(player)
	end)
end

function HospitalService.Start()
	Remote.on("Heal", { capacity = 3, refill = 0.5 }, heal)
	Players.PlayerRemoving:Connect(function(player)
		nextUse[player] = nil
		for pod, who in busy do
			if who == player then
				busy[pod] = nil
			end
		end
	end)
end

return HospitalService
