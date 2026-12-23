--!strict
-- Domar com comida (GDD §4). Fluxo: Domar (monstro atordoado) -> escolher comida (CaptureFeed) ->
-- minigame de alimentar. Gosto da espécie pela comida muda a janela e as rodadas; qualidade só ajuda.
-- O gosto é revelado (reação + bestiário). A comida só é gasta se domar; falhou = monstro foge.
-- O indicador é determinístico: posição = onda triangular(tempo do servidor). O cliente só envia
-- "apertei" com o ID da sessão; o servidor avalia a posição na janela [agora - tolerância, agora],
-- com tolerância limitada pelo ping. Nunca aceita booleano de sucesso do cliente.
-- Estados da sessão (ARCHITECTURE.md §3), exclusivos por jogador:
--   (nenhum) --choose--> Choosing (tabela choosing) --feed--> Feeding (tabela sessions)
--   Choosing --cancel/timeout--> (nenhum, monstro liberado)
--   Feeding --sucesso--> (nenhum, monstro capturado) | --falha/cancel/timeout/leash--> (nenhum, liberado)
-- choose exige nenhum dos dois; feed tira de choosing antes de abrir sessions.

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Formulas = require(Shared.Util.Formulas)
local Log = require(Shared.Util.Log)
local Remote = require(script.Parent.Parent.Lib.Remote)
local Guard = require(script.Parent.Parent.Lib.Guard)
local Events = require(script.Parent.Parent.Lib.Events)
local DataService = require(script.Parent.DataService)
local SyncService = require(script.Parent.SyncService)
local SpawnService = require(script.Parent.SpawnService)
local InventoryService = require(script.Parent.InventoryService)
local TeamService = require(script.Parent.TeamService)
local TalentService = require(script.Parent.TalentService)
local EconomyService = require(script.Parent.EconomyService)

local log = Log.new("CaptureService")
local Cfg = Config.Capture

type Session = {
	Id: string,
	SpawnId: string,
	Species: string,
	Variant: string?,
	Level: number,
	Stars: number,
	Size: string,
	Rarity: string,
	FoodId: string,
	Taste: string,
	HitsNeeded: number,
	Hits: number,
	Failures: number,
	MaxFailures: number,
	Start: number,
	Deadline: number,
	Period: number,
	ZoneCenter: number,
	ZoneWidth: number,
	LastAttempt: number,
}

local CaptureService = {}

local sessions: { [Player]: Session } = {}
local choosing: { [Player]: { SpawnId: string, Deadline: number } } = {}
local rng = Random.new()
local counter = 0

local function now(): number
	return workspace:GetServerTimeNow()
end

local function newZone(width: number, previous: number?): number
	local lo = width / 2 + Cfg.ZoneMargin
	local hi = 1 - width / 2 - Cfg.ZoneMargin
	for _ = 1, 8 do
		local c = rng:NextNumber(lo, hi)
		if not previous or math.abs(c - previous) >= 0.25 then
			return c
		end
	end
	return rng:NextNumber(lo, hi)
end

local function distanceTo(player: Player, spawnId: string): number?
	local root = Guard.root(player)
	local spawn = SpawnService.get(spawnId)
	if not root or not spawn then
		return nil
	end
	return (root.Position - spawn.Model:GetPivot().Position).Magnitude
end

local function publicState(s: Session)
	return {
		SessionId = s.Id,
		Hits = s.Hits,
		HitsNeeded = s.HitsNeeded,
		Failures = s.Failures,
		MaxFailures = s.MaxFailures,
		ZoneCenter = s.ZoneCenter,
		ZoneWidth = s.ZoneWidth,
	}
end

-- Encerra sem sucesso: libera a reserva (a criatura continua no mundo).
local function finish(player: Player, reason: string, silent: boolean?)
	local s = sessions[player]
	if not s then
		return
	end
	sessions[player] = nil
	SpawnService.release(s.SpawnId)
	Events.CaptureEnded:Fire(player, s.SpawnId, reason)
	if not silent then
		Remote.fire("CaptureEnded", player, { SessionId = s.Id, Result = reason, Species = s.Species })
	end
	if reason == "Fail" then
		local spawn = SpawnService.get(s.SpawnId)
		if spawn then
			SyncService.fxAll("CreatureEscaped", { SpawnId = s.SpawnId })
		end
	end
end

