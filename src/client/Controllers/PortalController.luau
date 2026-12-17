--!strict
-- Portais (PortalService). Placa em cima de cada portal (nome do mundo + "Entre!" ou "🔒 Em breve" e
-- força pedida), véu girando e pulsando, brilho mais forte quando você chega perto.
-- Viagem (Fx PortalWarp): a troca só ocorre com a tela coberta.
-- Barrado (Fx PortalDenied): véu treme e som de erro. Também abre o Mercado pelo prompt da casa.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Net = require(Shared.Net)
local Commands = require(script.Parent.Parent.Lib.Commands)
local Locale = require(Shared.Locale)
local Theme = require(script.Parent.Parent.UI.Theme)
local Build = require(script.Parent.Parent.UI.Build)
local Audio = require(script.Parent.Parent.Lib.Audio)
local Juice = require(script.Parent.Parent.Lib.Juice)

local PortalController = {}

local localPlayer = Players.LocalPlayer
type Portal = { Model: Model, Id: string, Veil: BasePart?, Core: BasePart?, Light: PointLight?, Base: { [BasePart]: CFrame }, Title: TextLabel, Status: TextLabel, Shake: number }
local portals: { [Model]: Portal } = {}
local card: CanvasGroup
local cardTitle: TextLabel
local cardSub: TextLabel

local function colorOf(id: string): Color3
	local def = Config.Worlds[id]
	return if def then def.Color else Color3.fromRGB(150, 220, 255)
end

local function refreshLabel(p: Portal)
	local def = Config.Worlds[p.Id]
	p.Title.Text = Locale.t("world." .. p.Id)
	if p.Id == "Hub" then
		p.Status.Text = Locale.t("world.back")
		p.Status.TextColor3 = Color3.fromRGB(180, 230, 255)
	elseif def and def.Open then
		p.Status.Text = Locale.t("world.enter")
		p.Status.TextColor3 = Theme.Good
	else
		p.Status.Text = `{Locale.t("world.soon")}  •  {Locale.t("world.need", { n = def and def.Required or 0 })}`
		p.Status.TextColor3 = Theme.TextDim
	end
end

local function add(model: Instance)
	if not model:IsA("Model") or string.sub(model.Name, 1, 7) ~= "Portal_" or portals[model] then
		return
	end
	local id = string.sub(model.Name, 8)
	local label = model:FindFirstChild("Label") :: BasePart?
	local bb = Build.new("BillboardGui", {
		Name = "PortalSign",
		Size = UDim2.fromScale(15, 3.8), -- em studs: encolhe com a distância (não sobrepõe)
		LightInfluence = 0,
		MaxDistance = 260,
		Adornee = label,
		Parent = model,
	})
	local title = Build.text({ Size = UDim2.fromScale(1, 0.58), Text = "", TextColor3 = colorOf(id), TextStrokeTransparency = 0.2, MaxTextSize = 60, Parent = bb })
	local status = Build.text({ Position = UDim2.fromScale(0, 0.6), Size = UDim2.fromScale(1, 0.4), Text = "", TextStrokeTransparency = 0.3, MaxTextSize = 36, Parent = bb })
	local veil = model:FindFirstChild("Veil") :: BasePart?
	local core = model:FindFirstChild("Core") :: BasePart?
	local base: { [BasePart]: CFrame } = {}
	for _, part in { veil, core } do
		if part then
			base[part] = part.CFrame
		end
	end
	local p: Portal = {
		Model = model,
		Id = id,
		Veil = veil,
		Core = core,
		Light = core and core:FindFirstChildOfClass("PointLight"),
		Base = base,
		Title = title,
		Status = status,
		Shake = 0,
	}
	portals[model] = p
	refreshLabel(p)
	-- Mundo fechado: véu escurecido.
	local def = Config.Worlds[id]
	if def and not def.Open and core then
		core.Transparency = 0.85
	end
end

