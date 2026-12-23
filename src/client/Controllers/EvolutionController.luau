--!strict
-- Evolução física (Config/Evolution, TeamService.evolve). Fx "Evolve".
-- Dono: SEMPRE cutscene (pulável), que espera a luta e outras cenas acabarem; várias entram na fila.
--   1) câmera chega perto da forma antiga, "O quê? X está evoluindo!";
--   2) vira silhueta de luz e pisca entre a forma antiga e a nova, cada vez mais rápido, com
--      partículas sendo sugadas e um tom subindo;
--   3) clarão + tremor, forma nova revelada, onda, estrelas, fanfarra e faixa "EVOLUIU!";
--   4) câmera gira em volta da forma nova e devolve o controle.
-- Outros jogadores perto: brilho no mundo no companheiro. Só visual: o servidor já trocou o modelo.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Net = require(Shared.Net)
local Locale = require(Shared.Locale)
local CreatureVisual = require(script.Parent.Parent.Lib.CreatureVisual)
local FormFx = require(script.Parent.Parent.Lib.FormFx)
local Theme = require(script.Parent.Parent.UI.Theme)
local Build = require(script.Parent.Parent.UI.Build)
local Audio = require(script.Parent.Parent.Lib.Audio)
local Juice = require(script.Parent.Parent.Lib.Juice)
local VariantFx = require(script.Parent.Parent.Lib.VariantFx)
local StarFx = require(script.Parent.Parent.Lib.StarFx)
local NotifyController = require(script.Parent.NotifyController)
local MusicController = require(script.Parent.MusicController)

local localPlayer = Players.LocalPlayer
local rgb = Color3.fromRGB
local GLOW = rgb(150, 255, 200)
local WHITE = rgb(240, 255, 248)

local EvolutionController = {}
-- Até a cena acabar, o HUD mostra a forma antiga (sem estragar a surpresa): BattleController lê held().
EvolutionController.Released = require(Shared.Util.Signal).new()
local held: { [string]: number } = {}
function EvolutionController.held(id: string): number?
	return held[id]
end

local queue: { any } = {}
local running = false

local function stageName(to: number): string
	local st = Config.Evolution.Stages[to]
	return Locale.t(`evo.stage.{st and st.Id or "Filhote"}`)
end

local function followerOf(userId: number, id: string): Model?
	local root = workspace:FindFirstChild("Followers")
	local folder = root and root:FindFirstChild(tostring(userId))
	if folder then
		for _, m in folder:GetChildren() do
			if m:IsA("Model") and m:GetAttribute("CreatureId") == id and m.PrimaryPart then
				return m
			end
		end
	end
	return nil
end

local function setHidden(model: Model?, hidden: boolean)
	if not model then
		return
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") or d:IsA("Decal") then
			(d :: any).LocalTransparencyModifier = if hidden then 1 else 0
		end
	end
end

