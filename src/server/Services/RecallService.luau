--!strict
-- Retorno à cidade (dono, 22/12/2026: "como o retorno do LoL"). Config.Recall.
-- O jogador pede (Remote "Recall", true); o servidor confere e marca no Player, para todos os clientes
-- desenharem: RecallState = "Channel" | "Ascend" | "Arrive" e RecallAt = hora do servidor
-- (workspace:GetServerTimeNow()) em que a fase começa.
--   Channel: Config.Recall.Channel s parado. Andar, tomar dano, entrar em luta/captura, montar, desmaiar,
--            viajar ou trocar de personagem cancela (estado some; o cliente mostra o aviso).
--   Ascend:  o corpo vira essência e sobe; a viagem do PortalService cobre a tela e leva até o
--            "RecallPoint" da praça (ou Arrival_Hub).
--   Arrive:  a essência desce e o corpo se refaz (RecallAt já conta o LandDelay); some sozinho depois.
-- Só a cidade fica de fora (já está lá). Nada de economia: é só deslocamento.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Remote = require(script.Parent.Parent.Lib.Remote)
local PortalService = require(script.Parent.PortalService)
local MountService = require(script.Parent.MountService)
local CaptureService = require(script.Parent.CaptureService)

local Cfg = Config.Recall
local RecallService = {}

type Channel = { Token: number, Character: Model, Root: BasePart, Origin: Vector3, Hp: number, Ends: number }
local channels: { [Player]: Channel } = {}
local lastAsk: { [Player]: number } = {}
local serial = 0

local function setState(player: Player, state: string?, delay: number?)
	player:SetAttribute("RecallState", state)
	player:SetAttribute("RecallAt", if state then workspace:GetServerTimeNow() + (delay or 0) else nil)
end

local function blocked(player: Player): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return not humanoid or humanoid.Health <= 0
		or player:GetAttribute("World") == "Hub"
		or player:GetAttribute("BattleTarget") ~= nil
		or player:GetAttribute("TamerDown") == true
		or player:GetAttribute("PortalTravel") == true
		or CaptureService.isCapturing(player)
end

function RecallService.cancel(player: Player)
	if channels[player] then
		channels[player] = nil
		setState(player, nil)
	end
end

local function finish(player: Player, token: number)
	local c = channels[player]
	if not c or c.Token ~= token then return end
	channels[player] = nil
	if blocked(player) or player.Character ~= c.Character then
		setState(player, nil)
		return
	end
	setState(player, "Ascend")
	local ok = PortalService.recall(player, function(arrived: boolean)
		if player:GetAttribute("RecallState") ~= "Ascend" then return end
		if not arrived then
			setState(player, nil)
			return
		end
		setState(player, "Arrive", Cfg.LandDelay)
		local stamp = player:GetAttribute("RecallAt")
		task.delay(Cfg.LandDelay + Cfg.Materialize + 0.5, function()
			if player:GetAttribute("RecallAt") == stamp then setState(player, nil) end
		end)
	end)
	if not ok then setState(player, nil) end
end

local function request(player: Player, want: unknown)
	if type(want) ~= "boolean" then return end
	if not want then
		RecallService.cancel(player)
		return
	end
	local now = os.clock()
	if channels[player] or player:GetAttribute("RecallState") ~= nil
		or now - (lastAsk[player] or -math.huge) < Cfg.Cooldown or blocked(player) then
		return
	end
	lastAsk[player] = now
	local character = player.Character :: Model
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then return end
	MountService.dismount(player)
	serial += 1
	local c: Channel = {
		Token = serial, Character = character, Root = root, Origin = root.Position,
		Hp = tonumber(player:GetAttribute("TamerHp")) or 0, Ends = now + Cfg.Channel,
	}
	channels[player] = c
	setState(player, "Channel")
	task.delay(Cfg.Channel, finish, player, c.Token)
end

local function watch(player: Player)
	for _, name in { "BattleTarget", "TamerDown", "PortalTravel", "Mounted", "World" } do
		player:GetAttributeChangedSignal(name):Connect(function()
			if channels[player] and (blocked(player) or player:GetAttribute("Mounted")) then
				RecallService.cancel(player)
			end
		end)
	end
	-- Tomou dano: cancela (a vida só cai por golpe).
	player:GetAttributeChangedSignal("TamerHp"):Connect(function()
		local c = channels[player]
		local hp = tonumber(player:GetAttribute("TamerHp")) or 0
		if c then
			if hp < c.Hp then RecallService.cancel(player) else c.Hp = hp end
		end
	end)
	player.CharacterRemoving:Connect(function()
		RecallService.cancel(player)
		if player:GetAttribute("RecallState") ~= nil and not player:GetAttribute("PortalTravel") then
			setState(player, nil)
		end
	end)
end

function RecallService.Start()
	Remote.on("Recall", { capacity = 4, refill = 2 }, request)
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		channels[player] = nil
		lastAsk[player] = nil
	end)
	-- Andou (o personagem é do cliente; a posição chega aqui com atraso, por isso a folga) ou começou a domar.
	RunService.Heartbeat:Connect(function()
		for player, c in channels do
			local flat = (c.Root.Position - c.Origin) * Vector3.new(1, 0, 1)
			if not c.Root.Parent or flat.Magnitude > Cfg.MoveTolerance or CaptureService.isCapturing(player) then
				RecallService.cancel(player)
			end
		end
	end)
end

return RecallService
