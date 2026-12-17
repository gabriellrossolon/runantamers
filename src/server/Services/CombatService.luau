--!strict
-- Batalha autoritativa (GDD §5). Orquestra a sessão de luta; vida do time e líder ficam no
-- TeamService e os efeitos dos poderes no SkillService (Strategy).
-- Sessões com máquina de estados (ARCHITECTURE.md §3) e limpeza por Trove (§18):
--   Provocação: Windup (rugido) -> Charging (investida) -> Done | Aborted
--   Luta:       Fighting <-> Stunned -> Ended
-- Cliente só envia intenção: BattleTaunt(spawnId), BattleSkill(slot), BattleSwap(índice) (também fora
-- de luta, para escolher o líder), BattleSpell(direção).
-- Estado público para animação: Player.BattleTarget = SpawnId | Player.ActiveCreature = CreatureId |
-- Model.HP / MaxHP / Stunned / StrikeEpoch. Para o dono: remote BattleState.
-- Fx: Taunted, WildRush, BattleStarted, BattleHit, SkillCast (carga), SkillUsed (impacto), SkillFizzled, SpellCast, SpellConfirmed, WildCharge,
--     WildImpact, ChargeCancelled, Stunned, Recovered, Defeated, CreatureFainted, CreatureSwapped,
--     CreatureEscaped, BattleEnded.
-- Eventos de servidor (Lib/Events): BattleStarted, BattleEnded, CreatureDefeated, GoldChanged.

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Formulas = require(Shared.Util.Formulas)
local Log = require(Shared.Util.Log)
local StateMachine = require(Shared.Util.StateMachine)
local Trove = require(Shared.Util.Trove)
local spellAim = require(Shared.Util.SpellAim)
local Remote = require(script.Parent.Parent.Lib.Remote)
local Guard = require(script.Parent.Parent.Lib.Guard)
local Events = require(script.Parent.Parent.Lib.Events)
local DataService = require(script.Parent.DataService)
local SyncService = require(script.Parent.SyncService)
local EconomyService = require(script.Parent.EconomyService)
local SpawnService = require(script.Parent.SpawnService)
local CaptureService = require(script.Parent.CaptureService)
local TeamService = require(script.Parent.TeamService)
local SkillService = require(script.Parent.SkillService)

local log = Log.new("CombatService")
local Cfg = Config.Combat

type Battle = {
	Player: Player,
	SpawnId: string,
	Machine: any, -- StateMachine: Fighting | Stunned | Ended
	Trove: Trove.Trove, -- atrasos pendentes da luta (projéteis da magia)
	Deadline: number,
	StunUntil: number,
	NextSlam: number,
	NextHit: number,
	NextUpdate: number,
	SlamCount: number,
	Slam: { Position: Vector3, At: number, Radius: number, Heavy: boolean }?,
	ShieldUntil: number,
	Casting: number, -- os.clock() em que a carga do poder termina (0 = livre)
	Cooldowns: { [number]: number },
	NextSpell: number,
	NextSwap: number,
}

local CombatService = {}

local battles: { [Player]: Battle } = {}
local taunts: { [Player]: any } = {} -- StateMachine da provocação em andamento
local lastTaunt: { [Player]: number } = {}
local rng = Random.new()

local function now(): number
	return os.clock()
end

-- os.clock -> tempo do servidor compartilhado com o cliente (para desenhar recargas).
local function toServerTime(t: number): number
	return workspace:GetServerTimeNow() + (t - os.clock())
end

local function isStunned(b: Battle): boolean
	return b.Machine:is("Stunned")
end