-- Faixa "EVOLUIU!" -------------------------------------------------------------------------------
local function banner(parent: Instance, name: string, stage: string)
	local holder = Build.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.24),
		Size = UDim2.fromOffset(680, 160),
		BackgroundTransparency = 1,
		ZIndex = 5,
		Parent = parent,
	})
	local glow = Build.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.45),
		Size = UDim2.new(1.3, 0, 0, 100),
		BackgroundColor3 = rgb(90, 230, 160),
		BackgroundTransparency = 0.35,
		ZIndex = 5,
		Parent = holder,
	}, {
		Build.new("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.3, 0.55),
				NumberSequenceKeypoint.new(0.5, 0.3),
				NumberSequenceKeypoint.new(0.7, 0.55),
				NumberSequenceKeypoint.new(1, 1),
			}),
		}),
	})
	local title = Build.text({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.4),
		Size = UDim2.new(1, 0, 0, 90),
		Text = Locale.t("evo.title"),
		TextColor3 = rgb(210, 255, 230),
		TextStrokeColor3 = rgb(10, 70, 45),
		TextStrokeTransparency = 0,
		MaxTextSize = 84,
		ZIndex = 6,
		Parent = holder,
	})
	Build.new("UIGradient", { Color = ColorSequence.new(WHITE, rgb(90, 230, 160)), Rotation = 90, Parent = title })
	local sub = Build.text({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.4, 48),
		Size = UDim2.new(1, 0, 0, 36),
		Text = Locale.t("evo.sub", { name = name, stage = stage }),
		TextStrokeTransparency = 0.3,
		MaxTextSize = 30,
		ZIndex = 6,
		Parent = holder,
	})
	local scale = Build.scaleOf(holder)
	scale.Scale = 0.2
	title.Rotation = -8
	TweenService:Create(scale, TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	TweenService:Create(title, TweenInfo.new(0.7, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out), { Rotation = 0 }):Play()
	glow.Size = UDim2.new(0, 0, 0, 100)
	TweenService:Create(glow, TweenInfo.new(0.45, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), { Size = UDim2.new(1.3, 0, 0, 100) }):Play()
end

-- Cutscene do dono --------------------------------------------------------------------------------
local function cinemaModel(payload: any, stage: number): Model
	local m = CreatureVisual.model(payload.Species, stage)
	CreatureVisual.applyVariants(m, payload.Species, payload.Element, payload.Size or "Normal", true)
	m.Name = "EvolveCinema"
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored, d.CanCollide, d.CanQuery, d.CanTouch = true, false, false, false
		end
	end
	pcall(StarFx.apply, m, payload.Stars or 1)
	return m
end

local function silhouette(m: Model): Highlight
	local h = Instance.new("Highlight")
	h.FillColor = WHITE
	h.OutlineColor = GLOW
	h.FillTransparency = 1
	h.OutlineTransparency = 1
	h.DepthMode = Enum.HighlightDepthMode.Occluded
	h.Parent = m
	return h
end

local function groundNear(): CFrame?
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return nil
	end
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	look = if look.Magnitude > 0.01 then look.Unit else Vector3.zAxis
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = { character :: Instance }
	for _, n in { "Followers", "Creatures", "Juice" } do
		local f = workspace:FindFirstChild(n)
		if f then
			table.insert(ignore, f)
		end
	end
	params.FilterDescendantsInstances = ignore
	local spot = root.Position + look * 9
	local hit = workspace:Raycast(spot + Vector3.yAxis * 12, Vector3.yAxis * -40, params)
	local ground = if hit then hit.Position else spot - Vector3.yAxis * 3
	-- A criatura olha para o jogador.
	return CFrame.lookAt(ground, Vector3.new(root.Position.X, ground.Y, root.Position.Z))
end

local function playCinema(payload: any)
	local name = VariantFx.name(payload.Species, payload.Element)
	local stage = stageName(payload.To)
	local base = groundNear()
	if not base then
		NotifyController.show(Locale.t("evo.notify", { name = name, stage = stage }), "success")
		return
	end
	local camera = workspace.CurrentCamera
	local cleanup: { () -> () } = {}
	local skipped = false
	local done = false

	-- Esconde HUD/CoreGui, trava o boneco, abaixa a música.
	local gui = localPlayer:WaitForChild("PlayerGui")
	for _, screen in gui:GetChildren() do
		if screen:IsA("ScreenGui") and screen.Enabled and screen.Name ~= "JuiceOverlay" then
			screen.Enabled = false
			table.insert(cleanup, function()
				screen.Enabled = true
			end)
		end
	end
	local core: { [Enum.CoreGuiType]: boolean } = {}
	for _, kind in Enum.CoreGuiType:GetEnumItems() do
		if kind ~= Enum.CoreGuiType.All then
			core[kind] = StarterGui:GetCoreGuiEnabled(kind)
		end
	end
	pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.All, false)
	table.insert(cleanup, function()
		for kind, on in core do
			pcall(StarterGui.SetCoreGuiEnabled, StarterGui, kind, on)
		end
	end)
	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if humanoid then
		humanoid:Move(Vector3.zero)
	end
	if root then
		root.AssemblyLinearVelocity = Vector3.zero
		root.Anchored = true
		table.insert(cleanup, function()
			if root.Parent then
				root.Anchored = false
			end
		end)
	end
	MusicController.duck(true)
	localPlayer:SetAttribute("Cinema", true)
	table.insert(cleanup, function()
		MusicController.duck(false)
		localPlayer:SetAttribute("Cinema", nil)
	end)

	-- O companheiro real (já com o modelo novo) some durante a cena.
	local follower = followerOf(payload.UserId, payload.CreatureId)
	setHidden(follower, true)
	table.insert(cleanup, function()
		setHidden(followerOf(payload.UserId, payload.CreatureId), false)
	end)

	-- Formas antiga e nova no mesmo lugar.
	local fx = Juice.folder()
	local old = cinemaModel(payload, payload.From or 1)
	local new = cinemaModel(payload, payload.To)
	old:PivotTo(base)
	new:PivotTo(base)
	old.Parent = fx
	local oldH, newH = silhouette(old), silhouette(new)
	local oldScale, newScale = old:GetScale(), new:GetScale()
	table.insert(cleanup, function()
		old:Destroy()
		new:Destroy()
	end)
	local _, newSize = new:GetBoundingBox()
	local _, oldSize = old:GetBoundingBox()
	local h = math.max(newSize.Y, oldSize.Y, 2)
	local center = base.Position + Vector3.yAxis * h * 0.5
	local span = math.max(newSize.X, newSize.Z, oldSize.X, oldSize.Z)
	local dist = math.max(7, h * 1.95, span * 1.32)

	-- Luz própria na criatura (o mundo vai escurecer).
	local lamp = Instance.new("Part")
	lamp.Anchored, lamp.CanCollide, lamp.CanQuery, lamp.CanTouch = true, false, false, false
	lamp.Transparency = 1
	lamp.Size = Vector3.one
	lamp.CFrame = CFrame.new(center + Vector3.yAxis * h)
	lamp.Parent = fx
	local light = Instance.new("PointLight")
	light.Color = GLOW
	light.Range = h * 4 + 8
	light.Brightness = 0
	light.Parent = lamp
	-- Partículas de luz sendo sugadas para a criatura.
	local motes = Instance.new("ParticleEmitter")
	motes.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	motes.Color = ColorSequence.new(WHITE, GLOW)
	motes.LightEmission = 1
	motes.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	motes.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0), NumberSequenceKeypoint.new(1, 0.2) })
	motes.Lifetime = NumberRange.new(0.9, 1.3)
	motes.Speed = NumberRange.new(-h * 3.2)
	motes.SpreadAngle = Vector2.new(180, 180)
	motes.Rate = 0
	motes.Parent = lamp
	lamp.CFrame = CFrame.new(center)
	table.insert(cleanup, function()
		lamp:Destroy()
	end)

	-- O mundo escurece e perde a cor (só neste cliente).
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "EvolveGrade"
	grade.Parent = Lighting
	table.insert(cleanup, function()
		grade:Destroy()
	end)
	local function gradeTo(t: number, props: { [string]: any })
		TweenService:Create(grade, TweenInfo.new(t, Enum.EasingStyle.Sine), props):Play()
	end

	-- Tela: tarjas, legenda e Pular.
	local screen = Build.new("ScreenGui", {
		Name = "EvolveCinema",
		ResetOnSpawn = false,
		DisplayOrder = 40,
		IgnoreGuiInset = true,
		Parent = gui,
	})
	table.insert(cleanup, function()
		screen:Destroy()
	end)
	for _, y in { 0, 1 } do
		local bar = Build.new("Frame", {
			AnchorPoint = Vector2.new(0, y),
			Position = UDim2.fromScale(0, y),
			Size = UDim2.new(1, 0, 0, 0),
			BackgroundColor3 = Color3.new(0, 0, 0),
			BorderSizePixel = 0,
			Parent = screen,
		})
		TweenService:Create(bar, TweenInfo.new(0.6, Enum.EasingStyle.Quart), { Size = UDim2.new(1, 0, 0.12, 0) }):Play()
	end
	local caption = Build.text({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.94),
		Size = UDim2.new(0.8, 0, 0, 42),
		Text = "",
		TextStrokeTransparency = 0.4,
		MaxTextSize = 34,
		ZIndex = 3,
		Parent = screen,
	})
	local skip = Build.button({
		Name = "Skip",
		Text = Locale.t("evo.skip"),
		Color = Theme.Info,
		Size = UDim2.fromOffset(130, 44),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -28, 0.94, 0),
		TextSize = 22,
		Parent = screen,
	}, function()
		skipped = true
	end)
	skip.ZIndex = 4
	-- Legenda letra a letra.
	local function say(text: string)
		task.spawn(function()
			for i = 1, utf8.len(text) or #text do
				if not caption.Parent then
					return
				end
				caption.Text = string.sub(text, 1, (utf8.offset(text, i + 1) or (#text + 1)) - 1)
				task.wait(0.03)
			end
		end)
	end

	-- Câmera + tremor da criatura num laço só.
	local prevType = camera.CameraType
	Juice.fovHold(70)
	camera.CameraType = Enum.CameraType.Scriptable
	table.insert(cleanup, function()
		camera.CameraType = if prevType == Enum.CameraType.Scriptable then Enum.CameraType.Custom else prevType
		Juice.fovHold(nil)
	end)
	local facing = base.LookVector
	local t0 = os.clock()
	local orbit = 0
	local push = 0 -- 0 = longe, 1 = colado (tensão)
	local tremble = 0 -- tremor da criatura (studs)
	local camShake = 0
	local fov = 70
	local camConn = RunService.RenderStepped:Connect(function(dt)
		local t = os.clock() - t0
		local approach = 1 - (1 - math.min(1, t / 1.6)) ^ 3
		orbit += dt * (0.1 + push * 0.25)
		-- A órbita desacelera em três quartos de frente. Evita terminar
		-- atrás do Runan ou atravessar o Domador ao voltar do clarão.
		local angle = .52 + .63*math.exp(-orbit)
		local dir = CFrame.Angles(0,angle,0):VectorToWorldSpace(facing)
		local d = dist * (1.6 - 0.6 * approach) * (1 - 0.22 * push)
		local pos = center + dir * d + Vector3.yAxis * (h * 0.3 + 1.2)
		local jitter = if camShake > 0 then Vector3.new(math.random() - 0.5, math.random() - 0.5, 0) * camShake else Vector3.zero
		camera.CFrame = CFrame.lookAt(pos, center + Vector3.yAxis*h*.105) * CFrame.new(jitter)
		Juice.fovHold(fov)
		local off = if tremble > 0 then CFrame.new((math.random() - 0.5) * tremble, 0, (math.random() - 0.5) * tremble) else CFrame.identity
		old:PivotTo(base * off)
		new:PivotTo(base * off)
	end)
	table.insert(cleanup, function()
		camConn:Disconnect()
	end)

	-- Espera que acaba cedo se o jogador pular.
	local function hold(seconds: number): boolean
		local untilT = os.clock() + seconds
		while os.clock() < untilT do
			if skipped then
				return false
			end
			RunService.RenderStepped:Wait()
		end
		return true
	end

	-- Revelação: clarão, a cor volta devagar mostrando a forma nova.
	local function reveal()
		old.Parent = nil
		new:ScaleTo(newScale)
		new.Parent = fx
		FormFx.preview(new)
		tremble, camShake, push, fov = 0, 0, 0.35, 62
		motes.Rate = 0
		newH.FillTransparency, newH.OutlineTransparency = 0, 0
		TweenService:Create(newH, TweenInfo.new(1.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { FillTransparency = 1, OutlineTransparency = 1 }):Play()
		grade.Brightness, grade.Saturation, grade.TintColor = 0.6, 0.2, Color3.new(1, 1, 1)
		gradeTo(1.4, { Brightness = 0, Saturation = 0, Contrast = 0 })
		TweenService:Create(light, TweenInfo.new(1.4), { Brightness = 0 }):Play()
		local at = base.Position
		Juice.flash(WHITE, 1)
		Juice.shake(0.55)
		Juice.shockwave(at + Vector3.yAxis * 0.2, GLOW, 20)
		Juice.burst(center, Theme.Gold, 40, "star", 1.6)
		Juice.burst(center, GLOW, 30, "spark", 1.5)
		Juice.column(at, 26, GLOW, math.max(3, h))
		Audio.play("Fanfare", { volume = 0.9 })
		Audio.play("EggReveal", { volume = 1 })
		Audio.play("LevelUp", { volume = 0.85, pitch = 1.1 })
		banner(screen, name, stage)
		caption.Text = ""
		say(Locale.t("evo.sub", { name = name, stage = stage }))
		skip.Visible = false
	end

	local ok = pcall(function()
		-- 1) "O quê?": o mundo escurece, a criatura treme.
		gradeTo(1.6, { Brightness = -0.18, Saturation = -0.7, Contrast = 0.15, TintColor = rgb(205, 225, 255) })
		say(Locale.t("evo.start", { name = name }))
		Audio.play("EggShimmer", { volume = 0.8 })
		if not hold(1.2) then return end
		tremble = 0.12
		if not hold(1.0) then return end
		-- 2) Vira luz: silhueta branca, partículas sugadas, luz própria.
		TweenService:Create(oldH, TweenInfo.new(1.1, Enum.EasingStyle.Quad), { FillTransparency = 0, OutlineTransparency = 0 }):Play()
		TweenService:Create(light, TweenInfo.new(1.1), { Brightness = 4 }):Play()
		gradeTo(1.1, { Brightness = -0.32, Saturation = -1 })
		motes.Rate = 40
		Audio.play("EggRise", { volume = 0.9 })
		tremble, push, fov = 0.05, 0.25, 64
		if not hold(1.3) then return end
		-- 3) Muda de forma ao vivo: as silhuetas trocam, cada uma "inflando" ao entrar, cada vez mais rápido.
		newH.FillTransparency, newH.OutlineTransparency = 0, 0
		motes.Rate = 90
		local gap, pitch, showingNew = 0.6, 0.75, false
		while gap > 0.045 do
			showingNew = not showingNew
			local inModel, inScale = (if showingNew then new else old), (if showingNew then newScale else oldScale)
			old.Parent = if showingNew then nil else fx
			new.Parent = if showingNew then fx else nil
			inModel:ScaleTo(inScale * 0.82)
			local born = os.clock()
			local life = math.min(gap, 0.25)
			task.spawn(function()
				while inModel.Parent and os.clock() - born < life do
					local a = (os.clock() - born) / life
					inModel:ScaleTo(inScale * (0.82 + 0.18 * TweenService:GetValue(a, Enum.EasingStyle.Back, Enum.EasingDirection.Out)))
					RunService.RenderStepped:Wait()
				end
				inModel:ScaleTo(inScale)
			end)
			Audio.play("Sparkle", { volume = 0.5, pitch = pitch })
			Juice.burst(center, WHITE, 5, "spark", 0.8)
			pitch = math.min(2.2, pitch + 0.07)
			local k = 1 - gap / 0.6 -- 0 → 1 conforme acelera
			push, fov = 0.25 + 0.75 * k, 64 - 10 * k
			camShake, tremble = 0.05 + 0.25 * k, 0.05 + 0.15 * k
			light.Brightness = 4 + 4 * k
			if not hold(gap) then return end
			gap *= 0.86
		end
		-- Clímax: a forma nova segura, tudo treme, tudo branco.
		old.Parent, new.Parent = nil, fx
		new:ScaleTo(newScale)
		camShake, tremble = 0.4, 0.25
		gradeTo(0.5, { Brightness = 0.35 })
		Audio.play("EggRise", { volume = 1, pitch = 1.4 })
		if not hold(0.6) then return end
		-- 4) Revelação.
		reveal()
		done = true
		hold(4.2)
	end)
	if not ok or (skipped and not done) then
		-- Pulou: mostra a forma nova num instante antes de devolver o controle.
		if not done then
			reveal()
			done = true
			task.wait(1.4)
		end
	end
	for i = #cleanup, 1, -1 do
		pcall(cleanup[i])
	end