local function showArrival(id: string)
	cardTitle.Text = Locale.t("world." .. id)
	cardTitle.TextColor3 = colorOf(id)
	cardSub.Text = Locale.t("world.arrive")
	card.Visible = true
	local scale = Build.scaleOf(card)
	scale.Scale = 0.5
	card.GroupTransparency = 1
	TweenService:Create(scale, Theme.Ease.Pop, { Scale = 1 }):Play()
	TweenService:Create(card, TweenInfo.new(0.3), { GroupTransparency = 0 }):Play()
	task.delay(2.4, function()
		local t = TweenService:Create(card, TweenInfo.new(0.6), { GroupTransparency = 1 })
		t.Completed:Once(function()
			card.Visible = false
		end)
		t:Play()
	end)
end

local curtain: Frame
local travelTitle: TextLabel
local line: Frame
local active: number? = nil
local holdMovement = false
local destination = ""
local DESTINATION_RENDER_TIME = 0.85
local function ease(obj: Instance, seconds: number, goal: {[string]: any}): Tween
	local tween = TweenService:Create(obj, TweenInfo.new(seconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), goal)
	tween:Play()
	return tween
end

local function reveal(token: number, arrived: boolean)
	if token ~= active then return end
	holdMovement = false
	local color = colorOf(destination)
	ease(travelTitle, .25, { TextTransparency = 1 })
	ease(line, .27, { Size = UDim2.fromOffset(0, 2) })
	if arrived then
		Audio.play("Sparkle", { pitch = .92, volume = .55 })
		local root = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			Juice.burst(root.Position, color, 18, "spark")
			Juice.shockwave(root.Position - Vector3.yAxis*2.6, color, 9)
		end
	end
	local fade = ease(curtain, if arrived then .65 else .3, { BackgroundTransparency = 1 })
	fade.Completed:Wait()
	if active == token then
		active = nil
		curtain.Visible = false
	end
end

local function depart(payload: any)
	local token = payload.Token
	active = token
	holdMovement = true
	destination = payload.World
	local color = colorOf(destination)
	curtain.BackgroundColor3 = color:Lerp(Color3.new(), .65)
	curtain.BackgroundTransparency = 1
	curtain.Visible = true
	travelTitle.Text = Locale.t("world." .. destination)
	travelTitle.TextTransparency = 1
	line.Size = UDim2.fromOffset(0, 2)
	line.BackgroundColor3 = color
	task.delay(if payload.Remote then 20 else 9, function()
		if active == token then reveal(token, false) end
	end)
	local root = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		Juice.burst(root.Position, color, 18, "star")
		Juice.shockwave(root.Position - Vector3.yAxis*2.4, color, 8)
	end
	Audio.play("Sprint", { pitch = .68, volume = .65 })
	Juice.fovPunch(9, .48)
	local fade = ease(curtain, .46, { BackgroundTransparency = 0, BackgroundColor3 = Color3.fromRGB(5, 7, 14) })
	if fade.Completed:Wait() ~= Enum.PlaybackState.Completed or active ~= token then return end
	ease(travelTitle, .24, { TextTransparency = 0 })
	ease(line, .35, { Size = UDim2.fromOffset(104, 2) })
	RunService.PreRender:Wait()
	if active == token then Commands.portalCovered(token) end
end

local function arrive(payload: any)
	local token = payload.Token
	if token ~= active then return end
	-- A posição física e o atributo podem replicar depois do evento.
	local deadline = os.clock()+3
	repeat
		RunService.PreRender:Wait()
		if token ~= active then return end
		local root = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local camera = workspace.CurrentCamera
		if root and camera and localPlayer:GetAttribute("World") == destination
			and (root.Position-payload.Target.Position).Magnitude < 14 then
			local look = payload.Target.LookVector
			camera.CFrame = CFrame.lookAt(root.Position-look*14+Vector3.yAxis*6, root.Position+look*9)
			RunService.PreRender:Wait()
			RunService.PreRender:Wait()
			-- Conta a partir da câmera no destino, sem descontar a latência da viagem.
			task.wait(DESTINATION_RENDER_TIME)
			reveal(token, true)
			return
		end
	until os.clock() > deadline
	reveal(token, false)
end