local function pushState(player: Player)
	if not DataService.get(player) then
		return
	end
	local b = battles[player]
	Remote.fire("BattleState", player, {
		InBattle = b ~= nil,
		SpawnId = if b then b.SpawnId else nil,
		Active = TeamService.active(player),
		Team = TeamService.snapshot(player),
		Cd1 = if b then toServerTime(b.Cooldowns[1] or 0) else 0,
		Cd2 = if b then toServerTime(b.Cooldowns[2] or 0) else 0,
		Swap = if b then toServerTime(b.NextSwap) else 0,
		Shield = if b then toServerTime(b.ShieldUntil) else 0,
		Deadline = if b then toServerTime(b.Deadline) else 0,
		Spell = if b then toServerTime(b.NextSpell) else 0,
		Casting = if b and b.Casting > now() then toServerTime(b.Casting) else 0,
		Recover = if b and isStunned(b) then toServerTime(b.StunUntil) else 0,
		Impact = if b and b.Slam then toServerTime(b.Slam.At) else 0,
		Heavy = b ~= nil and b.Slam ~= nil and b.Slam.Heavy,
		Stunned = b ~= nil and isStunned(b),
	})
end

local function distanceTo(player: Player, spawnId: string): (number?, number)
	local root = Guard.root(player)
	local spawn = SpawnService.get(spawnId)
	if not root or not spawn then
		return nil, 0
	end
	local extent = spawn.Model:GetExtentsSize().Magnitude / 2
	return (root.Position - spawn.Model:GetPivot().Position).Magnitude, extent
end

-- Encerra a luta. release=true devolve o monstro ao mundo (vida cheia).
local function stop(player: Player, reason: string, release: boolean)
	local b = battles[player]
	if not b then
		return
	end
	battles[player] = nil
	b.Machine:transition("Ended")
	b.Machine:destroy()
	b.Trove:clean()
	if b.Slam then
		SyncService.fxAll("ChargeCancelled", { SpawnId = b.SpawnId })
	end
	TeamService.setInBattle(player, false)
	player:SetAttribute("BattleTarget", nil)
	if release then
		SpawnService.release(b.SpawnId)
	end
	if reason ~= "Silent" then
		SyncService.fx(player, "BattleEnded", { SpawnId = b.SpawnId, Reason = reason })
	end
	Events.BattleEnded:Fire(player, b.SpawnId, reason)
	pushState(player)
end

-- Estados da luta. Entrar em Stunned marca o atordoamento; voltar a Fighting recupera o monstro.
local BATTLE_STATES = {
	Fighting = {
		To = { "Stunned", "Ended" },
		Enter = function(b: Battle, from: string?)
			if from ~= "Stunned" then
				return
			end
			-- Ninguém escolheu domar/derrotar: o monstro se recupera e a luta segue.
			local spawn = SpawnService.get(b.SpawnId)
			local t = now()
			SpawnService.setStunned(b.SpawnId, nil)
			if spawn then
				SpawnService.setHp(b.SpawnId, spawn.MaxHp * Cfg.RecoverTo)
				spawn.Model:SetAttribute("StrikeEpoch", toServerTime(t))
			end
			b.NextSlam = t + 1
			b.NextHit = t + Cfg.BasicPeriod
			b.NextUpdate = t + Cfg.TickInterval
			SyncService.fxAll("Recovered", { SpawnId = b.SpawnId })
		end,
	},
	Stunned = {
		To = { "Fighting", "Ended" },
		Enter = function(b: Battle)
			b.StunUntil = now() + Cfg.StunDuration
			b.Slam = nil
			SpawnService.setStunned(b.SpawnId, b.Player)
			SyncService.fxAll("Stunned", { UserId = b.Player.UserId, SpawnId = b.SpawnId, Duration = Cfg.StunDuration })
		end,
	},
	Ended = { To = {} },
}

-- Aplica dano no selvagem e trata o atordoamento. Retorna o dano aplicado.
local function hitWild(b: Battle, amount: number): number
	local spawn = SpawnService.get(b.SpawnId)
	if not spawn or not b.Machine:is("Fighting") then
		return 0
	end
	local threshold = spawn.MaxHp * Cfg.StunThreshold
	local before = spawn.Hp
	local hp = math.max(before - amount, threshold)
	SpawnService.setHp(b.SpawnId, hp)
	if hp <= threshold then
		b.Machine:transition("Stunned")
		pushState(b.Player)
	end
	return before - hp
end

