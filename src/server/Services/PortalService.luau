--!strict
-- Portais (GDD §3): modelos "Portal_<WorldId>" no mapa (World.Hub.Portals e o de volta no
-- acampamento de cada mundo) com uma peça "Gate". Entrar no véu = pedido de viagem; o servidor
-- confere se o mundo está aberto e a força do time, e leva o jogador até "Arrival_<WorldId>".
-- Destino em outro place (Config.Worlds[id].PlaceId): TeleportService com TeleportData {From, World};
-- o perfil é salvo e solto ao sair e o destino espera a trava (DataService).
-- Atributo do jogador "World" = mundo deste servidor. Efeito de viagem é do cliente.
-- O personagem é do cliente (física e posição): o servidor nunca o ancora nem o puxa, porque a posição
-- que o servidor tem chega atrasada e o boneco voltava para trás. O cliente congela e anda até o véu;
-- o servidor só move o personagem com a tela coberta (PivotTo no destino ou de volta na falha).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Scene = require(Shared.Util.PortalScene)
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
	Token: number, Root: BasePart, Character: Model, World: string,
	Arrival: BasePart?, PlaceId: number?, Covered: boolean, Loaded: boolean, Sent: boolean,
	Origin: CFrame, Previous: string, Focus: boolean,
	Recall: boolean?, OnDone: ((boolean) -> ())?, -- retorno à cidade (RecallService)
}
local pending: {[Player]: Trip} = {}
local serial = 0

local function release(player: Player, trip: Trip, failed: boolean)
	if pending[player] ~= trip then return end
	pending[player] = nil
	if trip.Focus and trip.Arrival then
		pcall(function() player:RemoveReplicationFocus(trip.Arrival :: BasePart) end)
	end
	player:SetAttribute("PortalTravel", nil)
	if failed and player.Character == trip.Character and trip.Root.Parent then
		trip.Character:PivotTo(trip.Origin)
		player:SetAttribute("World", trip.Previous)
	end
	if failed and player.Parent then
		SyncService.fx(player, "PortalCancel", { Token = trip.Token })
		SyncService.notify(player, "n.teleportFailed", nil, "error")
	end
	local done = trip.OnDone
	trip.OnDone = nil
	if done then task.spawn(done, not failed) end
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
	local arrival = trip.Arrival
	if arrival and arrival.Parent then
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { trip.Character, arrival }
		params.RespectCanCollide = true
		local ground = workspace:Raycast(arrival.Position, -Vector3.yAxis * 12, params)
		if not ground then release(player, trip, true) return end
		local leg = trip.Character:FindFirstChild("Left Leg")
		local height = trip.Root.Size.Y / 2 + hum.HipHeight
		if hum.RigType == Enum.HumanoidRigType.R6 and leg and leg:IsA("BasePart") then height += leg.Size.Y end
		local target = CFrame.new(ground.Position + Vector3.yAxis * (height + 0.06)) * arrival.CFrame.Rotation
		trip.Character:PivotTo(target)
		player:SetAttribute("World", trip.World)
		SyncService.fx(player, "PortalArrived", { Token = trip.Token, Target = target, Ground = ground.Position, Recall = trip.Recall })
		local done = trip.OnDone
		trip.OnDone = nil
		if done then task.spawn(done, true) end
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

-- Leva o jogador de volta à cidade (desmaio do Domador). Cancela uma viagem em curso.
-- No mesmo place: direto ao Arrival_Hub. Em outro place (mundo publicado): teletransporte ao Hub.
function PortalService.sendHome(player: Player)
	local trip = pending[player]
	if trip then
		release(player, trip, false)
		SyncService.fx(player, "PortalCancel", { Token = trip.Token })
	end
	local arrival = arrivalFor("Hub")
	local character = player.Character
	if arrival and character then
		pcall(function()
			player:RequestStreamAroundAsync(arrival.Position, 2)
		end)
		if character.Parent then
			character:PivotTo(arrival.CFrame)
			local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				root.AssemblyLinearVelocity = Vector3.zero
			end
		end
		player:SetAttribute("World", "Hub")
		return
	end
	local hub = Config.Worlds.Hub
	if hub and hub.PlaceId and hub.PlaceId ~= game.PlaceId and not RunService:IsStudio() then
		local options = Instance.new("TeleportOptions")
		options:SetTeleportData({ From = Config.Worlds.current(), World = "Hub" })
		pcall(function()
			TeleportService:TeleportAsync(hub.PlaceId :: number, { player }, options)
		end)
	end