local function succeed(player: Player, s: Session)
	if not EconomyService.takeFood(player, s.FoodId) then
		finish(player, "NoFood")
		return
	end
	local id, isNew = InventoryService.grant(player, s.Species, s.Variant, s.Size, s.Level, s.Stars)
	if not id then
		EconomyService.grantFood(player, s.FoodId, 1) -- devolve
		finish(player, "InventoryFull")
		return
	end
	local data = DataService.get(player)
	if data then
		data.Stats.Fed = (data.Stats.Fed or 0) + 1
	end
	InventoryService.autoEquip(player, id) -- vaga no time: já entra
	sessions[player] = nil
	local position = SpawnService.markCaptured(s.SpawnId, "Tamed")
	Events.CaptureEnded:Fire(player, s.SpawnId, "Success")
	require(script.Parent.SpellBookService).rollShard(player, Formulas.elementOf({ Species = s.Species, Element = s.Variant }), false, position, s.Rarity)
	Remote.fire("CaptureEnded", player, {
		SessionId = s.Id,
		Result = "Success",
		Species = s.Species,
		Variant = s.Variant,
		Level = s.Level,
		Stars = s.Stars,
		Size = s.Size,
		Rarity = s.Rarity,
		CreatureId = id,
		IsNew = isNew,
		FoodId = s.FoodId,
	})
	SyncService.fxAll("CaptureSuccess", {
		UserId = player.UserId, SpawnId = s.SpawnId, Position = position, Rarity = s.Rarity, Species = s.Species,
	})
	-- Vitória por domar: o time ganha XP (Config/Levels).
	local xp = math.round(Config.Levels.xpReward(s.Rarity, s.Level) * Config.Levels.TameXpShare)
	TeamService.grantXp(player, xp)
	TalentService.grantXp(player, xp * Config.Levels.Tamer.XpShare)
	local rarityDef = Config.Rarities[s.Rarity]
	local variant = Config.Capture.AnnounceVariants and s.Variant ~= nil
	if (rarityDef and rarityDef.Index >= Config.Capture.AnnounceMinRarity) or variant then
		-- Anúncio para o servidor todo: aviso + raio de luz no local da captura (só visual).
		SyncService.fxAll("RareCatch", {
			UserId = player.UserId,
			Name = player.DisplayName,
			Species = s.Species,
			Rarity = s.Rarity,
			Variant = s.Variant,
			Position = position,
		})
	end
	log:info(`{player.UserId} capturou {s.Species} ({s.Variant or "-"}/{s.Size})`)
end

local function validTarget(player: Player, spawnId: string): any?
	local spawn = SpawnService.get(spawnId)
	if not spawn then
		return nil
	end
	if spawn.State ~= "Reserved" or spawn.ReservedBy ~= player then
		SyncService.notify(player, "n.taken", nil, "error")
		return nil
	end
	local dist = distanceTo(player, spawnId)
	local extent = spawn.Model:GetExtentsSize().Magnitude / 2
	if not dist or dist > Cfg.MaxStartDistance + extent then
		return nil
	end
	return spawn
end

-- Gosto revelado: anota no bestiário (cria a entrada se ainda não existe).
local function learnTaste(data: any, species: string, foodType: string, taste: string)
	local entry = data.Bestiary[species]
	if type(entry) ~= "table" then
		entry = { Count = 0, Variants = {} }
		data.Bestiary[species] = entry
	end
	if type(entry.Tastes) ~= "table" then
		entry.Tastes = {}
	end
	entry.Tastes[foodType] = taste
end

-- Chamado pelo CombatService quando o jogador escolhe Domar com o monstro atordoado.
-- Abre o seletor de comida. Retorna true se abriu (o monstro continua reservado).
function CaptureService.choose(player: Player, spawnId: string): boolean
	local data = DataService.get(player)
	if not data or sessions[player] or choosing[player] then
		return false
	end
	local spawn = validTarget(player, spawnId)
	if not spawn then
		return false
	end
	if InventoryService.isFull(data) then
		SyncService.notify(player, "n.inventoryFull", nil, "error")
		return false
	end
	if next(data.Food) == nil then
		SyncService.notify(player, "n.noFood", nil, "error")
		return false
	end
	local deadline = now() + Cfg.ChooseTimeout
	choosing[player] = { SpawnId = spawnId, Deadline = deadline }
	Remote.fire("CaptureChooseFood", player, {
		SpawnId = spawnId,
		Species = spawn.Species,
		Rarity = spawn.Rarity,
		Variant = spawn.Variant,
		Level = spawn.Level,
		Stars = spawn.Stars,
		Size = spawn.Size,
		Deadline = deadline,
	})
	return true
end

