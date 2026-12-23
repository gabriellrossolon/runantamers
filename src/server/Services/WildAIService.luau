--!strict
-- Comportamento das criaturas selvagens livres (pedido do dono, 18/12/2026). Config.WildAI (PROVISÓRIO).
-- FSM por criatura (ARCHITECTURE.md §3), só enquanto o spawn está Available:
--   Idle --tempo--> Patrol --chegou--> Idle
--   Idle/Patrol --Domador perto (agressiva)--> Alert --tempo--> luta (CombatService.engage) | Idle
--   Idle/Patrol --Domador perto (passiva)--> Flee --longe/descansou--> Idle
-- Em luta, atordoada ou sendo domada (Reserved), a reserva manda e a IA não mexe.
-- Quem está lutando ou domando fica numa bolha (Cfg.BusyBubble): as outras não patrulham para dentro dela.
-- Depois de uma luta OU de uma domesticação (deu certo ou não), Cfg.AggroGrace s sem emboscada.
-- O servidor só decide e chama SpawnService.moveTo; os clientes animam a caminhada (WorldFxController).
-- Um loop central para todas (§19), com decisões espaçadas para quem não tem jogador perto (§20).
-- Fx: WildAlert { SpawnId, UserId, Duration } e WildFlee { SpawnId }.

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Log = require(Shared.Util.Log)
local StateMachine = require(Shared.Util.StateMachine)
local Events = require(script.Parent.Parent.Lib.Events)
local Guard = require(script.Parent.Parent.Lib.Guard)
local SyncService = require(script.Parent.SyncService)
local SpawnService = require(script.Parent.SpawnService)
local CombatService = require(script.Parent.CombatService)
local CaptureService = require(script.Parent.CaptureService)

local log = Log.new("WildAIService")
local Cfg = Config.WildAI

type Brain = {
	Id: string,
	Machine: any, -- StateMachine: Idle | Patrol | Alert | Flee
	Until: number,
	NextThink: number,
	Target: Player?,
	NoticeUntil: number,
}

local WildAIService = {}

local brains: { [string]: Brain } = {}
local grace: { [Player]: number } = {} -- os.clock() até quando ninguém embosca este jogador
local rng = Random.new()

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function roll(range: NumberRange): number
	return rng:NextNumber(range.Min, range.Max)
end

local function temperament(species: string): string
	return Cfg.Temperament[species] or Cfg.DefaultTemperament
end

local STATES = {
	Idle = {
		To = { "Patrol", "Alert", "Flee" },
		Enter = function(brain: Brain)
			brain.Target = nil
			brain.Until = os.clock() + roll(Cfg.IdleTime)
		end,
	},
	Patrol = { To = { "Idle", "Alert", "Flee" } },
	Alert = { To = { "Idle" } },
	Flee = { To = { "Idle", "Flee" } },
}

-- Chão firme (terreno sem água e pouco inclinado) e caminho reto sem tronco/parede no meio.
local terrainParams = RaycastParams.new()
terrainParams.FilterType = Enum.RaycastFilterType.Include
terrainParams.FilterDescendantsInstances = { workspace.Terrain }
local wallParams = RaycastParams.new()
wallParams.FilterType = Enum.RaycastFilterType.Exclude
wallParams.RespectCanCollide = true
local roomParams = OverlapParams.new()
roomParams.FilterType = Enum.RaycastFilterType.Exclude
roomParams.RespectCanCollide = true

