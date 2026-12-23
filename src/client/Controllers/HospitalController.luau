--!strict
-- Hospital (MVP §14), lado do cliente:
--   * cápsulas de cura (tag Config.Hospital.Tag): ProximityPrompt local, animação parada (líquido
--     respirando, holograma girando) e a cena do tratamento (Fx "Healed", vista por todos);
--   * time todo desmaiado (atributo TeamDowned): cartão no topo, marcador sobre o Hospital e trilha
--     no chão até a entrada; Runans desmaiados mostram estrelinhas de tontura.
-- Só visual: quem cura é o HospitalService.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Locale = require(Shared.Locale)
local Net = require(Shared.Net)
local Theme = require(script.Parent.Parent.UI.Theme)
local Build = require(script.Parent.Parent.UI.Build)
local Art = require(script.Parent.Parent.UI.Art)
local Audio = require(script.Parent.Parent.Lib.Audio)
local Juice = require(script.Parent.Parent.Lib.Juice)
local Commands = require(script.Parent.Parent.Lib.Commands)
local BenchOrbs = require(script.Parent.Parent.Lib.BenchOrbs)
local DialogueController = require(script.Parent.DialogueController)

local HospitalController = {}

local Cfg = Config.Hospital
local localPlayer = Players.LocalPlayer
local camera = workspace.CurrentCamera

local MINT = Color3.fromRGB(110, 245, 170)
local MINT_DEEP = Color3.fromRGB(40, 190, 120)
local DOWN_RED = Color3.fromRGB(255, 110, 110)
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local IDLE_FILL = 0.38 -- fração do líquido parado
local NEAR = 160 -- só anima cápsulas perto da câmera

type Pod = {
	Model: Model,
	Fluid: BasePart?,
	Bottom: CFrame,
	Full: Vector3,
	Fill: number, -- 0..1 atual
	Rings: { BasePart },
	Holo: Model?,
	HoloBase: CFrame?,
	Light: PointLight?,
	Prompt: ProximityPrompt?,
	Busy: boolean,
	Seed: number,
	Watch: RBXScriptConnection?,
}

local pods: { [Model]: Pod } = {}

-- ===== Cápsulas =====

local function setFill(pod: Pod, f: number)
	pod.Fill = f
	local fluid = pod.Fluid
	if not fluid then
		return
	end
	local h = math.max(0.05, pod.Full.X * f)
	fluid.Size = Vector3.new(h, pod.Full.Y, pod.Full.Z)
	fluid.CFrame = pod.Bottom * CFrame.new(h / 2, 0, 0)
end

-- Placa do prédio no idioma do jogador.
local function localizeSign()
	local world = workspace:FindFirstChild("World")
	local hospital = world and world:FindFirstChild("Hub") and world.Hub:FindFirstChild("Hospital")
	local sign = hospital and hospital:FindFirstChild("Sign")
	local label = sign and sign:FindFirstChild("Label")
	local text = label and label:FindFirstChild("Text") :: TextLabel?
	if text then
		text.Text = Locale.t("hospital.name")
	end
end

local unregister: (Instance) -> ()

local function register(model: Instance)
	if not model:IsA("Model") or pods[model] then
		return
	end
	-- Streaming: o modelo pode chegar antes das peças; espera o console e o líquido.
	if not (model:FindFirstChild("Console", true) and model:FindFirstChild("Fluid", true)) then
		task.delay(0.5, function()
			if model.Parent then
				register(model)
			end
		end)
		return
	end
	local fluid = model:FindFirstChild("Fluid", true) :: BasePart?
	local pod: Pod = {
		Model = model,
		Fluid = fluid,
		Bottom = if fluid then fluid.CFrame * CFrame.new(-fluid.Size.X / 2, 0, 0) else CFrame.identity,
		Full = if fluid then fluid.Size else Vector3.one,
		Fill = 1,
		Rings = {},
		Holo = model:FindFirstChild("Holo") :: Model?,
		HoloBase = nil,
		Light = model:FindFirstChildWhichIsA("PointLight", true),
		Prompt = nil,
		Busy = false,
		Seed = math.random() * 10,
		Watch = nil,
	}
	if pod.Holo then
		pod.HoloBase = pod.Holo:GetPivot()
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.Name == "Ring" then
			table.insert(pod.Rings, d)
		end
	end
	setFill(pod, IDLE_FILL)
	local console = model:FindFirstChild("Console", true) :: BasePart?
	if console then
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "HealPrompt"
		prompt.ActionText = Locale.t("hospital.use")
		prompt.ObjectText = Locale.t("hospital.pod")
		prompt.HoldDuration = 0.35
		prompt.MaxActivationDistance = 9
		prompt.RequiresLineOfSight = false
		prompt.Style = Enum.ProximityPromptStyle.Custom
		prompt:SetAttribute("Kind", "Heal")
		prompt.Parent = console
		prompt.Triggered:Connect(function()
			if pod.Busy or localPlayer:GetAttribute("Healing") then
				return
			end
			Audio.play("UiClick", { pitch = 1.15 })
			Commands.heal(model)
		end)
		pod.Prompt = prompt
	end
	pods[model] = pod
	-- Streaming (modo Default): o Model fica, mas o console/líquido podem sair e voltar como peças novas
	-- (ex.: ida ao mundo selvagem). O prompt morre junto; ao perder uma peça-chave, registra de novo.
	pod.Watch = model.DescendantRemoving:Connect(function(d)
		if d == console or d == fluid or d == pod.Prompt then
			task.defer(function()
				if pods[model] == pod then
					unregister(model)
					if model.Parent then
						register(model)
					end
				end
			end)
		end
	end)
	localizeSign() -- o prédio chega junto com as cápsulas