local function start(player: Player, spawnId: string, foodId: string): boolean
	local data = DataService.get(player)
	if not data or sessions[player] then
		return false
	end
	local spawn = validTarget(player, spawnId)
	local item = Config.Food.ById[foodId]
	if not spawn or not item or (data.Food[foodId] or 0) <= 0 then
		return false
	end
	local boss = spawn.Species == "Runebark"
	if boss and foodId ~= Config.Runebark.Fruit then return false end
	local rarity = Config.Rarities[spawn.Rarity]
	local window, rounds, taste = Formulas.feedModifiers(spawn.Species, foodId)
	learnTaste(data, spawn.Species, item.Type, taste)
	SyncService.push(player)
	SyncService.fxAll("FoodReaction", { UserId = player.UserId, SpawnId = spawnId, FoodId = foodId, Taste = taste })

	counter += 1
	local t = now()
	local zoneWidth = if boss then .095 else math.min(Cfg.MaxZoneWidth, rarity.ZoneWidth * window)
	local session: Session = {
		Id = `{player.UserId}-{counter}`,
		SpawnId = spawnId,
		Species = spawn.Species,
		Variant = spawn.Variant,
		Level = spawn.Level,
		Stars = spawn.Stars or 1,
		Size = spawn.Size,
		Rarity = spawn.Rarity,
		FoodId = foodId,
		Taste = taste,
		HitsNeeded = if boss then Config.Runebark.Hits else math.max(2, (Cfg.FeedRounds[spawn.Rarity] or 3) + rounds),
		Hits = 0,
		Failures = 0,
		MaxFailures = if boss then 2 else rarity.MaxFailures + (if taste == "Love" then 1 else 0),
		Start = t + 1.2, -- respiro para a reação do monstro antes do indicador andar
		Deadline = t + Cfg.SessionTimeout,
		Period = rarity.IndicatorPeriod,
		ZoneCenter = newZone(zoneWidth, nil),
		ZoneWidth = zoneWidth,
		LastAttempt = 0,
	}
	sessions[player] = session

	local payload = publicState(session)
	payload.Species = session.Species
	payload.Variant = session.Variant
	payload.Level = session.Level
	payload.Stars = session.Stars
	payload.Size = session.Size
	payload.Rarity = session.Rarity
	payload.SpawnId = spawnId
	payload.Start = session.Start
	payload.Deadline = session.Deadline
	payload.Period = session.Period
	payload.FoodId = foodId
	payload.Taste = taste
	Remote.fire("CaptureStarted", player, payload)
	return true
end

local function feed(player: Player, rawFood: unknown)
	local c = choosing[player]
	local foodId = Guard.string(rawFood, 16)
	if not c or not foodId then
		return
	end
	choosing[player] = nil
	if not start(player, c.SpawnId, foodId) then
		SpawnService.release(c.SpawnId)
		Events.CaptureEnded:Fire(player, c.SpawnId, "Cancelled")
		Remote.fire("CaptureEnded", player, { SessionId = "", Result = "Cancelled" })
	end
end

local function cancelChoose(player: Player, silent: boolean?)
	local c = choosing[player]
	if not c then
		return
	end
	choosing[player] = nil
	SpawnService.release(c.SpawnId)
	Events.CaptureEnded:Fire(player, c.SpawnId, "Cancelled")
	if not silent then
		Remote.fire("CaptureEnded", player, { SessionId = "", Result = "Cancelled" })
	end
end

function CaptureService.isCapturing(player: Player): boolean
	return sessions[player] ~= nil or choosing[player] ~= nil
end

local function attempt(player: Player, rawId: unknown)
	local s = sessions[player]
	local id = Guard.string(rawId, 40)
	if not s or id ~= s.Id then
		return
	end
	local t = now()
	if t - s.LastAttempt < Cfg.AttemptCooldown or t < s.Start then
		return
	end
	s.LastAttempt = t

	local dist = distanceTo(player, s.SpawnId)
	if not dist or dist > Cfg.LeashDistance then
		finish(player, "Leash")
		return
	end

	local tolerance = Cfg.BaseLatencyTolerance + math.clamp(player:GetNetworkPing(), 0, Cfg.MaxLatencyTolerance)
	local best = math.huge
	local step = 1 / 120
	local dt = 0
	while dt <= tolerance do
		local pos = Formulas.indicator(t - dt, s.Start, s.Period)
		best = math.min(best, math.abs(pos - s.ZoneCenter))
		dt += step
	end
	local hit = best <= s.ZoneWidth / 2

	if hit then
		s.Hits += 1
		if s.Hits >= s.HitsNeeded then
			succeed(player, s)
			return
		end
		s.ZoneCenter = newZone(s.ZoneWidth, s.ZoneCenter)
		local update = publicState(s)
		update.Result = "Hit"
		update.Perfect = best <= s.ZoneWidth * 0.18
		Remote.fire("CaptureUpdate", player, update)
	else
		s.Failures += 1
		if s.Failures >= s.MaxFailures then
			finish(player, "Fail")
			return
		end
		local update = publicState(s)
		update.Result = "Miss"
		Remote.fire("CaptureUpdate", player, update)
	end
end

function CaptureService.Start()
	Remote.on("CaptureAttempt", { capacity = 8, refill = 6 }, attempt)
	Remote.on("CaptureFeed", { capacity = 3, refill = 1 }, feed)
	Remote.on("CaptureCancel", { capacity = 3, refill = 1 }, function(player, rawId)
		if choosing[player] then
			cancelChoose(player)
			return
		end
		local s = sessions[player]
		if s and Guard.string(rawId, 40) == s.Id then
			finish(player, "Cancelled")
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		cancelChoose(player, true)
		finish(player, "Cancelled", true)
	end)

	-- Vigia tempo limite, distância e morte.
	task.spawn(function()
		while true do
			task.wait(0.25)
			local t = now()
			for player, c in choosing do
				if t > c.Deadline or not distanceTo(player, c.SpawnId) then
					cancelChoose(player)
				end
			end
			for player, s in sessions do
				if t > s.Deadline then
					finish(player, "Timeout")
				else
					local dist = distanceTo(player, s.SpawnId)
					if not dist then
						finish(player, "Cancelled")
					elseif dist > Cfg.LeashDistance then
						finish(player, "Leash")
					end
				end
			end
		end
	end)
end

return CaptureService