local function walkable(from: Vector3, to: Vector3, zone: string?): Vector3?
	if zone and Config.ForestZones.habitat(to) ~= zone then return nil end
	for i=1, math.floor((to-from).Magnitude/4) do
		local mid = from:Lerp(to, i/(math.floor((to-from).Magnitude/4)+1))
		if zone and Config.ForestZones.habitat(mid) ~= zone then return nil end
		local sample = workspace:Raycast(mid + Vector3.yAxis*15, -Vector3.yAxis*30, terrainParams)
		if not sample or sample.Material == Enum.Material.Water or math.abs(sample.Position.Y-mid.Y)>3 then return nil end
	end
	local hit = workspace:Raycast(to + Vector3.yAxis * 30, -Vector3.yAxis * 80, terrainParams)
	if not hit or hit.Material == Enum.Material.Water or hit.Normal.Y < 0.75 then
		return nil
	end
	if math.abs(hit.Position.Y - from.Y) > 9 then
		return nil
	end
	local ignore: { Instance } = { workspace.Terrain }
	local wild = workspace:FindFirstChild("World") and workspace.World:FindFirstChild("WildCreatures")
	if wild then table.insert(ignore, wild) end
	local followers = workspace:FindFirstChild("Followers")
	if followers then table.insert(ignore, followers) end
	for _, plr in Players:GetPlayers() do
		if plr.Character then table.insert(ignore, plr.Character) end
	end
	wallParams.FilterDescendantsInstances = ignore
	local start = from + Vector3.yAxis * 2
	local finish = hit.Position + Vector3.yAxis * 2
	if workspace:Raycast(start, finish - start, wallParams) then
		return nil
	end
	-- Destino com espaço para o corpo (22/12/2026): o raio fino passava rente a troncos e pedras,
	-- e o Runan parava dentro deles.
	roomParams.FilterDescendantsInstances = ignore
	if #workspace:GetPartBoundsInBox(CFrame.new(hit.Position + Vector3.new(0, 3.2, 0)), Vector3.new(4.5, 5.5, 4.5), roomParams) > 0 then
		return nil
	end
	return hit.Position
end

local function walk(spawnId: string, from: Vector3, to: Vector3, speed: number): number
	local dir = flat(to - from)
	local look = if dir.Magnitude > 0.1 then to + dir.Unit else to + Vector3.new(0, 0, -1)
	local duration = math.max(0.25, dir.Magnitude / speed)
	SpawnService.moveTo(spawnId, CFrame.lookAt(to, Vector3.new(look.X, to.Y, look.Z)), duration)
	return duration
end

-- A visão inclui o terreno e ignora os próprios Domadores e suas criaturas.
local function visible(position: Vector3, root: BasePart): boolean
	if math.abs(root.Position.Y - position.Y) > Cfg.MaxHeightGap then return false end
	local eye = position + Vector3.yAxis * 2
	local params = RaycastParams.new()
	params.RespectCanCollide = true
	local ignore: { Instance } = {}
	for _, p in Players:GetPlayers() do
		if p.Character then table.insert(ignore, p.Character) end
	end
	local world = workspace:FindFirstChild("World")
	local wild = world and world:FindFirstChild("WildCreatures")
	if wild then table.insert(ignore, wild) end
	local followers = workspace:FindFirstChild("Followers")
	if followers then table.insert(ignore, followers) end
	params.FilterDescendantsInstances = ignore
	return not workspace:Raycast(eye, root.Position - eye, params)
end

local function nearest(position: Vector3, radius: number, aggressive: boolean, t: number, zone: string?): (Player?, number)
	local best, bestDist, nearestDist = nil, math.huge, math.huge
	for _, plr in Players:GetPlayers() do
		local root = Guard.root(plr)
		if root and not plr:GetAttribute("TamerDown") then
			local d = flat(root.Position - position).Magnitude
			nearestDist = math.min(nearestDist, d)
			if d < bestDist and d <= radius and (not aggressive or
				((not zone or Config.ForestZones.at(root.Position) == zone)
					and t >= (grace[plr] or 0) and CombatService.canEngage(plr))) and visible(position, root) then
				best, bestDist = plr, d
			end
		end
	end
	return best, if best then bestDist else nearestDist
end

-- Lutando ou domando: ninguém de fora chega perto (a luta/domesticação é só dele e do alvo).
local function busyRoots(): { Vector3 }
	local list = {}
	for _, plr in Players:GetPlayers() do
		if CombatService.isBattling(plr) or CaptureService.isCapturing(plr) then
			local root = Guard.root(plr)
			if root then table.insert(list, root.Position) end
		end
	end
	return list
end

local function intrudes(from: Vector3, goal: Vector3, busy: { Vector3 }): boolean
	for _, pos in busy do
		local near = flat(goal - pos).Magnitude < Cfg.BusyBubble
		-- Já está dentro da bolha: só aceita trechos que se afastam.
		if near and flat(goal - pos).Magnitude <= flat(from - pos).Magnitude then
			return true
		end
	end
	return false
end