-- Dano na criatura em campo; desmaio troca para a próxima; todos desmaiados = derrota.
local function hurtActive(player: Player, b: Battle, amount: number)
	local id = TeamService.active(player)
	if not id then
		return
	end
	if TeamService.damage(player, id, amount) > 0 then
		return
	end
	SyncService.fxAll("CreatureFainted", { UserId = player.UserId, CreatureId = id })
	local nextId = TeamService.firstAlive(player)
	TeamService.setActive(player, nextId)
	if not nextId then
		local spawn = SpawnService.get(b.SpawnId)
		SyncService.notify(player, "n.teamFainted", { name = if spawn then spawn.Species else "?" }, "error")
		stop(player, "Lost", true)
	end
end

local function begin(player: Player, spawnId: string, maxDistance: number?, taunted: boolean?)
	local data = DataService.get(player)
	if not data or CaptureService.isCapturing(player) then
		return
	end
	local spawn = SpawnService.get(spawnId)
	if not spawn then
		return
	end
	local current = battles[player]
	if current and current.SpawnId == spawnId then
		return
	end
	-- Provocado: já veio reservado para este jogador.
	if spawn.State ~= "Available" and not (taunted and spawn.ReservedBy == player) then
		SyncService.notify(player, "n.battleBusy", nil, "error")
		return
	end
	local dist, extent = distanceTo(player, spawnId)
	if not dist or dist > (maxDistance or Cfg.StartDistance) + extent then
		return
	end
	if not Formulas.isBiomeOpen(spawn.Biome) then
		SyncService.notify(player, "n.biomeSoon", nil, "error")
		return
	end
	local fighter = TeamService.fighter(player)
	if not fighter then
		SyncService.notify(player, if data.Starter == "Egg" then "n.hatchFirst" elseif #data.Equipped == 0 then "n.noTeam" else "n.teamTired", nil, "error")
		return
	end
	if current then
		stop(player, "Switched", true) -- troca de alvo: o anterior volta livre
	end
	if not SpawnService.reserve(spawnId, player) then
		SyncService.notify(player, "n.battleBusy", nil, "error")
		return
	end
	local t = now()
	local b: Battle = {
		Player = player,
		SpawnId = spawnId,
		Machine = nil :: any,
		Trove = Trove.new(),
		Deadline = t + Cfg.BattleTimeout,
		StunUntil = 0,
		NextHit = t + Cfg.BasicPeriod,
		NextUpdate = t + Cfg.TickInterval,
		SlamCount = 0,
		NextSlam = t + (if taunted then Cfg.FirstStrike else Cfg.SlamInterval * 0.6),
		Slam = nil,
		ShieldUntil = 0,
		Casting = 0,
		Cooldowns = {},
		NextSwap = 0,
		NextSpell = 0,
	}
	b.Machine = StateMachine.new("Battle", BATTLE_STATES :: any, "Fighting", b)
	battles[player] = b
	spawn.Model:SetAttribute("StrikeEpoch", toServerTime(t))
	TeamService.setActive(player, fighter)
	TeamService.setInBattle(player, true)
	player:SetAttribute("BattleTarget", spawnId)
	SyncService.fxAll("BattleStarted", { UserId = player.UserId, SpawnId = spawnId, CreatureId = fighter, Taunted = taunted == true })
	Events.BattleStarted:Fire(player, spawnId, fighter)
	pushState(player)
end

-- Comando CastSkill.
local function useSkill(player: Player, rawSlot: unknown)
	local slot = if rawSlot == 1 or rawSlot == 2 then rawSlot :: number else nil
	local b = battles[player]
	local data = DataService.get(player)
	local id = TeamService.active(player)
	if not slot or not b or not data or not id or not b.Machine:is("Fighting") then
		return
	end
	local rec = data.Creatures[id]
	if not rec or TeamService.hp(player, id) <= 0 then
		return
	end
	local t = now()
	if t < (b.Cooldowns[slot] or 0) or t < b.Casting then
		return
	end
	local skill = SkillService.skillFor(rec.Species, slot)
	if not skill then
		return
	end
	-- Fase 1: carga. A criatura recua e junta energia; o ataque básico pausa e recomeça depois do golpe.
	local windup = (Cfg.SkillWindup[skill.Kind] or 0.6) + (if slot == 2 then Cfg.HeavySkillExtra else 0)
	b.Cooldowns[slot] = t + skill.Cooldown
	b.Casting = t + windup
	local resume = b.Casting + Cfg.SkillRecover
	b.NextHit = resume + Cfg.BasicPeriod
	local spawn = SpawnService.get(b.SpawnId)
	if spawn then
		spawn.Model:SetAttribute("StrikeEpoch", toServerTime(resume))
	end
	local cast = {
		UserId = player.UserId,
		SpawnId = b.SpawnId,
		CreatureId = id,
		Species = rec.Species,
		Skill = skill.Id,
		Kind = skill.Kind,
		Slot = slot,
		Windup = windup,
	}
	SyncService.fxAll("SkillCast", table.clone(cast) :: any)
	local payload = cast :: any
	pushState(player)
	-- Fase 2: impacto. Cancelado se a luta acabar (Trove) ou se a criatura sair de campo.
	b.Trove:delay(windup, function()
		if battles[player] ~= b then
			return
		end
		b.Casting = 0
		local current = DataService.get(player)
		local record = current and current.Creatures[id]
		if TeamService.active(player) ~= id or not record or TeamService.hp(player, id) <= 0 then
			SyncService.fxAll("SkillFizzled", { UserId = player.UserId, CreatureId = id, SpawnId = b.SpawnId })
			pushState(player)
			return
		end
		local result = SkillService.cast({
			Player = player,
			CreatureId = id,
			Record = record,
			HitWild = function(amount)
				return hitWild(b, amount)
			end,
			GrantShield = function(seconds)
				b.ShieldUntil = now() + seconds
			end,
			Rng = rng,
		}, skill)
		payload.Damage = math.floor(result.Damage + 0.5)
		payload.Crit = result.Crit
		payload.Healed = math.floor(result.Healed + 0.5)
		payload.Shield = result.Shield
		SyncService.fxAll("SkillUsed", payload)
		if battles[player] == b then
			pushState(player)
		end
	end)
end

-- Comando CastSpell. Faísca Arcana: projétil mirado (direção da câmera/mouse). O servidor confere se a
-- linha do tiro passa pelo alvo (SpellAim) e aplica o dano quando o projétil chegaria.
local function castSpell(player: Player, rawDir: unknown)
	local b = battles[player]
	local root = Guard.root(player)
	if not b or not b.Machine:is("Fighting") or not root or typeof(rawDir) ~= "Vector3" then
		return
	end
	local dir = rawDir :: Vector3
	local mag = dir.Magnitude
	if mag ~= mag or mag < 0.5 or mag > 2 then
		return
	end
	dir = dir.Unit
	local t = now()
	local S = Cfg.Spell
	if t < b.NextSpell then
		return
	end
	local spawn = SpawnService.get(b.SpawnId)
	if not spawn or spawn.ReservedBy ~= player or (spawn.Model:GetPivot().Position - root.Position).Magnitude > Cfg.LeashDistance then
		return
	end
	b.NextSpell = t + S.Cooldown
	local origin = root.Position + Vector3.new(0, 1.5, 0)
	local size = spawn.Model:GetExtentsSize()
	local center = spawn.Model:GetPivot().Position + Vector3.new(0, size.Y * 0.45, 0)
	local hit, travel = spellAim(origin, dir, center, size)
	local amount = math.max(S.MinDamage, spawn.MaxHp * S.DamageFrac)
	local spawnId = b.SpawnId
	SyncService.fxAll("SpellCast", {
		UserId = player.UserId,
		SpawnId = spawnId,
		Origin = origin,
		Dir = dir,
		Distance = travel,
		Hit = hit,
		Damage = if hit then math.floor(amount + 0.5) else 0,
		Speed = S.Speed,
	})
	pushState(player)
	if hit then
		-- O projétil pertence à luta: se ela acabar antes, o dano não chega.
		b.Trove:delay(travel / S.Speed, function()
			if battles[player] ~= b or not b.Machine:is("Fighting") then
				return
			end
			local dealt = hitWild(b, amount)
			if dealt > 0 then
				SyncService.fx(player, "SpellConfirmed", {
					SpawnId = spawnId, Damage = math.max(1, math.round(dealt)),
				})
			end
		end)
	end
end

-- Comando SwitchCreature (também escolhe o líder fora de luta).
local function swap(player: Player, rawIndex: unknown)
	local index = if type(rawIndex) == "number" and rawIndex == rawIndex then math.floor(rawIndex) else nil
	local b = battles[player]
	local data = DataService.get(player)
	if not index or not data then
		return
	end
	local id = data.Equipped[index]
	if not id or id == TeamService.active(player) or TeamService.hp(player, id) <= 0 then
		return
	end
	if b then
		if now() < b.NextSwap then
			return
		end
		b.NextSwap = now() + Cfg.SwapCooldown
	end
	TeamService.setActive(player, id)
	SyncService.fxAll("CreatureSwapped", { UserId = player.UserId, CreatureId = id })
	pushState(player)
end

-- Comando Attack (provocação). O monstro ruge (Windup), corre até o jogador (Charging) e a luta
-- começa com ele atacando primeiro. Cancelada ao sair: a Trove do estado cancela os atrasos.
local function taunt(player: Player, rawId: unknown)
	local spawnId = Guard.string(rawId, 64)
	local data = DataService.get(player)
	local t = now()
	if not spawnId or not data or battles[player] or taunts[player] or CaptureService.isCapturing(player) then
		return
	end
	if t - (lastTaunt[player] or 0) < Cfg.TauntCooldown then
		return
	end
	local spawn = SpawnService.get(spawnId)
	if not spawn then
		return
	end
	if spawn.State ~= "Available" then
		SyncService.notify(player, "n.battleBusy", nil, "error")
		return
	end
	local dist, extent = distanceTo(player, spawnId)
	if not dist or dist > Cfg.TauntRange + extent then
		return
	end
	if not Formulas.isBiomeOpen(spawn.Biome) then
		SyncService.notify(player, "n.biomeSoon", nil, "error")
		return
	end
	if not TeamService.fighter(player) then
		SyncService.notify(player, if data.Starter == "Egg" then "n.hatchFirst" elseif #data.Equipped == 0 then "n.noTeam" else "n.teamTired", nil, "error")
		return
	end
	if not SpawnService.reserve(spawnId, player) then
		SyncService.notify(player, "n.battleBusy", nil, "error")
		return
	end
	lastTaunt[player] = t

	local fsm
	local function finish(outcome: string)
		if taunts[player] == fsm then
			taunts[player] = nil
		end
		fsm:transition(outcome)
		fsm:destroy()
	end
	fsm = StateMachine.new("Taunt", {
		Idle = { To = { "Windup" } },
		Windup = {
			To = { "Charging", "Aborted" },
			Enter = function()
				SyncService.fxAll("Taunted", { UserId = player.UserId, SpawnId = spawnId, Windup = Cfg.TauntWindup })
				fsm:own(task.delay(Cfg.TauntWindup, function()
					fsm:transition("Charging")
				end))
			end,
		},
		Charging = {
			To = { "Done", "Aborted" },
			Enter = function()
				local s = SpawnService.get(spawnId)
				local root = Guard.root(player)
				if not s or s.ReservedBy ~= player or not root then
					task.defer(finish, "Aborted")
					return
				end
				local from = s.Model:GetPivot().Position
				local flat = Vector3.new(root.Position.X - from.X, 0, root.Position.Z - from.Z)
				local d = flat.Magnitude
				local dir = if d > 0.1 then flat.Unit else Vector3.new(0, 0, -1)
				local stopAt = Cfg.ChargeStop + s.Model:GetExtentsSize().Magnitude / 2
				local run = math.max(0, d - stopAt)
				local spot = from + dir * run
				local ground = SpawnService.groundAt(spot) or Vector3.new(spot.X, from.Y, spot.Z)
				local duration = math.clamp(run / Cfg.ChargeSpeed, 0.25, 1.2)
				SpawnService.moveTo(spawnId, CFrame.lookAt(ground, ground + dir), duration)
				SyncService.fxAll("WildRush", { UserId = player.UserId, SpawnId = spawnId, Duration = duration })
				fsm:own(task.delay(duration, function()
					finish("Done")
				end))
			end,
		},
		Done = {
			To = {},
			Enter = function()
				if player.Parent then
					begin(player, spawnId, Cfg.LeashDistance, true)
				end
				local b = battles[player]
				if not b or b.SpawnId ~= spawnId then
					SpawnService.release(spawnId)
				end
			end,
		},
		Aborted = {
			To = {},
			Enter = function()
				SpawnService.release(spawnId)
			end,
		},
	}, "Idle", {})
	taunts[player] = fsm
	fsm:transition("Windup")
end

local function cancelTaunt(player: Player)
	local fsm = taunts[player]
	if fsm then
		taunts[player] = nil
		fsm:transition("Aborted")
		fsm:destroy()
	end
end

local function tame(player: Player, spawnId: string)
	local b = battles[player]
	if not b or b.SpawnId ~= spawnId or not isStunned(b) then
		return
	end
	-- A luta acaba sem liberar: a sessão de domesticação assume a reserva.
	stop(player, "Silent", false)
	SpawnService.setStunned(spawnId, nil)
	if not CaptureService.choose(player, spawnId) then
		SpawnService.release(spawnId)
	end
end

local function defeat(player: Player, spawnId: string)
	local b = battles[player]
	local data = DataService.get(player)
	local spawn = SpawnService.get(spawnId)
	if not b or b.SpawnId ~= spawnId or not isStunned(b) or not data or not spawn then
		return
	end
	stop(player, "Silent", false)
	local reward = Formulas.defeatReward(spawn.Species, spawn.Mutation, spawn.Biome)
	local species, rarity = spawn.Species, spawn.Rarity
	local position = SpawnService.markCaptured(spawnId)
	EconomyService.addGold(player, reward)
	data.Stats.Defeats += 1
	SyncService.push(player)
	SyncService.fxAll("Defeated", {
		UserId = player.UserId,
		SpawnId = spawnId,
		Position = position,
		Amount = reward,
		Species = species,
		Rarity = rarity,
	})
	Events.CreatureDefeated:Fire(player, species, rarity, reward)
end

local function tickBattle(player: Player, b: Battle)
	local spawn = SpawnService.get(b.SpawnId)
	local data = DataService.get(player)
	if not spawn or not data or spawn.ReservedBy ~= player then
		stop(player, "Lost", false)
		return
	end
	local dist = distanceTo(player, b.SpawnId)
	if not dist or dist > Cfg.LeashDistance then
		stop(player, "Leash", true)
		return
	end
	local t = now()
	if isStunned(b) then
		if t >= b.StunUntil then
			b.Machine:transition("Fighting")
			pushState(player)
		end
		return
	end
	if t >= b.Deadline then
		SyncService.fxAll("CreatureEscaped", { SpawnId = b.SpawnId })
		SyncService.notify(player, "n.fled", { name = spawn.Species }, "error")
		stop(player, "Fled", true)
		return
	end
	local id = TeamService.active(player)
	local rec = id and data.Creatures[id]
	if not id or not rec or not table.find(data.Equipped, id) or TeamService.hp(player, id) <= 0 then
		local nextId = TeamService.firstAlive(player)
		TeamService.setActive(player, nextId)
		if not nextId then
			stop(player, "Lost", true)
		end
		return
	end

	-- Os botes seguem o relógio da luta. O dano médio por segundo continua sendo o poder da criatura.
	local changed = false
	if t >= b.NextHit then
		b.NextHit += Cfg.BasicPeriod
		local crit = rng:NextNumber() < Cfg.CritChance
		local dealt = hitWild(b, Formulas.creaturePower(rec) * Cfg.BasicPeriod * (if crit then Cfg.CritMultiplier else 1))
		if dealt > 0 then
			SyncService.fx(player, "BattleHit", { SpawnId = b.SpawnId, Damage = math.max(1, math.round(dealt)), Crit = crit })
		end
		if isStunned(b) then
			return
		end
	end
	local slamBase = (Cfg.WildSlamDamage[spawn.Rarity] or 20) * (Config.Biomes[spawn.Biome] and Config.Biomes[spawn.Biome].Power or 1)
	if t >= b.NextUpdate then
		b.NextUpdate = t + Cfg.TickInterval
		hurtActive(player, b, slamBase * Cfg.WildChipFraction * Cfg.TickInterval)
		if battles[player] ~= b then
			return
		end
		changed = true
	end

	-- Golpe avisado: marca onde o jogador está; impacta depois do aviso.
	local slam = b.Slam
	if slam and t >= slam.At then
		b.Slam = nil
		changed = true
		local root = Guard.root(player)
		if not root then
			stop(player, "Lost", true)
			return
		end
		local delta = (root.Position - slam.Position) * Vector3.new(1, 0, 1)
		local inside = delta.Magnitude <= slam.Radius
		local blocked = inside and slam.At <= b.ShieldUntil
		local hit = inside and not blocked
		local damage = if slam.Heavy then slamBase * 1.25 else slamBase
		SyncService.fxAll("WildImpact", {
			SpawnId = b.SpawnId, UserId = player.UserId, Position = slam.Position, Radius = slam.Radius,
			Hit = hit, Blocked = blocked, Damage = if hit then math.round(damage) else 0,
		})
		if hit then
			hurtActive(player, b, damage)
		end
	elseif not slam and t >= b.NextSlam then
		local root = Guard.root(player)
		if root then
			b.SlamCount += 1
			local heavy = b.SlamCount % 2 == 0
			local windup = if heavy then Cfg.HeavyWindup else Cfg.SlamWindup
			local radius = if heavy then Cfg.HeavyRadius else Cfg.SlamRadius
			local ground = SpawnService.groundAt(root.Position) or root.Position - Vector3.yAxis * 3
			b.Slam = { Position = ground, At = t + windup, Radius = radius, Heavy = heavy }
			b.NextSlam = t + Cfg.SlamInterval
			changed = true
			SyncService.fxAll("WildCharge", {
				SpawnId = b.SpawnId, UserId = player.UserId, Position = ground,
				Radius = radius, Delay = windup, Impact = toServerTime(t + windup), Heavy = heavy,
			})
		end
	end
	if changed and battles[player] == b then
		pushState(player)
	end
end

-- Compatibilidade: outros serviços chamam por aqui.
function CombatService.ensureStarter(player: Player)
	TeamService.ensureStarter(player)
end

function CombatService.refresh(player: Player)
	TeamService.refresh(player)
end

function CombatService.isBattling(player: Player): boolean
	return battles[player] ~= nil
end

function CombatService.Start()
	SpawnService.BattleRequested:Connect(function(player, spawnId)
		begin(player, spawnId)
	end)
	SpawnService.TameRequested:Connect(tame)
	SpawnService.DefeatRequested:Connect(defeat)
	Remote.on("BattleTaunt", { capacity = 3, refill = 1 }, taunt)
	Remote.on("BattleSkill", { capacity = 6, refill = 4 }, useSkill)
	Remote.on("BattleSwap", { capacity = 4, refill = 2 }, swap)
	Remote.on("BattleSpell", { capacity = 3, refill = 1 }, castSpell)
	TeamService.Changed:Connect(pushState)
	Players.PlayerRemoving:Connect(function(player)
		cancelTaunt(player)
		stop(player, "Silent", true)
		lastTaunt[player] = nil
	end)
	-- Loop central das lutas (ARCHITECTURE.md §19): um só, para todas as sessões.
	task.spawn(function()
		while true do
			task.wait(0.05)
			for player, b in battles do
				local ok, err = pcall(tickBattle, player, b)
				if not ok then
					log:warn(`tick falhou: {err}`)
				end
			end
		end
	end)
end

return CombatService
