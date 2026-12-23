--!strict
-- Nível do Domador e árvore de habilidades (Config.Levels.Tamer, Config.Talents).
-- Fonte única: data.Tamer { Level, Xp } e data.Talents { [nó] = posto }.
-- Estado público (atributos do Player, para o HUD e para os outros verem):
--   TamerLevel, TamerXp, TamerNext, TalentPoints (pontos livres).
-- Quem aplica os bônus é cada serviço, lendo TalentService.bonus(player, stat):
--   TamerService, CombatService e TamerMagic. Movimento lê os atributos publicados abaixo.
-- Changed dispara quando as escolhas mudam (aprender ou redistribuir).
-- Sem dependência de serviços de luta (evita ciclo).

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Log = require(Shared.Util.Log)
local Signal = require(Shared.Util.Signal)
local Remote = require(script.Parent.Parent.Lib.Remote)
local DataService = require(script.Parent.DataService)
local SyncService = require(script.Parent.SyncService)

local log = Log.new("TalentService")
local Levels = Config.Levels
local Talents = Config.Talents

local TalentService = {}
TalentService.Changed = Signal.new() :: Signal.Signal<Player>

local function free(data: any): number
	return Levels.tamerPoints(data.Tamer.Level) - Talents.spent(data.Talents)
end

local function publish(player: Player)
	local data = DataService.get(player)
	if not data then
		return
	end
	player:SetAttribute("TamerLevel", data.Tamer.Level)
	player:SetAttribute("TamerXp", data.Tamer.Xp)
	player:SetAttribute("TamerNext", Levels.tamerXpToNext(data.Tamer.Level))
	player:SetAttribute("TalentPoints", free(data))
	for _, stat in { "Sprint", "DodgeRange", "DodgeRecovery" } do
		player:SetAttribute("Talent"..stat, Talents.bonus(data.Talents, stat))
	end
end

-- Tem a passiva (Config.Talents.Passives)?
function TalentService.has(player: Player, id: string): boolean
	local data = DataService.get(player)
	return data ~= nil and Talents.has(data.Talents, id)
end

-- Bônus somado de um atributo da árvore (0 sem perfil).
function TalentService.bonus(player: Player, stat: string): number
	local data = DataService.get(player)
	return if data then Talents.bonus(data.Talents, stat) else 0
end

function TalentService.level(player: Player): number
	local data = DataService.get(player)
	return if data then data.Tamer.Level else 1
end

-- XP de uma vitória para o Domador (o bônus "TamerXp" da árvore entra aqui).
function TalentService.grantXp(player: Player, amount: number)
	local data = DataService.get(player)
	amount = math.floor(amount * (1 + TalentService.bonus(player, "TamerXp")))
	if not data or amount <= 0 then
		return
	end
	local level, xp, ups = Levels.addTamerXp(data.Tamer.Level, data.Tamer.Xp, amount)
	data.Tamer.Level, data.Tamer.Xp = level, xp
	publish(player)
	SyncService.fx(player, "TamerXp", { Amount = amount, Level = level, Xp = xp, Next = Levels.tamerXpToNext(level) })
	if ups > 0 then
		SyncService.fxAll("TamerLevelUp", { UserId = player.UserId, Level = level, Points = free(data), Gained = ups * Levels.Tamer.PointsPerLevel })
		log:info(`{player.UserId} Domador Nv. {level}`)
	end
	SyncService.push(player)
end

local function learn(player: Player, rawId: unknown)
	local data = DataService.get(player)
	if not data or type(rawId) ~= "string" then
		return
	end
	local node = Talents.ById[rawId]
	if not node then
		return
	end
	local why = Talents.blocker(data.Talents, rawId)
	if why == "Locked" then
		SyncService.notify(player, "talent.n.locked", { n = Talents.tierNeed(node.Branch, node.Tier) }, "error")
		return
	elseif why then
		return
	end
	if free(data) <= 0 then
		SyncService.notify(player, "talent.n.noPoints", nil, "error")
		return
	end
	local rank = (data.Talents[rawId] or 0) + 1
	data.Talents[rawId] = rank
	publish(player)
	SyncService.fx(player, "TalentLearned", { Id = rawId, Rank = rank })
	SyncService.push(player)
	TalentService.Changed:Fire(player)
end

local function reset(player: Player)
	local data = DataService.get(player)
	if not data or next(data.Talents) == nil then
		return
	end
	if player:GetAttribute("BattleTarget") ~= nil then
		SyncService.notify(player, "talent.n.inBattle", nil, "error")
		return
	end
	local back = Talents.spent(data.Talents)
	data.Talents = {}
	publish(player)
	SyncService.fx(player, "TalentReset", { Points = back })
	SyncService.push(player)
	TalentService.Changed:Fire(player)
end

-- Republica nível, XP e pontos (DevReset: o perfil foi trocado no lugar).
function TalentService.republish(player: Player)
	publish(player)
	TalentService.Changed:Fire(player)
end

function TalentService.Start()
	DataService.onLoaded(function(player)
		publish(player)
		TalentService.Changed:Fire(player)
	end)
	Remote.on("LearnTalent", { capacity = 8, refill = 4 }, learn)
	Remote.on("ResetTalents", { capacity = 2, refill = 0.5 }, reset)
	Players.PlayerRemoving:Connect(function(player)
		for _, name in { "TamerLevel", "TamerXp", "TamerNext", "TalentPoints", "TalentSprint", "TalentDodgeRange", "TalentDodgeRecovery" } do
			player:SetAttribute(name, nil)
		end
	end)
end

return TalentService