end

unregister = function(model: Instance)
	local pod = pods[model :: Model]
	if pod then
		if pod.Watch then
			pod.Watch:Disconnect()
		end
		if pod.Prompt then
			pod.Prompt:Destroy()
		end
	end
	pods[model :: Model] = nil
end

local function podTop(pod: Pod): Vector3
	local fluid = pod.Fluid
	if fluid then
		return (pod.Bottom * CFrame.new(pod.Full.X, 0, 0)).Position
	end
	return pod.Model:GetPivot().Position + Vector3.yAxis * 6
end

local function followersOf(userId: number): { Model }
	local out = {}
	for _, m in CollectionService:GetTagged("FollowerCreature") do
		if m:IsA("Model") and m:GetAttribute("OwnerUserId") == userId and m.Parent then
			table.insert(out, m)
		end
	end
	return out
end

local function tweenFill(pod: Pod, to: number, time: number, style: Enum.EasingStyle?)
	local from = pod.Fill
	local value = Instance.new("NumberValue")
	value.Value = 0
	value.Changed:Connect(function(a)
		setFill(pod, from + (to - from) * a)
	end)
	local tw = TweenService:Create(value, TweenInfo.new(time, style or Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), { Value = 1 })
	tw.Completed:Once(function()
		value:Destroy()
	end)
	tw:Play()
end

-- Feixe verde da cápsula até cada Runan do dono durante o tratamento.
local function healBeams(pod: Pod, userId: number, duration: number)
	local from = Instance.new("Attachment")
	from.WorldPosition = podTop(pod)
	from.Parent = workspace.Terrain
	local made: { Instance } = { from }
	for _, m in followersOf(userId) do
		-- Desmaiado vira orbe (BenchOrbs): o feixe vai até o orbe, não até o corpo escondido.
		local primary = BenchOrbs.part(m) or m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart", true)
		if primary then
			local to = Instance.new("Attachment")
			to.Parent = primary
			local beam = Build.new("Beam", {
				Attachment0 = from, Attachment1 = to, Texture = SPARK, TextureMode = Enum.TextureMode.Wrap,
				TextureLength = 2.5, TextureSpeed = 2.2, Width0 = 1.4, Width1 = 0.6, FaceCamera = true,
				CurveSize0 = 6, CurveSize1 = -2, LightEmission = 1, LightInfluence = 0, Segments = 24,
				Color = ColorSequence.new(MINT, Color3.fromRGB(220, 255, 235)),
				Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.25), NumberSequenceKeypoint.new(1, 0.15) }),
				Parent = from,
			})
			table.insert(made, to)
			-- Entra devagar (largura cresce) e some no fim.
			beam.Width0, beam.Width1 = 0, 0
			TweenService:Create(beam, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Width0 = 1.4, Width1 = 0.6 }):Play()
		end
	end
	task.delay(duration, function()
		for _, inst in made do
			inst:Destroy()
		end
	end)
end

