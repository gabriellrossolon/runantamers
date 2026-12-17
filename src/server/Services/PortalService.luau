--!strict
-- Portais (GDD §3): modelos "Portal_<WorldId>" no mapa (World.Hub.Portals e o de volta no
-- acampamento de cada mundo) com uma peça "Gate". Entrar no véu = pedido de viagem; o servidor
-- confere se o mundo está aberto e a força do time, e leva o jogador até "Arrival_<WorldId>".
-- Destino em outro place (Config.Worlds[id].PlaceId): TeleportService com TeleportData {From, World};
-- o perfil é salvo e solto ao sair e o destino espera a trava (DataService).
-- Atributo do jogador "World" = mundo deste servidor. Efeito de viagem é do cliente.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local TeleportService = game:GetService("TeleportService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Formulas = require(Shared.Util.Formulas)
local DataService = require(script.Parent.DataService)
local SyncService = require(script.Parent.SyncService)
local CaptureService = require(script.Parent.CaptureService)

local Remote = require(script.Parent.Parent.Lib.Remote)
local PortalService = {}

local busy: { [Player]: number } = {}
local lastNotice: { [Player]: number } = {}

local function arrivalFor(id: string): BasePart?
	return workspace.World:FindFirstChild("Arrival_" .. id, true) :: BasePart?
end

local function notice(player: Player, key: string, args: any?)
	local t = os.clock()
	if t - (lastNotice[player] or 0) > 2.5 then
		lastNotice[player] = t
		SyncService.notify(player, key, args, "error")
		SyncService.fx(player, "PortalDenied")
	end
end

type Trip = {
	Pull: Tween, Token: number, Root: BasePart, Character: Model, World: string,
	Arrival: BasePart?, PlaceId: number?, Covered: boolean, Loaded: boolean, Sent: boolean,
}
local pending: {[Player]: Trip} = {}
local serial = 0

local function release(player: Player, trip: Trip, failed: boolean)
	if pending[player] ~= trip then return end
	pending[player] = nil
	trip.Pull:Cancel()
	if trip.Root.Parent then
		trip.Root.AssemblyLinearVelocity = Vector3.zero
		trip.Root.AssemblyAngularVelocity = Vector3.zero
		trip.Root.Anchored = false
	end
	if failed and player.Parent then
		SyncService.fx(player, "PortalCancel", { Token = trip.Token })
		SyncService.notify(player, "n.teleportFailed", nil, "error")
	end
end

local function commit(player: Player, trip: Trip)
	if pending[player] ~= trip or trip.Sent or not trip.Covered or not trip.Loaded then return end
	local hum = trip.Character:FindFirstChildOfClass("Humanoid")
	if player.Character ~= trip.Character or not trip.Root.Parent or not hum or hum.Health <= 0
		or CaptureService.isCapturing(player) or player:GetAttribute("BattleTarget") ~= nil then
		release(player, trip, true)
		return
	end
	trip.Sent = true
	trip.Pull:Cancel()
	local arrival = trip.Arrival
	if arrival and arrival.Parent then
		-- Os marcadores já ficam na altura da raiz do avatar.
		trip.Character:PivotTo(arrival.CFrame)
		player:SetAttribute("World", trip.World)
		release(player, trip, false)
		SyncService.fx(player, "PortalArrived", { Token = trip.Token, Target = arrival.CFrame })
	elseif trip.PlaceId then
		local options = Instance.new("TeleportOptions")
		options:SetTeleportData({ From = Config.Worlds.current(), World = trip.World })
		local ok = pcall(function()
			TeleportService:TeleportAsync(trip.PlaceId :: number, { player }, options)
		end)
		if not ok then release(player, trip, true) end
	else
		release(player, trip, true)
	end
end

function PortalService.travel(player: Player, id: string, gate: BasePart)
	local data = DataService.get(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not data or not root or player:GetAttribute("World") == id then
		return
	end
	if pending[player] or os.clock() - (busy[player] or 0) < 2 then
		return
	end
	if id ~= "Hub" then
		local def = Config.Worlds[id]
		if not def then
			return
		end
		if not def.Open then
			notice(player, "n.worldSoon", { world = id })
			return
		end
		if Formulas.teamStrength(data) < def.Required then
			notice(player, "n.worldLocked", { n = def.Required })
			return
		end
	end
	if CaptureService.isCapturing(player) or player:GetAttribute("BattleTarget") ~= nil then
		return
	end
	local def = Config.Worlds[id]
	local arrival = arrivalFor(id)
	local remoteId = if not arrival and def then def.PlaceId else nil
	if not arrival and (not remoteId or remoteId == game.PlaceId) then return end
	if remoteId and RunService:IsStudio() then
		notice(player, "n.teleportStudio")
		return
	end
	if not character or root.Anchored then return end
	-- Acelera até o plano do véu, mantendo os pés no degrau.
	local normal = gate.CFrame.LookVector
	local depth = (gate.Position-root.Position):Dot(normal)
	local pull = TweenService:Create(root, TweenInfo.new(.42, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		CFrame = root.CFrame + normal*math.clamp(depth, -4, 4),
	})
	serial += 1
	local trip: Trip = {
		Pull = pull, Token = serial, Root = root, Character = character, World = id, Arrival = arrival,
		PlaceId = remoteId, Covered = false, Loaded = not arrival, Sent = false,
	}
	pending[player] = trip
	busy[player] = os.clock()
	root.Anchored = true
	pull:Play()
	task.delay(if remoteId then 18 else 7, function() release(player, trip, true) end)
	SyncService.fx(player, "PortalWarp", { Token = serial, World = id, Remote = remoteId ~= nil })
	if arrival then
		task.spawn(function()
			pcall(function() player:RequestStreamAroundAsync(arrival.Position, 3) end)
			trip.Loaded = true
			commit(player, trip)
		end)
	end
end

local function hook(model: Instance)
	if not model:IsA("Model") or string.sub(model.Name, 1, 7) ~= "Portal_" then
		return
	end
	local gate = model:FindFirstChild("Gate") :: BasePart?
	local id = string.sub(model.Name, 8)
	if not gate then
		return
	end
	gate.Touched:Connect(function(hit)
		local character = hit:FindFirstAncestorOfClass("Model")
		local player = character and Players:GetPlayerFromCharacter(character)
		if player then
			PortalService.travel(player, id, gate)
		end
	end)
end

function PortalService.Start()
	Remote.on("PortalCovered", { capacity = 4, refill = 2 }, function(player, token)
		local trip = pending[player]
		if trip and token == trip.Token then
			trip.Covered = true
			commit(player, trip)
		end
	end)
	TeleportService.TeleportInitFailed:Connect(function(player, _, _, placeId)
		local trip = pending[player]
		if trip and trip.PlaceId == placeId then release(player, trip, true) end
	end)
	for _, d in workspace:WaitForChild("World"):GetDescendants() do
		hook(d)
	end
	local here = Config.Worlds.current()
	local function setup(player: Player)
		player:SetAttribute("World", here)
		player.CharacterRemoving:Connect(function()
			local trip = pending[player]
			if trip then release(player, trip, true) end
		end)
		player.CharacterAdded:Connect(function()
			player:SetAttribute("World", here) -- renasce no SpawnLocation deste place
		end)
	end
	Players.PlayerAdded:Connect(setup)
	for _, player in Players:GetPlayers() do
		setup(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		pending[player] = nil
		busy[player] = nil
		lastNotice[player] = nil
	end)
end

return PortalService
