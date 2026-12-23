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

local GatewayFx = require(script.Parent.Parent.Lib.GatewayFx)
local PortalController = {}

local localPlayer = Players.LocalPlayer
type Portal = { Art: GatewayFx.State?, Model: Model, Id: string, Veil: BasePart?, Core: BasePart?, Light: PointLight?, Base: { [BasePart]: CFrame }, Title: TextLabel, Status: TextLabel, Shake: number }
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
	local def = Config.Worlds[id]
	local p: Portal = {
		Art = GatewayFx.bind(model, id, def ~= nil and def.Open),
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
	if not p.Art and def and not def.Open and core then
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
local Arrival = require(script.Parent.Parent.Lib.PortalArrival)
local cfg = Config.Portal
local seal: ImageLabel
local halo: ImageLabel
local accent: Frame
local opening = false
local originalFrame: CFrame? = nil
local originalFocus: CFrame? = nil
local originalType = Enum.CameraType.Custom
local function ease(obj: Instance, seconds: number, goal: {[string]: any}): Tween
	local tween = TweenService:Create(obj, TweenInfo.new(seconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), goal)
	tween:Play()
	return tween
end

-- O personagem é do cliente: o servidor não o congela (a posição dele chega atrasada e o boneco
-- voltava para trás). Aqui ele congela onde está e anda suave para dentro do véu enquanto a tela fecha.
local function walkIn(gate: CFrame?)
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then return end
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	root.Anchored = true
	local start = root.CFrame
	local dir = start.LookVector
	local distance = 2.5
	if gate then
		local normal = gate.LookVector
		local depth = (gate.Position - start.Position):Dot(normal)
		dir = normal * (if depth < 0 then -1 else 1)
		distance = math.clamp(math.abs(depth) + 1.5, 1.5, 5)
	end
	dir *= Vector3.new(1, 0, 1)
	if dir.Magnitude < 0.01 then return end
	dir = dir.Unit
	local goal = start.Position + dir * distance
	TweenService:Create(root, TweenInfo.new(cfg.FadeIn + 0.14, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
		CFrame = CFrame.lookAt(goal, goal + dir),
	}):Play()
end

-- Solta o personagem (chegada ou viagem cancelada). Parado: a animação volta para o idle.
-- Retorno à cidade: congela onde está (sem andar até véu nenhum).
local function hold()
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then return end
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	root.Anchored = true
end

local recallTrip = false
-- RecallController: chamado quando a tela começa a abrir na praça (a essência desce e o corpo se refaz).
PortalController.onRecallReveal = nil :: ((ground: Vector3) -> ())?

local function freeBody()
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root or not root.Anchored then return end
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	root.Anchored = false
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if animator then
		for _, track in animator:GetPlayingAnimationTracks() do
			local name = if track.Animation then track.Animation.Name else ""
			if name == "WalkAnim" or name == "RunAnim" then
				track:Stop(0.2)
			end
		end
	end
end

local function reveal(token: number, ground: Vector3?)
	if token ~= active or opening then return end
	opening = true
	freeBody()
	local color = colorOf(destination)
	local camera = workspace.CurrentCamera
	if camera then
		if not ground and originalFrame and originalFocus then
			camera.CFrame, camera.Focus = originalFrame, originalFocus
		end
		camera.CameraType = originalType
	end
	ease(travelTitle, 0.24, { TextTransparency = 1, Position = UDim2.fromScale(0.5, 0.53) })
	ease(line, 0.26, { Size = UDim2.fromOffset(0, 2) })
	ease(accent, 0.28, { BackgroundTransparency = 1 })
	ease(seal, 0.48, { ImageTransparency = 1, Size = UDim2.fromScale(1.5, 1.5) })
	ease(halo, 0.58, { ImageTransparency = 1 })
	if ground then
		Audio.play("DodgeWhoosh", { pitch = 0.7, volume = 0.5 })
		ease(curtain, 0.18, { BackgroundColor3 = color:Lerp(Color3.new(), 0.52) })
		task.wait(0.18)
		if token ~= active then return end
	end
	local fade = ease(curtain, if ground then cfg.FadeOut else 0.35, { BackgroundTransparency = 1 })
	if ground and recallTrip then
		local hook = PortalController.onRecallReveal
		if hook then task.spawn(hook, ground) end
	elseif ground then
		local character = localPlayer.Character
		if character then
			for _, part in character:GetDescendants() do
				if part:IsA("BasePart") and part.Transparency < 1 then
					local original = part.LocalTransparencyModifier
					part.LocalTransparencyModifier = math.max(original, 0.92)
					ease(part, 0.68, { LocalTransparencyModifier = original })
				end
			end
			local h = Instance.new("Highlight")
			h.Name = "ArrivalGlow"
			h.DepthMode = Enum.HighlightDepthMode.Occluded
			h.FillColor, h.OutlineColor = color, Color3.new(1, 1, 1)
			h.FillTransparency, h.OutlineTransparency = 0.06, 0.1
			h.Parent = character
			ease(h, 1.04, { FillTransparency = 1, OutlineTransparency = 1 })
			game:GetService("Debris"):AddItem(h, 1.15)
		end
		task.delay(0.33, function()
			if active ~= token then return end
			Audio.play("Sparkle", { pitch = 0.92, volume = 0.6 })
			Juice.shockwave(ground, color, 8)
			Juice.burst(ground + Vector3.yAxis * 2.8, color, 16, "spark")
			Juice.burst(ground + Vector3.yAxis * 0.3, color, 8, "dust", 0.7)
		end)
	end
	fade.Completed:Wait()
	if active ~= token then return end
	if ground then Commands.portalReady(token, true) end
	holdMovement, opening, active = false, false, nil
	recallTrip = false
	curtain.Visible = false
	localPlayer:SetAttribute("Cinema", nil)
end

local function depart(payload: any)
	local token = payload.Token
	active, opening, holdMovement = token, false, true
	localPlayer:SetAttribute("Cinema", true)
	local camera = workspace.CurrentCamera
	if camera then
		originalFrame, originalFocus = camera.CFrame, camera.Focus
		-- Nunca devolve a câmera presa (outra cena podia ter deixado Scriptable).
		originalType = if camera.CameraType == Enum.CameraType.Scriptable then Enum.CameraType.Custom else camera.CameraType
		camera.CameraType = Enum.CameraType.Scriptable
	end
	destination = payload.World
	recallTrip = payload.Recall == true
	local color = if recallTrip then Config.Recall.Color else colorOf(destination)
	local function valid() return active == token and not opening end
	curtain.BackgroundColor3 = color:Lerp(Color3.new(), 0.52)
	curtain.BackgroundTransparency = 1
	curtain.Visible = true
	travelTitle.Text = Locale.t("world." .. destination)
	travelTitle.Position = UDim2.fromScale(0.5, 0.54)
	travelTitle.TextTransparency = 1
	line.Size = UDim2.fromOffset(0, 2)
	line.BackgroundColor3 = color
	seal.ImageColor3, halo.ImageColor3, accent.BackgroundColor3 = color, color, color
	seal.ImageTransparency, halo.ImageTransparency, accent.BackgroundTransparency = 1, 1, 1
	seal.Image = if recallTrip then Juice.PFX.ritual elseif destination == "Hub" then Juice.PFX.circle elseif destination == "Desert" then Juice.PFX.hexagon elseif destination == "Volcano" then Juice.PFX.wind else Juice.PFX.ritual
	seal.Size = UDim2.fromScale(0.28, 0.28)
	task.delay(cfg.Timeout + 2, function()
		if valid() then reveal(token, nil) end
	end)
	local root = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if recallTrip then
		-- O corpo já virou essência (RecallController). A câmera acompanha a subida e a tela escurece devagar.
		hold()
		if camera then
			local from = camera.CFrame
			ease(camera, Config.Recall.Ascend + Config.Recall.FadeIn * 0.5, {
				CFrame = from * CFrame.Angles(math.rad(16), 0, 0) + Vector3.yAxis * 2,
			})
		end
		task.wait(Config.Recall.Ascend * 0.45)
		if not valid() then return end
	end
	if root and not recallTrip then
		Juice.burst(root.Position, color, 18, "star")
		Juice.shockwave(root.Position - Vector3.yAxis * 2.4, color, 8)
	end
	for _,p in portals do
		if not recallTrip and p.Id == destination and p.Art then
			GatewayFx.pulse(p.Art, true)
			break
		end
	end
	-- A câmera avança só durante a cobertura e mantém a direção do jogador.
	if camera and root and payload.Gate then
		local toward = payload.Gate.Position - camera.CFrame.Position
		if toward.Magnitude > 4 and toward.Unit:Dot(camera.CFrame.LookVector) > .42 then
			ease(camera, cfg.FadeIn, { CFrame = camera.CFrame + toward.Unit * math.min(3.4, toward.Magnitude*.29) })
		end
	end
	if not recallTrip then
		walkIn(payload.Gate)
		Audio.play("Sprint", { pitch = 0.68, volume = 0.65 })
		Juice.fovPunch(6, 0.42)
	end
	local fade = ease(curtain, if recallTrip then Config.Recall.FadeIn else cfg.FadeIn, { BackgroundTransparency = 0, BackgroundColor3 = Color3.fromRGB(6, 9, 24) })
	if fade.Completed:Wait() ~= Enum.PlaybackState.Completed or not valid() then return end
	ease(travelTitle, 0.42, { TextTransparency = 0, Position = UDim2.fromScale(0.5, 0.48) })
	ease(line, 0.6, { Size = UDim2.fromOffset(136, 2) })
	ease(seal, 0.74, { Size = UDim2.fromScale(0.86, 0.86), ImageTransparency = 0.74 })
	ease(halo, 0.55, { ImageTransparency = 0.63 })
	ease(accent, 0.45, { BackgroundTransparency = 0 })
	RunService.PreRender:Wait()
	if not valid() then return end
	if not payload.Remote and not Arrival.prepare(payload, valid) then
		if valid() then Commands.portalReady(token, false) end
		return
	end
	if valid() then Commands.portalCovered(token) end
end

local function arrive(payload: any)
	local token = payload.Token
	local function valid() return active == token and not opening end
	if not valid() then return end
	if Arrival.settle(payload, destination, valid) then
		reveal(token, payload.Ground)
	elseif valid() then
		Commands.portalReady(token, false)
	end
end
local function onFx(name: string, payload: any)
	if name == "PortalWarp" then
		depart(payload)
	elseif name == "PortalArrived" then
		arrive(payload)
	elseif name == "PortalCancel" then
		reveal(payload.Token, nil)
	elseif name == "PortalDenied" then
		Audio.play("Error")
		local root = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		for _, p in portals do
			if root and (p.Model:GetPivot().Position - root.Position).Magnitude < 30 then
				p.Shake = 1
				if p.Art then GatewayFx.pulse(p.Art, false) end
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
	local function image(name: string, texture: string, scale: number): ImageLabel
		return Build.new("ImageLabel", {
			Name = name, Image = texture, BackgroundTransparency = 1, ImageTransparency = 1,
			AnchorPoint = Vector2.one * 0.5, Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(scale, scale), SizeConstraint = Enum.SizeConstraint.RelativeYY, Parent = curtain,
		})
	end
	halo = image("Halo", Juice.PFX.glow, 1.8)
	seal = image("Seal", Juice.PFX.ritual, 0.3)
	accent = Build.new("Frame", {
		Name = "Spark", BorderSizePixel = 0, AnchorPoint = Vector2.one * 0.5,
		Position = UDim2.new(0.5, 0, 0.48, 34), Size = UDim2.fromOffset(10, 10), ZIndex = 3, Parent = curtain,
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
	world.DescendantRemoving:Connect(function(obj)
		if obj:IsA("Model") and portals[obj] then
			local sign = obj:FindFirstChild("PortalSign")
			if sign then sign:Destroy() end
			portals[obj] = nil
		end
	end)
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
		if active then
			seal.Rotation = (t * 19) % 360
			accent.Rotation = (t * 100) % 360
			local size = 9 + 2 * math.sin(t * 5)
			accent.Size = UDim2.fromOffset(size, size)
		end
		for model, p in portals do
			if not model:IsDescendantOf(world) then
				portals[model] = nil
				continue
			end
			p.Shake = math.max(0, p.Shake - dt * 2.5)
			local distance = if root then (model:GetPivot().Position - root.Position).Magnitude else math.huge
			local near = distance < 28
			local occlusion = 0
			for part, cf in p.Base do
				-- O disco gira em torno do eixo X. Suaviza a passagem da câmera pelo plano.
				local camera = workspace.CurrentCamera
				local hide = 0
				if camera and root and near then
					local eye = cf:PointToObjectSpace(camera.CFrame.Position)
					local target = cf:PointToObjectSpace(root.Position + Vector3.yAxis * 1.5)
					local dx = target.X - eye.X
					local u = if math.abs(dx) < 0.001 then 0 else math.clamp(-eye.X / dx, 0, 1)
					local point = eye:Lerp(target, u)
					hide = math.clamp((part.Size.Y * 0.5 + 1 - point.Magnitude) / 2, 0, 1)
						* math.clamp(1 - math.abs(point.X) / 2, 0, 1)
				end
				occlusion = math.max(occlusion, hide)
				part.LocalTransparencyModifier = hide
				local wobble = math.sin(t * 50) * 0.25 * p.Shake
				part.CFrame = cf * CFrame.new(wobble, 0, 0) * CFrame.Angles(t * (if part == p.Core then 0.8 else -0.5), 0, 0)
			end
			if p.Art then
				GatewayFx.step(p.Art, distance, dt, occlusion, p.Light, p.Shake)
			elseif p.Light then
				p.Light.Brightness = (if near then 3.5 else 2.2) + math.sin(t * 3) * 0.5
			end
		end
	end)
end

return PortalController