local function healScene(payload: any)
	local model = payload.Pod
	local pod = typeof(model) == "Instance" and pods[model :: Model]
	if not pod then
		return
	end
	local mine = payload.UserId == localPlayer.UserId
	local duration = tonumber(payload.Duration) or Cfg.Duration
	pod.Busy = true
	if pod.Prompt then
		pod.Prompt.Enabled = false
	end
	local center = pod.Model:GetPivot().Position
	-- Sobe o líquido, anéis acendem, bolhas e brilhos dentro da cápsula.
	tweenFill(pod, 1, duration * 0.8, Enum.EasingStyle.Sine)
	for _, ring in pod.Rings do
		TweenService:Create(ring, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, -1, true), { Color = Color3.fromRGB(235, 255, 245) }):Play()
	end
	if pod.Light then
		TweenService:Create(pod.Light, TweenInfo.new(duration * 0.8, Enum.EasingStyle.Quad), { Brightness = 4, Range = 18 }):Play()
	end
	local bubbles: ParticleEmitter? = nil
	if pod.Fluid then
		local e = Build.new("ParticleEmitter", {
			Texture = SPARK, Rate = 26, LightEmission = 1, LightInfluence = 0,
			Lifetime = NumberRange.new(0.8, 1.3), Speed = NumberRange.new(3, 6),
			EmissionDirection = Enum.NormalId.Right, -- eixo X do cilindro = para cima
			SpreadAngle = Vector2.new(20, 20), Color = ColorSequence.new(MINT, Color3.new(1, 1, 1)),
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) }),
			Transparency = NumberSequence.new(0.1, 1), Parent = pod.Fluid,
		}) :: ParticleEmitter
		bubbles = e
	end
	if mine then
		healBeams(pod, payload.UserId, duration)
		Audio.play("EggRise", { pitch = 1.35, volume = 0.45 })
		Audio.play("EggShimmer", { pitch = 1.2, volume = 0.5 })
		Juice.fovPunch(-4, duration)
	else
		Audio.playAt("EggShimmer", center, { pitch = 1.2, volume = 0.35 })
	end
	task.delay(duration, function()
		if bubbles then
			bubbles:Destroy()
		end
		for _, ring in pod.Rings do
			TweenService:Create(ring, TweenInfo.new(0.4), { Color = MINT }):Play()
		end
		if pod.Light then
			TweenService:Create(pod.Light, TweenInfo.new(1.2, Enum.EasingStyle.Quad), { Brightness = 1.6, Range = 12 }):Play()
		end
		local top = podTop(pod)
		Juice.column(center, 6, MINT, 3.2)
		Juice.burst(top, MINT, 28, "spark", 1.2)
		if mine then
			Juice.flash(MINT, 0.22)
			Audio.play("EggReveal", { pitch = 1.25, volume = 0.55 })
			for _, m in followersOf(localPlayer.UserId) do
				local pos = m:GetPivot().Position
				Juice.burst(pos + Vector3.yAxis * 2, MINT, 14, "spark", 0.9)
				Juice.column(pos - Vector3.yAxis * 1.5, 3, MINT, 1.4)
				Juice.worldText(pos + Vector3.yAxis * 4, "♥ MAX", MINT, 34)
			end
		else
			Audio.playAt("Sparkle", center, { pitch = 1.3, volume = 0.4 })
		end
		task.wait(0.35)
		tweenFill(pod, IDLE_FILL, 1.1)
		task.wait(1.1)
		pod.Busy = false
		if pod.Prompt then
			pod.Prompt.Enabled = true
		end
	end)
end

-- Time já cheio: a cápsula "pisca" um ok verde.
local function fullBlink(payload: any)
	local model = payload.Pod
	local pod = typeof(model) == "Instance" and pods[model :: Model]
	if not pod then
		return
	end
	Audio.play("Sparkle", { pitch = 1.6, volume = 0.45 })
	Juice.burst(podTop(pod), MINT, 8, "spark", 0.7)
	for _, ring in pod.Rings do
		local tw = TweenService:Create(ring, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 1, true), { Color = Color3.new(1, 1, 1) })
		tw:Play()
	end
end

-- ===== Time desmaiado: cartão, marcador e trilha =====

local card: Frame
local cardSub: TextLabel
local cardDist: TextLabel
local marker: BillboardGui
local markerCross: ImageLabel
local trail: Beam
local trailFrom: Attachment
local trailTo: Attachment
local shownDown = false

local function entrance(): BasePart?
	local world = workspace:FindFirstChild("World")
	local hub = world and world:FindFirstChild("Hub")
	local hospital = hub and hub:FindFirstChild("Hospital")
	return hospital and hospital:FindFirstChild("Entrance") :: BasePart?
end