end

-- Outros jogadores (e quem já está em cena): brilho no companheiro, no mundo.
local function playWorld(payload: any)
	local model: Model? = nil
	local deadline = os.clock() + 3
	repeat
		model = followerOf(payload.UserId, payload.CreatureId)
		if not model then
			task.wait(0.1)
		end
	until model or os.clock() > deadline
	if not model then
		return
	end
	local pos = model:GetPivot().Position
	if (workspace.CurrentCamera.CFrame.Position - pos).Magnitude > 160 then
		return
	end
	Juice.column(pos, 14, GLOW, 3)
	Juice.shockwave(pos + Vector3.yAxis * 0.2, GLOW, 12)
	Juice.burst(pos + Vector3.yAxis * 2, Theme.Gold, 22, "star", 1.2)
	Juice.worldText(pos + Vector3.yAxis * 6, stageName(payload.To), GLOW, 40)
	Audio.playAt("LevelUp", pos, { volume = 0.5, pitch = 1.08 })
end

-- Fila do dono: espera sair da luta, de outra cena e de painéis antes de começar.
local function busy(): boolean
	if localPlayer:GetAttribute("BattleTarget") ~= nil or localPlayer:GetAttribute("Cinema") then
		return true
	end
	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return not humanoid or humanoid.Health <= 0
