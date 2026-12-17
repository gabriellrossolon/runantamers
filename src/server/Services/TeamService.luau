--!strict
-- Equipe do Domador (GDD §4): vida das criaturas, criatura ativa/líder, recuperação fora de luta e
-- parceiro inicial. Fonte única da vida das criaturas na sessão (ARCHITECTURE.md §23).
-- O CombatService usa estas funções; quando algo do time muda, Changed dispara (o CombatService
-- reenvia o BattleState). Sem dependência do CombatService (evita ciclo).
-- Estado público: Player.ActiveCreature = CreatureId.

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Formulas = require(Shared.Util.Formulas)
local Signal = require(Shared.Util.Signal)
local DataService = require(script.Parent.DataService)
local SyncService = require(script.Parent.SyncService)

local Cfg = Config.Combat

local TeamService = {}
TeamService.Changed = Signal.new() :: Signal.Signal<Player>

-- Vida por sessão (não salva ainda): player -> creatureId -> hp
local health: { [Player]: { [string]: number } } = {}
local active: { [Player]: string } = {}
local inBattle: { [Player]: boolean } = {}
local lastFight: { [Player]: number } = {}

local function mapOf(player: Player): { [string]: number }
	local map = health[player]
	if not map then
		map = {}
		health[player] = map
	end
	return map
end

function TeamService.maxHp(rec: any): number
	return Formulas.creatureMaxHp(rec)
end

function TeamService.hp(player: Player, id: string): number
	local data = DataService.get(player)
	local rec = data and data.Creatures[id]
	local max = if rec then Formulas.creatureMaxHp(rec) else 1
	local map = mapOf(player)
	if map[id] == nil then
		map[id] = max
	end
	map[id] = math.min(map[id], max)
	return map[id]
end

-- Aplica dano; retorna a vida que sobrou.
function TeamService.damage(player: Player, id: string, amount: number): number
	local hp = math.max(0, TeamService.hp(player, id) - amount)
	mapOf(player)[id] = hp
	return hp
end

-- Cura uma fração da vida máxima; retorna quanto curou.
function TeamService.heal(player: Player, id: string, fraction: number): number
	local data = DataService.get(player)
	local rec = data and data.Creatures[id]
	if not rec then
		return 0
	end
	local max = Formulas.creatureMaxHp(rec)
	local before = TeamService.hp(player, id)
	mapOf(player)[id] = math.min(max, before + max * fraction)
	return mapOf(player)[id] - before
end

function TeamService.firstAlive(player: Player): string?
	local data = DataService.get(player)
	if not data then
		return nil
	end
	for _, id in data.Equipped do
		if data.Creatures[id] and TeamService.hp(player, id) > 0 then
			return id
		end
	end
	return nil
end

function TeamService.active(player: Player): string?
	return active[player]
end

function TeamService.setActive(player: Player, id: string?)
	active[player] = id
	player:SetAttribute("ActiveCreature", id)
end

-- Quem entra na luta: o líder escolhido, se puder lutar; senão o primeiro vivo.
function TeamService.fighter(player: Player): string?
	local data = DataService.get(player)
	local id = active[player]
	if data and id and TeamService.hp(player, id) > 0 and table.find(data.Equipped, id) then
		return id
	end
	return TeamService.firstAlive(player)
end

-- O CombatService avisa quando a luta começa/termina (a recuperação espera RegenDelay depois).
function TeamService.setInBattle(player: Player, on: boolean)
	if inBattle[player] and not on then
		lastFight[player] = os.clock()
	end
	inBattle[player] = on or nil
end

-- Lista para o HUD: { Id, Species, Hp, MaxHp } na ordem do time.
function TeamService.snapshot(player: Player): { any }
	local data = DataService.get(player)
	local team = {}
	if not data then
		return team
	end
	for _, id in data.Equipped do
		local rec = data.Creatures[id]
		if rec then
			table.insert(team, { Id = id, Species = rec.Species, Hp = math.ceil(TeamService.hp(player, id)), MaxHp = Formulas.creatureMaxHp(rec) })
		end
	end
	return team
end

-- Time mudou (Estábulo): se o líder saiu do time, escolhe outro.
function TeamService.refresh(player: Player)
	local data = DataService.get(player)
	if not data then
		return
	end
	if active[player] and not table.find(data.Equipped, active[player]) then
		TeamService.setActive(player, TeamService.firstAlive(player))
	end
	TeamService.Changed:Fire(player)
end

-- Rede de segurança: quem já chocou o ovo inicial e ficou sem nenhuma criatura recebe uma.
-- (Antes do ovo, o time fica vazio: a primeira criatura vem do EggService.)
function TeamService.ensureStarter(player: Player)
	local data = DataService.get(player)
	if not data or next(data.Creatures) ~= nil or data.Starter ~= "Hatched" then
		return
	end
	local InventoryService = require(script.Parent.InventoryService) :: any
	local id = InventoryService.grantStarter(player, Cfg.StarterSpecies)
	if id then
		table.insert(data.Equipped, id)
		local FollowerService = require(script.Parent.FollowerService) :: any
		FollowerService.refresh(player)
		SyncService.push(player)
	end
	health[player] = nil
	TeamService.setActive(player, nil)
end

-- Fora de luta a vida do time volta aos poucos.
local function regen(player: Player, dt: number)
	local data = DataService.get(player)
	local map = health[player]
	if not data or not map or inBattle[player] then
		return
	end
	if os.clock() - (lastFight[player] or 0) < Cfg.RegenDelay then
		return
	end
	local changed = false
	for id, hp in map do
		local rec = data.Creatures[id]
		if not rec then
			map[id] = nil
		else
			local max = Formulas.creatureMaxHp(rec)
			if hp < max then
				map[id] = math.min(max, hp + max * Cfg.RegenPerSecond * dt)
				changed = true
			end
		end
	end
	if changed then
		TeamService.Changed:Fire(player)
	end
end

function TeamService.Start()
	DataService.onLoaded(function(player)
		TeamService.ensureStarter(player)
		TeamService.Changed:Fire(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		health[player] = nil
		active[player] = nil
		inBattle[player] = nil
		lastFight[player] = nil
	end)
	task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(Cfg.TickInterval)
			local t = os.clock()
			local dt = math.min(t - last, Cfg.TickInterval * 3)
			last = t
			for player in health do
				regen(player, dt)
			end
		end
	end)
end

return TeamService