local function setDown(on: boolean)
	if on == shownDown then
		return
	end
	shownDown = on
	if on then
		card.Visible = true
		card.Position = UDim2.new(0.5, 0, 0, 40)
		TweenService:Create(card, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = UDim2.new(0.5, 0, 0, 92) }):Play()
		Build.pop(card, 0.2)
		Audio.play("Error", { pitch = 0.85, volume = 0.4 })
	else
		local tw = TweenService:Create(card, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = UDim2.new(0.5, 0, 0, 40) })
		tw.Completed:Once(function()
			if not shownDown then
				card.Visible = false
			end
		end)
		tw:Play()
		marker.Enabled = false
		trail.Enabled = false
	end
end

local function buildDownUi()
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local gui = Build.new("ScreenGui", { Name = "HospitalHint", ResetOnSpawn = false, DisplayOrder = 4, IgnoreGuiInset = false, Parent = playerGui })
	card = Build.new("Frame", {
		Name = "Down", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 92),
		Size = UDim2.fromOffset(380, 74), BackgroundTransparency = 1, Visible = false, Parent = gui,
	})
	Art.frame("Panel", { Name = "Skin", ZIndex = 0, Parent = card }, 0.2)
	local icon = Art.icon("Heart", { Name = "Icon", Position = UDim2.fromOffset(12, 11), Size = UDim2.fromOffset(52, 52), ZIndex = 2, Parent = card })
	icon.ImageColor3 = DOWN_RED
	Build.text({ Name = "Title", Position = UDim2.fromOffset(74, 9), Size = UDim2.new(1, -150, 0, 26),
		Text = Locale.t("hospital.down.title"), TextColor3 = DOWN_RED, MaxTextSize = 22,
		TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 2, Parent = card })
	cardSub = Build.text({ Name = "Sub", Position = UDim2.fromOffset(74, 36), Size = UDim2.new(1, -86, 0, 28),
		Text = Locale.t("hospital.down.go"), TextColor3 = Theme.Text, MaxTextSize = 16, Font = Theme.FontBody,
		TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 2, Parent = card })
	cardDist = Build.text({ Name = "Dist", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 10),
		Size = UDim2.fromOffset(70, 24), Text = "", TextColor3 = MINT, MaxTextSize = 20,
		TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 2, Parent = card })
	-- Coração "batendo" fraco.
	task.spawn(function()
		while true do
			task.wait(0.9)
			if shownDown then
				Build.pop(icon, 0.12)
			end
		end
	end)

	marker = Build.new("BillboardGui", {
		Name = "HospitalMarker", Size = UDim2.fromOffset(90, 110), StudsOffset = Vector3.new(0, 9, 0),
		AlwaysOnTop = true, LightInfluence = 0, Enabled = false, ResetOnSpawn = false, Parent = playerGui,
	})
	markerCross = Art.icon("Plus", { Name = "Cross", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 0),
		Size = UDim2.fromOffset(64, 64), Parent = marker })
	markerCross.ImageColor3 = MINT
	Build.text({ Name = "Arrow", Position = UDim2.fromOffset(0, 60), Size = UDim2.new(1, 0, 0, 44), Text = "⬇",
		TextColor3 = MINT, TextStrokeTransparency = 0, MaxTextSize = 44, Parent = marker })

	trailTo = Build.new("Attachment", { Name = "HospitalTrailTo", Parent = workspace.Terrain })
	trailFrom = Build.new("Attachment", { Name = "HospitalTrailFrom", Parent = workspace.Terrain })
	trail = Build.new("Beam", {
		Name = "HospitalTrail", Attachment0 = trailFrom, Attachment1 = trailTo, Texture = SPARK,
		TextureMode = Enum.TextureMode.Static, TextureLength = 3, TextureSpeed = 1.2, Width0 = 1.8, Width1 = 1.8,
		FaceCamera = true, LightEmission = 1, LightInfluence = 0, Segments = 40,
		Color = ColorSequence.new(MINT, Color3.fromRGB(230, 255, 240)),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(0.12, 0.15), NumberSequenceKeypoint.new(1, 0.1) }),
		Enabled = false, Parent = workspace.Terrain,
	})

	Locale.Changed:Connect(function()
		localizeSign()
		local title = card:FindFirstChild("Title") :: TextLabel
		title.Text = Locale.t("hospital.down.title")
		for _, pod in pods do
			if pod.Prompt then
				pod.Prompt.ActionText = Locale.t("hospital.use")
				pod.Prompt.ObjectText = Locale.t("hospital.pod")
			end
		end
	end)
end