local function patrol(brain: Brain, spawn: any, position: Vector3)
	local home = spawn.Home.Position
	local busy = busyRoots()
	for _ = 1, 6 do
		local angle = rng:NextNumber(0, math.pi * 2)
		local goal = position + Vector3.new(math.cos(angle), 0, math.sin(angle)) * roll(Cfg.PatrolStep)
		if flat(goal - home).Magnitude > Cfg.PatrolRadius then
			-- Longe de casa: o próximo trecho puxa de volta.
			goal = home + flat(goal - home).Unit * rng:NextNumber(0, Cfg.PatrolRadius * 0.6)
		end
		local ground = if intrudes(position, goal, busy) then nil else walkable(position, goal, spawn.Zone)
		if ground then
			brain.Machine:transition("Patrol")
			brain.Until = os.clock() + walk(brain.Id, position, ground, Cfg.WalkSpeed)
			return
		end
	end
	brain.Until = os.clock() + roll(Cfg.IdleTime)
end

local function flee(brain: Brain, spawn: any, position: Vector3, threat: Vector3)
	local away = flat(position - threat)
	away = if away.Magnitude > 0.1 then away.Unit else Vector3.new(1, 0, 0)
	local home = spawn.Home.Position
	-- Tenta direto para longe; depois abre para os lados. Nunca passa da coleira de casa.
	for _, turn in { 0, 0.5, -0.5, 1, -1, 1.6, -1.6 } do
		local dir = CFrame.Angles(0, turn + rng:NextNumber(-0.2, 0.2), 0):VectorToWorldSpace(away)
		local goal = position + dir * roll(Cfg.FleeDistance)
		if flat(goal - home).Magnitude <= Cfg.HomeLeash then
			local ground = walkable(position, goal, spawn.Zone)
			if ground then
				local calm = not brain.Machine:is("Flee")
				brain.Machine:transition("Flee")
				brain.Until = os.clock() + walk(brain.Id, position, ground, Cfg.FleeSpeed) + Cfg.FleeRest
				if calm then
					SyncService.fxAll("WildFlee", { SpawnId = brain.Id })
				end
				return
			end
		end
	end
	-- Encurralada: dá o sinal uma vez e espera antes de recalcular uma saída.
	if not brain.Machine:is("Flee") then
		brain.Machine:transition("Flee")
		SyncService.fxAll("WildFlee", { SpawnId = brain.Id })
	end
	brain.Until = os.clock() + 0.6
end

-- Calma: anda um trecho, para um pouco, anda de novo.
local function wander(brain: Brain, spawn: any, position: Vector3, t: number)
	if spawn.Zone == "Crown" or SpawnService.isMoving(brain.Id) then
		return
	end
	if brain.Machine:is("Patrol") then
		brain.Machine:transition("Idle")
	elseif brain.Machine:is("Idle") and t >= brain.Until then
		patrol(brain, spawn, position)
	end
end

