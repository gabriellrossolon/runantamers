--!strict
-- Ferramentas de desenvolvimento. SÓ funcionam no Studio (RunService:IsStudio());
-- no jogo publicado o remote existe mas é ignorado.
-- DevReset: zera o perfil do jogador para testar o tutorial do zero.
-- DevGrant: define Gold e/ou comida para testar (loja, domesticação), a vida do Domador (TamerHp)
-- e dá uma criatura (Creature = { Species, Variant?, Size?, Level?, Stars? }), por exemplo uma variante elemental;
-- SkipTutorial = true pula o tutorial principal; Tips = false zera as dicas opcionais vistas;
-- Xp = n dá XP ao time equipado (mesmo caminho de uma vitória); TamerXp = n dá XP ao Domador.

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
		-- Fora do Studio: só o dono do place, enquanto Config.Data.DevResetLive (TEMPORÁRIO, tirar antes de lançar).
		local liveOwner = Config.Data.DevResetLive == true
			and game.CreatorType == Enum.CreatorType.User
			and player.UserId == game.CreatorId
		if not RunService:IsStudio() and not liveOwner then
			log:warn(`DevReset ignorado fora do Studio: {player.UserId}`)
			return
		end
		-- Encerra a luta antes de trocar o perfil (devolve o selvagem ao mundo).
		local CombatService = require(script.Parent.CombatService) :: any
		CombatService.stopFor(player, "Reset")
		if not DataService.resetForDev(player) then
			return
		end
		-- Zera o que os serviços guardam fora do perfil: time, líder, vida, árvore, ovo.
		require(script.Parent.EggService).forget(player)
		require(script.Parent.TeamService).forget(player)
		require(script.Parent.TamerService).forget(player)
		require(script.Parent.TalentService).republish(player)
		FollowerService.refresh(player)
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
		local tamerHp = args.TamerHp
		if type(tamerHp) == "number" and tamerHp == tamerHp then
			local TamerService = require(script.Parent.TamerService) :: any
			local loss = TamerService.hp(player) - math.max(0, tamerHp)
			if loss > 0 then
				TamerService.damage(player, loss, nil, true)
			end
		end
		-- SkipTutorial = true: pula o tutorial principal (ovo chocado, já venceu um). Tips = false: zera as
		-- dicas opcionais já vistas (tutorial de montar o time).
		if args.SkipTutorial == true then
			data.Starter = "Hatched"
			data.Stats.Defeats = math.max(1, data.Stats.Defeats or 0)
		end
		if args.Tips == false then
			data.Settings.TipTeam = false
		end
		local c = args.Creature
		if type(c) == "table" and type(c.Species) == "string" and Config.Species.ById[c.Species] then
			local variant = if type(c.Variant) == "string" and Config.Variants.find(c.Species, c.Variant) then c.Variant else nil
			local size = if type(c.Size) == "string" and Config.Variants.SizeById[c.Size] then c.Size else "Normal"
			local level = if type(c.Level) == "number" then c.Level else nil
			local stars = if type(c.Stars) == "number" and c.Stars == c.Stars then c.Stars else nil
			require(script.Parent.InventoryService).grant(player, c.Species, variant, size, level, stars)
		end
		if type(args.TamerXp) == "number" and args.TamerXp > 0 then
			require(script.Parent.TalentService).grantXp(player, math.min(args.TamerXp, 10 ^ 6))
		end
		-- Núcleos Rúnicos do Laboratório (Config.Lab).
		if type(args.Cores) == "number" and args.Cores == args.Cores and args.Cores > 0 then
			require(script.Parent.LabService).grantCore(player, math.floor(args.Cores))
		end
		-- Vida do time equipado (fração 0..1; 0 = todos desmaiados, para testar o Hospital).
		if type(args.TeamHp) == "number" and args.TeamHp == args.TeamHp then
			local TeamService = require(script.Parent.TeamService) :: any
			local frac = math.clamp(args.TeamHp, 0, 1)
			for _, id in data.Equipped do
				local rec = data.Creatures[id]
				if rec then
					local max = TeamService.maxHp(player, rec)
					local delta = TeamService.hp(player, id) - max * frac
					if delta > 0 then
						TeamService.damage(player, id, delta)
					end
				end
			end
			TeamService.Changed:Fire(player)
		end
		if type(args.Xp) == "number" and args.Xp > 0 then
			require(script.Parent.TeamService).grantXp(player, math.min(args.Xp, 10 ^ 6))
		end
		SyncService.push(player)
	end)
end

return DevService