-- Estrelinhas de tontura em cima dos meus Runans desmaiados (HP 0).
local dizzy: { [Model]: BillboardGui } = {}
local function updateDizzy(model: Model)
	local down = (model:GetAttribute("HP") :: number? or 1) <= 0 and model:GetAttribute("OwnerUserId") == localPlayer.UserId
	local bb = dizzy[model]
	if down and not bb then
		local size = model:GetExtentsSize()
		local made = Build.new("BillboardGui", {
			Name = "Dizzy", Size = UDim2.fromOffset(60, 40), StudsOffsetWorldSpace = Vector3.new(0, size.Y / 2 + 1.4, 0),
			LightInfluence = 0, MaxDistance = 90, Adornee = model.PrimaryPart, Parent = model,
		}) :: BillboardGui
		Build.text({ Name = "Stars", Size = UDim2.fromScale(1, 1), Text = "💫", MaxTextSize = 34, TextStrokeTransparency = 1, Parent = made })
		dizzy[model] = made
	elseif not down and bb then
		bb:Destroy()
		dizzy[model] = nil
	end
end

function HospitalController.Start()
	for _, m in CollectionService:GetTagged(Cfg.Tag) do
		register(m)
	end
	CollectionService:GetInstanceAddedSignal(Cfg.Tag):Connect(register)
	CollectionService:GetInstanceRemovedSignal(Cfg.Tag):Connect(unregister)

	local function watchFollower(m: Instance)
		if not m:IsA("Model") then
			return
		end
		updateDizzy(m)
		m:GetAttributeChangedSignal("HP"):Connect(function()
			updateDizzy(m)
		end)
		m.Destroying:Connect(function()
			dizzy[m] = nil
		end)
	end
	for _, m in CollectionService:GetTagged("FollowerCreature") do
		watchFollower(m)
	end
	CollectionService:GetInstanceAddedSignal("FollowerCreature"):Connect(watchFollower)

	buildDownUi()
	localizeSign()
	task.delay(5, localizeSign) -- streaming: a placa pode chegar depois
	local function refreshDown()
		setDown(localPlayer:GetAttribute("TeamDowned") == true)
	end
	localPlayer:GetAttributeChangedSignal("TeamDowned"):Connect(refreshDown)
	refreshDown()

	Net.event("Fx").OnClientEvent:Connect(function(name: string, payload: any)
		if name == "Healed" then
			healScene(payload)
		elseif name == "HealFull" then
			fullBlink(payload)
		end
	end)

	local t0 = os.clock()
	RunService.PreRender:Connect(function()
		local t = os.clock() - t0
		local cam = camera.CFrame.Position
		-- Cápsulas: líquido respira, holograma gira e flutua.
		for _, pod in pods do
			local pivot = pod.Model:GetPivot().Position
			if (pivot - cam).Magnitude < NEAR then
				if not pod.Busy then
					setFill(pod, IDLE_FILL + math.sin(t * 1.6 + pod.Seed) * 0.03)
				end
				if pod.Holo and pod.HoloBase then
					pod.Holo:PivotTo(pod.HoloBase * CFrame.new(0, math.sin(t * 2 + pod.Seed) * 0.25, 0) * CFrame.Angles(0, t * (if pod.Busy then 4 else 1.2), 0))
				end
			end
		end
		-- Guia até o Hospital.
		if not shownDown then
			return
		end
		local character = localPlayer.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local target = entrance()
		local hidden = localPlayer:GetAttribute("Cinema") or localPlayer:GetAttribute("BattleTarget") or DialogueController.isOpen()
		card.Visible = not hidden
		if not root or not target or hidden then
			marker.Enabled = false
			trail.Enabled = false
			return
		end
		local d = (root.Position - target.Position).Magnitude
		local far = d > 900 -- outro mundo: o caminho é pelo portal
		cardSub.Text = Locale.t(if far then "hospital.down.portal" else "hospital.down.go")
		cardDist.Text = if far then "" else `{math.floor(d)}m`
		marker.Adornee = target
		marker.Enabled = not far
		markerCross.Position = UDim2.new(0.5, 0, 0, math.abs(math.sin(t * 4)) * -10)
		local foot = root.Position - Vector3.new(0, 2.6, 0)
		trailFrom.WorldPosition = foot
		trailTo.WorldPosition = Vector3.new(target.Position.X, foot.Y, target.Position.Z)
		trail.Enabled = not far and d > 10
		local w = 1.6 + math.sin(t * 5) * 0.25
		trail.Width0, trail.Width1 = w, w
	end)
end

return HospitalController
