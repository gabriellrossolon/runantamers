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

-- Vida em memória: player -> creatureId -> hp. Espelhada no perfil como rec.Hp (fração 0..1;
-- nil = cheia), então volta igual ao reconectar (MVP §18). Vida 0 = desmaiada: não regenera, só o
-- Hospital revive (MVP §14).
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

-- Vida máxima de uma criatura do jogador.
local function maxOf(_player: Player, rec: any): number
	return math.round(Formulas.creatureMaxHp(rec))
end

function TeamService.maxHp(player: Player, rec: any): number
	return maxOf(player, rec)
end

function TeamService.hp(player: Player, id: string): number
	local data = DataService.get(player)
	local rec = data and data.Creatures[id]
	local max = if rec then maxOf(player, rec) else 1
	local map = mapOf(player)
	if map[id] == nil then
		local saved = rec and tonumber(rec.Hp)
		map[id] = if saved then max * math.clamp(saved, 0, 1) else max
	end
	map[id] = math.min(map[id], max)
	return map[id]
end

-- Guarda a vida no perfil (fração; nil = cheia). Desmaiada fica 0 de verdade.
local function store(player: Player, id: string)
	local data = DataService.get(player)
	local rec = data and data.Creatures[id]
	local hp = health[player] and health[player][id]
	if not rec or not hp then
		return
	end
	local max = maxOf(player, rec)
	rec.Hp = if hp >= max - 0.01 then nil elseif hp <= 0 then 0 else math.max(0.001, math.round(hp / max * 1000) / 1000)
end

-- Publica a vida no modelo do companheiro (barra em cima dele).
local function publishHp(player: Player, id: string)
	local data = DataService.get(player)
	local rec = data and data.Creatures[id]
	if not rec then
		return
	end
	local FollowerService = require(script.Parent.FollowerService) :: any
	FollowerService.setHp(player, id, TeamService.hp(player, id), maxOf(player, rec))
end

local function publishAll(player: Player)
	local data = DataService.get(player)
	if not data then
		return
	end
	for _, id in data.Equipped do
		publishHp(player, id)
	end
end

-- Aplica dano; retorna a vida que sobrou.
function TeamService.damage(player: Player, id: string, amount: number): number
	local hp = math.max(0, TeamService.hp(player, id) - amount)
	mapOf(player)[id] = hp
	store(player, id)
	publishHp(player, id)
	if hp <= 0 then
		TeamService.Changed:Fire(player) -- desmaio: HUD e aviso do Hospital
	end
	return hp
end

-- Cura uma fração da vida máxima; retorna quanto curou.
function TeamService.heal(player: Player, id: string, fraction: number): number
	local data = DataService.get(player)
	local rec = data and data.Creatures[id]
	if not rec then
		return 0
	end
	local max = maxOf(player, rec)
	local before = TeamService.hp(player, id)
	mapOf(player)[id] = math.min(max, before + max * fraction)
	store(player, id)
	publishHp(player, id)
	return mapOf(player)[id] - before
end

function TeamService.isDowned(player: Player, id: string): boolean
	return TeamService.hp(player, id) <= 0
end

-- Time inteiro desmaiado (tem time, ninguém de pé): não pode lutar até passar no Hospital.
function TeamService.teamDowned(player: Player): boolean
	local data = DataService.get(player)
	return data ~= nil and #data.Equipped > 0 and TeamService.firstAlive(player) == nil
end

-- Hospital: todas as criaturas do jogador (time e coleção) com a vida cheia, desmaiadas inclusive.
-- Devolve quantas reviveram e quantas foram curadas (inclui as revividas).
function TeamService.restoreAll(player: Player): (number, number)
	local data = DataService.get(player)
	if not data then
		return 0, 0
	end
	local map = mapOf(player)
	local revived, healed = 0, 0
	for id, rec in data.Creatures do
		local max = maxOf(player, rec)
		local hp = TeamService.hp(player, id)
		if hp < max - 0.01 then
			healed += 1
			if hp <= 0 then
				revived += 1
			end
		end
		map[id] = max
		rec.Hp = nil
	end
	if active[player] == nil or not table.find(data.Equipped, active[player]) then
		TeamService.setActive(player, data.Equipped[1])
	end
	TeamService.Changed:Fire(player)
	return revived, healed
end

-- Quanto falta para o time todo estar cheio (o Hospital só trabalha se houver algo a curar).
function TeamService.needsCare(player: Player): boolean
	local data = DataService.get(player)
	if not data then
		return false
	end
	for id, rec in data.Creatures do
		if TeamService.hp(player, id) < maxOf(player, rec) - 0.01 then
			return true
		end
	end
	return false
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

-- Evolução (Config/Evolution): sobe o estágio se o nível chegou e o modelo do estágio existe.
-- scene=true manda a cena para todos (Fx "Evolve"); senão só avisa o dono. Devolve se evoluiu.
-- Bestiário: estágios de evolução já vistos ("Formas"). Marca do Jovem até o estágio atual.
local function recordStages(data: any, rec: any): boolean
	local stage = Config.Evolution.clamp(rec.Stage)
	local entry = data.Bestiary[rec.Species]
	if stage < 2 or type(entry) ~= "table" then
		return false
	end
	if type(entry.Stages) ~= "table" then
		entry.Stages = {}
	end
	local changed = false
	for s = 2, stage do
		local key = Config.Evolution.Stages[s].Id
		if not entry.Stages[key] then
			entry.Stages[key] = true
			changed = true
		end
	end
	return changed
