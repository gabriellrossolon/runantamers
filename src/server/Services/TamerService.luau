--!strict
-- Vida do Domador (GDD §5 "Morte do Domador", MVP §6). Fonte única da vida do Domador.
-- O cliente lê pelos atributos do Player: TamerHp, TamerMaxHp e TamerDown (só leitura lá).
-- Dano: hoje só o golpe avisado do selvagem (CombatService chama TamerService.damage).
-- Desmaio: perde Config.Tamer.DeathGoldLoss do Gold, a luta acaba (CombatService confere isDown),
-- e depois de DeathDuration o jogador volta à cidade com a vida cheia. As criaturas ficam como estavam.
-- Regenera fora de luta, depois de RegenDelay sem levar dano.

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Log = require(Shared.Util.Log)
local DataService = require(script.Parent.DataService)
local SyncService = require(script.Parent.SyncService)
local EconomyService = require(script.Parent.EconomyService)
local PortalService = require(script.Parent.PortalService)
local TalentService = require(script.Parent.TalentService)

local log = Log.new("TamerService")
local Cfg = Config.Tamer

local TamerService = {}

local health: { [Player]: number } = {}
local lastHurt: { [Player]: number } = {}
local down: { [Player]: boolean } = {}

-- Vida máxima com a árvore (Vigor).
local function maxOf(player: Player): number
	return math.round(Cfg.MaxHp * (1 + TalentService.bonus(player, "TamerHp")))
end
TamerService.maxHp = maxOf

local function publish(player: Player)
	player:SetAttribute("TamerMaxHp", maxOf(player))
	player:SetAttribute("TamerHp", math.ceil(health[player] or maxOf(player)))
end

function TamerService.hp(player: Player): number
	return health[player] or maxOf(player)
end

function TamerService.isDown(player: Player): boolean
	return down[player] == true
end

local function revive(player: Player)
	if not player.Parent then
		return
	end
	PortalService.sendHome(player)
	health[player] = maxOf(player)
	down[player] = nil
	publish(player)
	player:SetAttribute("TamerDown", nil)
	SyncService.fx(player, "TamerRevived")
end

local function faint(player: Player, source: Vector3?)
	down[player] = true
	player:SetAttribute("TamerDown", true)
	local lost = 0
	local data = DataService.get(player)
	if data then
		lost = math.floor(data.Gold * Cfg.DeathGoldLoss)
		if lost > 0 and EconomyService.trySpend(data, lost) then
			SyncService.push(player)
		else
			lost = 0
		end
	end
	log:info(`desmaiou: {player.UserId} (-{lost} Gold)`)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	SyncService.fxAll("TamerDown", {
		UserId = player.UserId,
		Lost = lost,
		Position = if root then root.Position else nil,
		From = source,
		Duration = Cfg.DeathDuration,
	})
	task.delay(Cfg.DeathDuration, revive, player)
end

-- Aplica dano ao Domador. Retorna a vida que sobrou. Desmaia ao chegar a zero.
-- raw = true ignora a defesa da árvore (ferramenta de teste).
function TamerService.heal(player: Player, fraction: number): number
	if not health[player] or TamerService.isDown(player) then return 0 end
	local before = health[player]
	local cap = maxOf(player)
	health[player] = math.min(cap,before+cap*fraction)
	publish(player)
	return health[player]-before
end

function TamerService.damage(player: Player, amount: number, source: Vector3?, raw: boolean?): number
	if down[player] or type(amount) ~= "number" or amount ~= amount or amount <= 0 then
		return TamerService.hp(player)
	end
	if not raw then
		local guard = TalentService.bonus(player, "TamerGuard")
		if TamerService.hp(player) < maxOf(player) * 0.35 then
			guard += TalentService.bonus(player, "LowGuard")
		end
		amount *= math.max(0.2, 1 - guard)
	end
	local hp = math.max(0, TamerService.hp(player) - amount)
	health[player] = hp
	lastHurt[player] = os.clock()
	publish(player)
	if hp <= 0 then
		faint(player, source)
	end
	return hp
end

local function regen(player: Player, dt: number)
	local hp = health[player]
	local max = maxOf(player)
	if not hp or down[player] or hp >= max then
		return
	end
	if player:GetAttribute("BattleTarget") ~= nil or os.clock() - (lastHurt[player] or 0) < Cfg.RegenDelay then
		return
	end
	local rate = Cfg.RegenPerSecond * (1 + TalentService.bonus(player, "TamerRegen"))
	health[player] = math.min(max, hp + max * rate * dt)
	publish(player)
end

local function track(player: Player)
	health[player] = maxOf(player)
	publish(player)
end

-- Árvore mudou: a vida acompanha a nova máxima (sobe junto; nunca passa do máximo).
local lastMax: { [Player]: number } = {}
local function onTalents(player: Player)
	local max = maxOf(player)
	local before = lastMax[player] or Cfg.MaxHp
	lastMax[player] = max
	local hp = health[player]
	if hp and not down[player] then
		health[player] = math.clamp(hp + math.max(0, max - before), 0, max)
	end
	publish(player)
end

-- SÓ STUDIO (DevReset): vida cheia, sem desmaio.
function TamerService.forget(player: Player)
	health[player] = nil
	lastHurt[player] = nil
	down[player] = nil
	publish(player)
end

function TamerService.Start()
	TalentService.Changed:Connect(onTalents)
	Players.PlayerAdded:Connect(track)
	for _, player in Players:GetPlayers() do
		track(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		health[player] = nil
		lastHurt[player] = nil
		down[player] = nil
		lastMax[player] = nil
	end)
	task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(0.5)
			local t = os.clock()
			local dt = math.min(t - last, 1.5)
			last = t
			for player in health do
				regen(player, dt)
			end
		end
	end)
end

return TamerService