local function think(brain: Brain, spawn: any, t: number)
	local position = SpawnService.position(brain.Id)
	if not position then
		return
	end
	local extent = spawn.Model:GetExtentsSize().Magnitude / 2
	local aggressive = temperament(spawn.Species) == "Aggressive"
	local trigger = if aggressive then Cfg.AggroRadius else Cfg.FleeRadius
	local player, dist = nearest(position, extent + trigger + Cfg.NoticeMargin, aggressive, t, spawn.Zone)
	local edge = dist - extent
	if not player or dist > Cfg.AwareRadius then
		if brain.NoticeUntil == math.huge then brain.NoticeUntil = t + Cfg.NoticeReset end
		-- Mantém o ritmo rápido perto de jogadores mesmo quando estão atrás de cobertura.
		brain.NextThink = t + (if dist <= Cfg.AwareRadius then Cfg.Tick else Cfg.FarTick)
		if brain.Machine:is("Alert") or brain.Machine:is("Flee") then
			brain.Machine:transition("Idle")
		end
		wander(brain, spawn, position, t)
		return
	end
	brain.NextThink = t + Cfg.Tick
	if edge > trigger and not brain.Machine:is("Alert") and not brain.Machine:is("Flee")
		and t >= brain.NoticeUntil then
		brain.NoticeUntil = math.huge
		SyncService.fx(player, "WildNotice", { SpawnId = brain.Id, UserId = player.UserId, Duration = Cfg.NoticeTime })
		local root = Guard.root(player)
		if root and not SpawnService.isMoving(brain.Id) and brain.Machine:is("Idle") then
			brain.Until = t + Cfg.NoticeTime
			SpawnService.moveTo(brain.Id, CFrame.lookAt(position, position + flat(root.Position - position)), 0.32)
		end
	end

	if brain.Machine:is("Alert") then
		local target = brain.Target
		local root = target and Guard.root(target)
		local stillThere = root ~= nil and (not spawn.Zone or Config.ForestZones.at(root.Position) == spawn.Zone)
			and visible(position, root) and flat(root.Position - position).Magnitude - extent <= Cfg.AggroRadius + Cfg.AlertLeave
		if not target or not stillThere or not CombatService.canEngage(target) then
			brain.Machine:transition("Idle")
		elseif t >= brain.Until then
			brain.Machine:transition("Idle")
			if CombatService.engage(target, brain.Id) then
				grace[target] = nil
			end
		end
		return
	end

	if aggressive then
		if edge <= Cfg.AggroRadius then
			local root = Guard.root(player) :: BasePart
			-- Para, vira para o Domador e avisa com "!" antes de avançar.
			local face = flat(root.Position - position)
			if face.Magnitude > 0.1 then
				SpawnService.moveTo(brain.Id, CFrame.lookAt(position, position + face.Unit), 0.2)
			end
			brain.Machine:transition("Alert")
			brain.Target = player
			brain.Until = t + Cfg.AlertTime
			SyncService.fxAll("WildAlert", { SpawnId = brain.Id, UserId = player.UserId, Duration = Cfg.AlertTime })
			return
		end
	elseif edge <= Cfg.FleeRadius then
		if t >= brain.Until or not brain.Machine:is("Flee") then
			local root = Guard.root(player) :: BasePart
			flee(brain, spawn, position, root.Position)
		end
		return
	end

	if brain.Machine:is("Flee") then
		if t >= brain.Until then
			brain.Machine:transition("Idle")
		end
		return
	end
	wander(brain, spawn, position, t)
end

local function brainFor(id: string): Brain
	local brain = brains[id]
	if not brain then
		brain = { Id = id, Machine = nil :: any, Until = os.clock() + roll(Cfg.IdleTime), NextThink = 0, NoticeUntil = 0, Target = nil }
		brain.Machine = StateMachine.new("WildAI", STATES :: any, "Idle", brain)
		brains[id] = brain
	end
	return brain
end

local function step()
	local t = os.clock()
	local all = SpawnService.all()
	for id, brain in brains do
		if not all[id] then
			brain.Machine:destroy()
			brains[id] = nil
		end
	end
	for id, spawn in all do
		local brain = brainFor(id)
		if spawn.State ~= "Available" then
			-- Em luta/domando: a IA espera. Ao ser liberada, começa calma.
			if not brain.Machine:is("Idle") then
				brain.Machine:transition("Idle")
			end
			brain.Until = t + roll(Cfg.IdleTime)
			continue
		end
		if t >= brain.NextThink then
			local ok, err = pcall(think, brain, spawn, t)
			if not ok then
				log:warn(`think falhou ({spawn.Species}): {err}`)
				brain.NextThink = t + 1
			end
		end
	end
end

function WildAIService.Start()
	-- Depois de uma luta (inclusive fuga por distância) e ao chegar num bioma, ninguém embosca de cara.
	Events.BattleEnded:Connect(function(player)
		grace[player] = os.clock() + Cfg.AggroGrace
	end)
	-- Domesticação acabou (sucesso, falha ou desistência): a mesma trégua, inclusive do bicho que escapou.
	Events.CaptureEnded:Connect(function(player)
		grace[player] = os.clock() + Cfg.AggroGrace
	end)
	local function watch(player: Player)
		player:GetAttributeChangedSignal("PortalTravel"):Connect(function()
			if not player:GetAttribute("PortalTravel") then
				grace[player] = os.clock() + Cfg.AggroGrace
			end
		end)
	end
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(function(player)
		grace[player] = nil
		for _, brain in brains do
			if brain.Target == player then
				brain.Target = nil
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(Cfg.Tick)
			step()
		end
	end)
end

return WildAIService