end

function TeamService.evolve(player: Player, id: string, scene: boolean): boolean
	local data = DataService.get(player)
	local rec = data and data.Creatures[id]
	if not rec then
		return false
	end
	local Evolution = Config.Evolution
	local from = Evolution.clamp(rec.Stage)
	local to = Evolution.target(rec.Species, rec.Level or 1, from)
	if to <= from then
		return false
	end
	rec.Stage = to
	recordStages(data, rec)
	local FollowerService = require(script.Parent.FollowerService) :: any
	FollowerService.rebuild(player, id)
	TeamService.Changed:Fire(player) -- cartas do HUD trocam o retrato
	local payload = {
		UserId = player.UserId,
		CreatureId = id,
		Species = rec.Species,
		Element = rec.Element,
		Size = rec.Size,
		Stars = rec.Stars,
		From = from,
		To = to,
		Quiet = not scene or nil, -- só o aviso para o dono, sem cena
	}
	if scene then
		SyncService.fxAll("Evolve", payload)
	else
		SyncService.fx(player, "Evolve", payload)
	end
	return true
end

-- XP de uma vitória (Config/Levels): todo o time equipado ganha o mesmo. Sobe quantos níveis der;
-- ao subir, a vida máxima cresce e a vida atual ganha a diferença. Avisa todos (Fx "TeamXp"), para o
-- HUD do dono e o brilho de nível nas criaturas que os outros veem.
function TeamService.grantXp(player: Player, amount: number)
	local data = DataService.get(player)
	amount = math.floor(amount)
	if not data or amount <= 0 then
		return
	end
	local Levels = Config.Levels
	local gains = {}
	for _, id in data.Equipped do
		local rec = data.Creatures[id]
		if rec then
			local beforeMax = maxOf(player, rec)
			local level, xp, ups = Levels.addXp(rec.Level or 1, rec.Xp or 0, amount)
			rec.Level, rec.Xp = level, xp
			if ups > 0 then
				local map = mapOf(player)
				local hp = TeamService.hp(player, id)
				if hp > 0 then
					map[id] = math.min(maxOf(player, rec), hp + maxOf(player, rec) - beforeMax)
				end
				store(player, id)
				local FollowerService = require(script.Parent.FollowerService) :: any
				FollowerService.setLevel(player, id, level)
				TeamService.evolve(player, id, true)
			end
			table.insert(gains, { Id = id, Level = level, Xp = xp, Next = Levels.xpToNext(level), Ups = ups })
		end
	end
	SyncService.fxAll("TeamXp", { UserId = player.UserId, Amount = amount, Gains = gains })
	SyncService.push(player)
	TeamService.Changed:Fire(player)
end

-- Lista para o HUD: { Id, Species, Element, Level, Xp, Next, Hp, MaxHp, Stars, Pwr } na ordem do time.
function TeamService.snapshot(player: Player): { any }
	local data = DataService.get(player)
	local team = {}
	if not data then
		return team
	end
	for _, id in data.Equipped do
		local rec = data.Creatures[id]
		if rec then
			table.insert(team, { Id = id, Species = rec.Species, Element = rec.Element, Stage = rec.Stage or 1, Level = rec.Level or 1, Xp = rec.Xp or 0, Next = Config.Levels.xpToNext(rec.Level or 1), Hp = math.ceil(TeamService.hp(player, id)), MaxHp = maxOf(player, rec),
				Stars = rec.Stars or 1, Pwr = Formulas.stats(rec).Pwr })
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

-- SÓ STUDIO (DevReset): esquece vida, líder e luta do perfil antigo e avisa o HUD (time vazio).
function TeamService.forget(player: Player)
	health[player] = nil
	inBattle[player] = nil
	lastFight[player] = nil
	TeamService.setActive(player, nil)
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

-- Fora de luta a vida das criaturas VIVAS volta aos poucos (desmaiada só no Hospital).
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
			local max = maxOf(player, rec)
			if hp > 0 and hp < max then
				map[id] = math.min(max, hp + max * Cfg.RegenPerSecond * dt)
				store(player, id)
				changed = true
			end
		end
	end
	if changed then
		TeamService.Changed:Fire(player)
	end
end

function TeamService.Start()
	-- Toda mudança do time (recuperação, nível, troca) atualiza as barras em cima dos companheiros.
	TeamService.Changed:Connect(publishAll)
	-- Atributo público para o cliente (aviso + caminho até o Hospital) com o time todo desmaiado.
	TeamService.Changed:Connect(function(player)
		if player.Parent then
			player:SetAttribute("TeamDowned", TeamService.teamDowned(player) or nil)
		end
	end)
	DataService.onLoaded(function(player)
		TeamService.ensureStarter(player)
		local data = DataService.get(player)
		if data then
			for id in data.Creatures do
				TeamService.hp(player, id) -- vida salva entra na memória (e volta a regenerar se viva)
			end
		end
		TeamService.Changed:Fire(player)
		-- Modelo de evolução novo enviado: quem já tinha nível evolui agora (aviso depois de carregar).
		task.delay(8, function()
			local data = DataService.get(player)
			if not (data and player.Parent) then
				return
			end
			local any = false
			for id, rec in data.Creatures do
				any = TeamService.evolve(player, id, false) or any
				any = recordStages(data, rec) or any -- saves antigos: preenche as formas já vistas
			end
			if any then
				SyncService.push(player)
			end
		end)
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