local function onFx(name: string, payload: any)
	if name == "PortalWarp" then
		depart(payload)
	elseif name == "PortalArrived" then
		arrive(payload)
	elseif name == "PortalCancel" then
		reveal(payload.Token, false)
	elseif name == "PortalDenied" then
		Audio.play("Error")
		local root = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		for _, p in portals do
			if root and (p.Model:GetPivot().Position - root.Position).Magnitude < 30 then
				p.Shake = 1
			end
		end
	end
end

function PortalController.Init()
	local gui = Build.new("ScreenGui", { Name = "PortalCard", ResetOnSpawn = false, DisplayOrder = 30, Parent = localPlayer:WaitForChild("PlayerGui") })
	local overlay = Build.new("ScreenGui", {
		Name = "PortalTransition", ResetOnSpawn = false, DisplayOrder = 10000,
		ScreenInsets = Enum.ScreenInsets.None, ClipToDeviceSafeArea = false, Parent = gui.Parent,
	})
	curtain = Build.new("Frame", {
		Name = "Curtain", Size = UDim2.fromScale(1,1), BorderSizePixel = 0,
		Active = true, Visible = false, Parent = overlay,
	})
	travelTitle = Build.text({
		Name = "Destination", AnchorPoint = Vector2.new(.5,.5), Position = UDim2.fromScale(.5,.48),
		Size = UDim2.new(.8,0,0,54), Text = "", TextColor3 = Theme.Text,
		TextStrokeTransparency = 1, MaxTextSize = 38, Parent = curtain,
	})
	line = Build.new("Frame", {
		Name = "Underline", AnchorPoint = Vector2.new(.5,.5), Position = UDim2.new(.5,0,.48,34),
		BorderSizePixel = 0, Parent = curtain,
	})
	card = Build.new("CanvasGroup", {
		Name = "Card",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.3),
		Size = UDim2.fromOffset(560, 120),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = gui,
	})
	cardSub = Build.text({ Size = UDim2.new(1, 0, 0, 30), Text = "", TextColor3 = Theme.Text, MaxTextSize = 26, Parent = card })
	cardTitle = Build.text({ Position = UDim2.fromOffset(0, 30), Size = UDim2.new(1, 0, 0, 80), Text = "", TextStrokeTransparency = 0, MaxTextSize = 64, Parent = card })
end

function PortalController.Start()
	RunService:BindToRenderStep("PortalHold", Enum.RenderPriority.Input.Value + 1, function()
		if holdMovement then
			local character = localPlayer.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if humanoid then
				humanoid:Move(Vector3.zero)
				humanoid.Jump = false
			end
		end
	end)
	local world = workspace:WaitForChild("World")
	for _, d in world:GetDescendants() do
		add(d)
	end
	world.DescendantAdded:Connect(add)
	Locale.Changed:Connect(function()
		for _, p in portals do
			refreshLabel(p)
		end
	end)
	Net.event("Fx").OnClientEvent:Connect(onFx)
	-- Chegou por teleporte de outro place: cartão "Você chegou em ...".
	task.spawn(function()
		local ok, data = pcall(function()
			return game:GetService("TeleportService"):GetLocalPlayerTeleportData()
		end)
		if ok and type(data) == "table" and type(data.World) == "string" then
			task.wait(1.5)
			Audio.play("Sparkle", { pitch = 0.9 })
			showArrival(data.World)
		end
	end)
	RunService.PreRender:Connect(function(dt)
		local t = os.clock()
		local root = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		for model, p in portals do
			if not model.Parent then
				portals[model] = nil
				continue
			end
			p.Shake = math.max(0, p.Shake - dt * 2.5)
			local near = root and (model:GetPivot().Position - root.Position).Magnitude < 28
			for part, cf in p.Base do
				local wobble = math.sin(t * 50) * 0.25 * p.Shake
				part.CFrame = cf * CFrame.new(wobble, 0, 0) * CFrame.Angles(t * (if part == p.Core then 0.8 else -0.5), 0, 0)
			end
			if p.Light then
				p.Light.Brightness = (if near then 3.5 else 2.2) + math.sin(t * 3) * 0.5
			end
		end
	end)
end

return PortalController