end

local function pump()
	if running then
		return
	end
	running = true
	task.spawn(function()
		while #queue > 0 do
			-- Deixa a vitória/domação terminar antes (e espera a luta acabar).
			task.wait(1.2)
			while busy() do
				task.wait(0.5)
			end
			local payload = table.remove(queue, 1)
			local ok, err = pcall(playCinema, payload)
			if not ok then
				warn("[RunanTamers:Evolution]", err)
				localPlayer:SetAttribute("Cinema", nil)
				setHidden(followerOf(payload.UserId, payload.CreatureId), false)
			end
			held[payload.CreatureId] = nil
			EvolutionController.Released:Fire()
		end
		running = false
	end)
end

function EvolutionController.Start()
	Net.event("Fx").OnClientEvent:Connect(function(name: string, payload: any)
		if name ~= "Evolve" or type(payload) ~= "table" then
			return
		end
		if payload.UserId == localPlayer.UserId then
			table.insert(queue, payload)
			held[payload.CreatureId] = payload.From or 1
			-- O companheiro já virou a forma nova no servidor: some até a cena revelar.
			task.spawn(function()
				local t = os.clock()
				repeat
					local m = followerOf(payload.UserId, payload.CreatureId)
					if m then
						setHidden(m, true)
						return
					end
					task.wait(0.1)
				until os.clock() - t > 3
			end)
			pump()
		elseif not payload.Quiet then
			task.spawn(playWorld, payload)
		end
	end)
end

return EvolutionController
