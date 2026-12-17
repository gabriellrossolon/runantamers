--!strict
-- Ferramentas de desenvolvimento. SÓ funcionam no Studio (RunService:IsStudio());
-- no jogo publicado o remote existe mas é ignorado.
-- DevReset: zera o perfil do jogador para testar o tutorial do zero.
-- DevGrant: define Gold e/ou comida para testar (loja, domesticação).

local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Log = require(Shared.Util.Log)
local Config = require(Shared.Config)
local Remote = require(script.Parent.Parent.Lib.Remote)
local DataService = require(script.Parent.DataService)
local SyncService = require(script.Parent.SyncService)
local FollowerService = require(script.Parent.FollowerService)

local log = Log.new("DevService")

local DevService = {}

function DevService.Start()
	Remote.on("DevReset", { capacity = 1, refill = 0.2 }, function(player)
		if not RunService:IsStudio() then
			log:warn(`DevReset ignorado fora do Studio: {player.UserId}`)
			return
		end
		if not DataService.resetForDev(player) then
			return
		end
		FollowerService.refresh(player)
		require(script.Parent.CombatService).ensureStarter(player)
		SyncService.push(player)
		SyncService.notify(player, "n.devReset", nil, "info")
	end)

	Remote.on("DevGrant", { capacity = 3, refill = 1 }, function(player, args: any)
		if not RunService:IsStudio() then
			log:warn(`DevGrant ignorado fora do Studio: {player.UserId}`)
			return
		end
		local data = DataService.get(player)
		if not data or type(args) ~= "table" then
			return
		end
		local gold = args.Gold
		if type(gold) == "number" and gold == gold and gold >= 0 and gold < 1e12 then
			data.Gold = math.floor(gold)
		end
		if type(args.Food) == "table" then
			for id, n in args.Food do
				if Config.Food.ById[id] and type(n) == "number" and n == n then
					data.Food[id] = math.clamp(math.floor(n), 0, Config.Food.StackLimit)
				end
			end
		end
		SyncService.push(player)
	end)
end

return DevService