end

local begin: (Player, Model, BasePart, string, BasePart?, number?, CFrame, CFrame?, ((boolean) -> ())?) -> ()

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
		local power = Formulas.teamPower(data)
		if power < def.Required then
			notice(player, "n.worldLocked", { n = def.Required, have = power })
			return
		end
	end
	if CaptureService.isCapturing(player) or player:GetAttribute("BattleTarget") ~= nil or player:GetAttribute("TamerDown") then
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
	if not character then return end
	-- Se a viagem falhar, o jogador volta para fora do véu, do lado de onde veio.
	local normal = gate.CFrame.LookVector
	local depth = (gate.Position-root.Position):Dot(normal)
	local side = if depth < 0 then -1 else 1
	local retreat = normal * side * math.max(0, gate.Size.Z / 2 + 5 - math.abs(depth))
	begin(player, character, root, id, arrival, remoteId, character:GetPivot() - retreat, gate.CFrame, nil)
end

-- Início comum da viagem (portal ou retorno): reserva, carrega o destino e manda o cliente cobrir a tela.
begin = function(player: Player, character: Model, root: BasePart, id: string, arrival: BasePart?, remoteId: number?,
	origin: CFrame, gate: CFrame?, onDone: ((boolean) -> ())?)
	serial += 1
	local trip: Trip = {
		Token = serial, Root = root, Character = character, World = id, Arrival = arrival,
		PlaceId = remoteId, Covered = false, Loaded = not arrival, Sent = false,
		Origin = origin, Previous = player:GetAttribute("World") or "Hub", Focus = false,
		Recall = onDone ~= nil, OnDone = onDone,
	}
	pending[player] = trip
	player:SetAttribute("PortalTravel", true)
	busy[player] = os.clock()
	task.delay(Config.Portal.Timeout, function() release(player, trip, true) end)
	local expected = nil
	if arrival then
		expected = Scene.scan(arrival.Position)
		if workspace.StreamingEnabled then
			trip.Focus = pcall(function() player:AddReplicationFocus(arrival) end)
		end
	end
	SyncService.fx(player, "PortalWarp", {
		Token = trip.Token, World = id, Remote = remoteId ~= nil,
		Target = if arrival then arrival.CFrame else nil, Expected = expected, Gate = gate,
		Recall = trip.Recall,
	})
	if arrival then
		task.spawn(function()
			pcall(function() player:RequestStreamAroundAsync(arrival.Position, 3) end)
			trip.Loaded = true
			commit(player, trip)
		end)
	end
end

-- Retorno à cidade (RecallService): mesma viagem, sem véu. Destino = marcador "RecallPoint" da praça
-- (ou Arrival_Hub). onDone(true) quando o corpo já está na cidade; onDone(false) se a viagem falhar.
function PortalService.recall(player: Player, onDone: (boolean) -> ()): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not character or not root or pending[player] then return false end
	local hub = workspace.World:FindFirstChild("Hub")
	local arrival = (hub and hub:FindFirstChild("RecallPoint", true) or arrivalFor("Hub")) :: BasePart?
	local def = Config.Worlds.Hub
	local remoteId = if not arrival and def then def.PlaceId else nil
	if not arrival and (not remoteId or remoteId == game.PlaceId) then return false end
	if remoteId and RunService:IsStudio() then return false end
	begin(player, character, root, "Hub", arrival, remoteId, character:GetPivot(), nil, onDone)
	return true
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
	Remote.on("PortalReady", { capacity = 4, refill = 2 }, function(player, token, success)
		local trip = pending[player]
		if not trip or trip.Token ~= token or not trip.Arrival then return end
		if success == false then
			release(player, trip, true)
		elseif success == true and trip.Sent then
			release(player, trip, false)
		end
	end)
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
		local trip = pending[player]
		if trip then release(player, trip, false) end
		busy[player] = nil
		lastNotice[player] = nil
	end)
end

return PortalService
