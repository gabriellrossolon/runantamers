--!strict
-- Fusão / Ascensão (GDD §13, MVP.md §11, Config/Stars).
-- Pedido: Fuse(principal, auxiliar1, auxiliar2). O servidor valida tudo e decide:
--   * as três são do jogador, diferentes, da mesma espécie e com as mesmas estrelas (< 5★);
--   * auxiliares não podem ser a criatura protegida (a inicial);
--   * fora de luta/captura/desmaio, perto do altar do Santuário da Fusão, com cooldown;
-- Resultado (atômico, sem yields): as auxiliares somem, a principal ganha +1★ e cura toda.
-- A principal guarda tamanho, variante, nível e XP. Auxiliares que estavam no time saem dele.
-- Fx "Fusion" para todos (o ritual no santuário é visto por quem estiver perto).

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Log = require(Shared.Util.Log)
local Remote = require(script.Parent.Parent.Lib.Remote)
local Guard = require(script.Parent.Parent.Lib.Guard)
local DataService = require(script.Parent.DataService)
local SyncService = require(script.Parent.SyncService)
local FollowerService = require(script.Parent.FollowerService)
local TeamService = require(script.Parent.TeamService)

local log = Log.new("FusionService")
local Cfg = Config.Stars

local FusionService = {}

local lastFusion: { [Player]: number } = {}

-- Centro do altar (Workspace.World.Hub.FusionSanctum.Altar), montado no Studio.
function FusionService.altar(): BasePart?
	local world = workspace:FindFirstChild("World")
	local hub = world and world:FindFirstChild("Hub")
	local sanctum = hub and hub:FindFirstChild("FusionSanctum")
	local altar = sanctum and sanctum:FindFirstChild("Altar", true)
	return if altar and altar:IsA("BasePart") then altar else nil
end

local function nearAltar(player: Player): boolean
	local altar = FusionService.altar()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not altar or not root then
		return false
	end
	return ((root.Position - altar.Position) * Vector3.new(1, 0, 1)).Magnitude <= Cfg.FusionRange
end

local function busy(player: Player): boolean
	if player:GetAttribute("BattleTarget") ~= nil or player:GetAttribute("TamerDown") then
		return true
	end
	local CaptureService = require(script.Parent.CaptureService) :: any
	return CaptureService.isCapturing(player)
end

-- Valida sem mexer em nada. Retorna a chave do erro (para avisar o jogador) ou nil.
function FusionService.check(data: any, mainId: string, auxA: string, auxB: string): string?
	if mainId == auxA or mainId == auxB or auxA == auxB then
		return "fuse.err.same"
	end
	local main, a, b = data.Creatures[mainId], data.Creatures[auxA], data.Creatures[auxB]
	if not main or not a or not b then
		return "fuse.err.missing"
	end
	if a.Species ~= main.Species or b.Species ~= main.Species then
		return "fuse.err.species"
	end
	local stars = Cfg.clamp(main.Stars)
	if Cfg.clamp(a.Stars) ~= stars or Cfg.clamp(b.Stars) ~= stars then
		return "fuse.err.stars"
	end
	if stars >= Cfg.Max then
		return "fuse.err.max"
	end
	if a.Protected or b.Protected then
		return "fuse.err.protected"
	end
	if a.Favorite or b.Favorite then
		return "fuse.err.favorite" -- favorito não é consumido na fusão
	end
	return nil
end

local function fuse(player: Player, rawMain: unknown, rawA: unknown, rawB: unknown)
	local mainId, auxA, auxB = Guard.creatureId(rawMain), Guard.creatureId(rawA), Guard.creatureId(rawB)
	local data = DataService.get(player)
	if not mainId or not auxA or not auxB or not data then
		return
	end
	local now = os.clock()
	if now - (lastFusion[player] or -math.huge) < Cfg.FusionCooldown then
		return
	end
	if busy(player) then
		SyncService.notify(player, "fuse.err.busy", nil, "error")
		return
	end
	if not nearAltar(player) then
		SyncService.notify(player, "fuse.err.far", nil, "error")
		return
	end
	local err = FusionService.check(data, mainId, auxA, auxB)
	if err then
		SyncService.notify(player, err, nil, "error")
		return
	end

	-- Daqui até o push não há yield: a operação é atômica no perfil.
	lastFusion[player] = now
	local main = data.Creatures[mainId]
	local consumed = {}
	for _, id in { auxA, auxB } do
		local rec = data.Creatures[id]
		table.insert(consumed, { Element = rec.Element, Size = rec.Size, Stage = rec.Stage })
		data.Creatures[id] = nil
		local slot = table.find(data.Equipped, id)
		if slot then
			table.remove(data.Equipped, slot)
		end
	end
	local before = Cfg.clamp(main.Stars)
	main.Stars = before + 1
	data.Stats.Fusions = (data.Stats.Fusions or 0) + 1

	FollowerService.refresh(player)
	FollowerService.setStars(player, mainId, main.Stars)
	if table.find(data.Equipped, mainId) then
		TeamService.heal(player, mainId, 1)
	end
	TeamService.refresh(player)
	SyncService.push(player)
	local altar = FusionService.altar()
	SyncService.fxAll("Fusion", {
		UserId = player.UserId,
		CreatureId = mainId,
		Species = main.Species,
		Element = main.Element,
		Size = main.Size,
		Stage = main.Stage,
		Level = main.Level,
		From = before,
		Stars = main.Stars,
		Consumed = consumed,
		Altar = if altar then altar.Position else nil,
	})
	log:info(`{player.UserId} fundiu {main.Species} {before}★ → {main.Stars}★`)
end

function FusionService.Start()
	Remote.on("Fuse", { capacity = 2, refill = 0.5 }, fuse)
	game:GetService("Players").PlayerRemoving:Connect(function(player)
		lastFusion[player] = nil
	end)
end

return FusionService
