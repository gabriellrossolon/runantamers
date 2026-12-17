--!strict
-- Tutorial curto (GDD §19): chocar o ovo inicial → domar → levar a nova criatura ao time → comprar comida.
-- Passo derivado do estado do servidor (Stats/Equipped). Só cliente; nunca altera economia.
-- Onboarding: cartão de boas-vindas, banner com o objetivo, seta 3D com distância e trilha
-- brilhante no chão do jogador até o alvo. Na floresta, o alvo vira a criatura livre mais próxima.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Locale = require(Shared.Locale)
local Theme = require(script.Parent.Parent.UI.Theme)
local Build = require(script.Parent.Parent.UI.Build)
local Audio = require(script.Parent.Parent.Lib.Audio)
local Juice = require(script.Parent.Parent.Lib.Juice)
local StateController = require(script.Parent.StateController)
local HudController = require(script.Parent.HudController)

local TutorialController = {}

local RESOLVE_INTERVAL = 0.2
local ARRIVED_DISTANCE = 7
local TRAIL_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"

local localPlayer = Players.LocalPlayer
local banner: Frame
local bannerText: TextLabel
local stepLabel: TextLabel
local marker: BillboardGui
local markerDist: TextLabel
local markerTarget: BasePart? = nil
local trail: Beam
local trailFrom: Attachment
local trailTo: Attachment
local welcomeGui: ScreenGui
local currentStep = -1
local bannerKey = ""
local welcomeOpen = false

-- Passos internos: EGG chocar o ovo no altar · 1 domar (provocar, lutar, alimentar) ·
-- 2 levar a nova criatura ao time · 3 comprar comida. O ovo vem primeiro na tela (1/4).
local STEPS = 4
local EGG = 4
local function shownNumber(step: number): number
	return if step == EGG then 1 else step + 1
end
local function stepKey(step: number): string
	return if step == EGG then "tut.egg" else `tut.{step}`
end
local function stepFor(data: any): number
	if data.Starter == "Egg" then
		return EGG
	end
	local count = 0
	for _ in data.Creatures do
		count += 1
	end
	if (data.Stats.Captures or 0) == 0 then
		return 1
	elseif #data.Equipped < 2 and count > #data.Equipped then
		return 2
	elseif (data.Stats.Bought or 0) == 0 then
		return 3
	end
	return 0
end

local function forest(): Instance?
	return workspace.World.Biomes:FindFirstChild("Forest")
end

local function inForest(position: Vector3): boolean
	local f = forest()
	local ground = f and f:FindFirstChild("Ground") :: BasePart?
	if not ground then
		return false
	end
	local p = ground.CFrame:PointToObjectSpace(position)
	return math.abs(p.X) < ground.Size.X / 2 and math.abs(p.Z) < ground.Size.Z / 2
end

local function nearestFreeCreature(position: Vector3): BasePart?
	local best: BasePart? = nil
	local bestDist = math.huge
	for _, model in CollectionService:GetTagged("WildCreature") do
		if model:IsA("Model") and model.PrimaryPart and model:GetAttribute("ReservedBy") == nil and model:IsDescendantOf(workspace) then
			local d = (model.PrimaryPart.Position - position).Magnitude
			if d < bestDist then
				bestDist = d
				best = model.PrimaryPart
			end
		end
	end
	return best
end

-- Alvo do passo atual + chave do texto do banner.
local function resolve(step: number, position: Vector3): (BasePart?, string)
	if step == EGG then
		-- O ovo reservado fica no altar, no centro da praça da vila.
		if localPlayer:GetAttribute("World") ~= "Hub" then
			local portal = workspace.World:FindFirstChild("Portal_Hub", true)
			return portal and portal:FindFirstChild("Gate") :: BasePart?, "tut.back"
		end
		local hub = workspace.World:FindFirstChild("Hub")
		local altar = hub and hub:FindFirstChild("Altar", true)
		local part = altar and (if altar:IsA("BasePart") then altar else altar:FindFirstChildWhichIsA("BasePart", true))
		return part :: BasePart?, "tut.egg"
	elseif step == 1 and localPlayer:GetAttribute("World") ~= "Forest" then
		-- No hub: primeiro, o portal da Floresta.
		local portal = workspace.World:FindFirstChild("Portal_Forest", true)
		return portal and portal:FindFirstChild("Gate") :: BasePart?, "tut.0"
	elseif step == 2 or step == 3 then
		-- Time no Estábulo (Tratador) e comida no Mercado (Mercadora), na vila.
		local kind = if step == 2 then "Stable" else "Market"
		if localPlayer:GetAttribute("World") ~= "Hub" then
			local portal = workspace.World:FindFirstChild("Portal_Hub", true)
			return portal and portal:FindFirstChild("Gate") :: BasePart?, "tut.back"
		end
		for _, npc in CollectionService:GetTagged("NPC") do
			if npc:GetAttribute("NpcKind") == kind then
				return npc:FindFirstChild("HumanoidRootPart") :: BasePart?, `tut.{step}`
			end
		end
		return nil, `tut.{step}`
	elseif step == 1 then
		-- Em batalha: guia para esperar o atordoamento e depois Domar.
		local battleId = localPlayer:GetAttribute("BattleTarget") :: string?
		for _, model in CollectionService:GetTagged("WildCreature") do
			if model:IsA("Model") and model.PrimaryPart and model:GetAttribute("ReservedBy") == localPlayer.UserId then
				if model:GetAttribute("Stunned") then
					return model.PrimaryPart, "tut.1d"
				elseif battleId and model:GetAttribute("SpawnId") == battleId then
					return model.PrimaryPart, "tut.1c"
				end
			end
		end
		if inForest(position) then
			local creature = nearestFreeCreature(position)
			if creature then
				return creature, "tut.1b"
			end
		end
		local f = forest()
		return f and f:FindFirstChild("GateTop") :: BasePart?, "tut.1"
	end
	return nil, `tut.{step}`
end

local function setBannerKey(key: string, animate: boolean)
	if key == bannerKey then
		return
	end
	bannerKey = key
	bannerText.Text = Locale.t(key)
	if animate and banner.Visible then
		Build.pop(banner, 0.15)
		Audio.play("Sparkle", { pitch = 1.2 })
	end
end

local function showBanner(step: number)
	banner.Visible = true
	stepLabel.Text = `{shownNumber(step)}/{STEPS}`
	local scale = Build.scaleOf(banner)
	scale.Scale = 0.5
	TweenService:Create(scale, Theme.Ease.Pop, { Scale = 1 }):Play()
end

-- Cartão de boas-vindas: 3 linhas que entram uma a uma e botão "Bora!".
local function openWelcome(onClosed: () -> ())
	welcomeOpen = true
	welcomeGui.Enabled = true
	local dim = welcomeGui:FindFirstChild("Dim") :: Frame
	local card = dim:FindFirstChild("Card") :: Frame
	local rows = card:FindFirstChild("Rows") :: Frame
	local go = card:FindFirstChild("Go") :: TextButton

	dim.BackgroundTransparency = 1
	TweenService:Create(dim, Theme.Ease.Smooth, { BackgroundTransparency = 0.45 }):Play()
	local scale = Build.scaleOf(card)
	scale.Scale = 0.3
	TweenService:Create(scale, TweenInfo.new(0.6, Enum.EasingStyle.Elastic), { Scale = 1 }):Play()
	Audio.play("PanelOpen")

	for _, row in rows:GetChildren() do
		if row:IsA("Frame") then
			Build.scaleOf(row).Scale = 0
		end
	end
	go.Visible = false
	task.spawn(function()
		for i = 1, 3 do
			task.wait(0.28)
			local row = rows:FindFirstChild(`Row{i}`) :: Frame?
			if row and welcomeOpen then
				TweenService:Create(Build.scaleOf(row), Theme.Ease.Pop, { Scale = 1 }):Play()
				Audio.play("Sparkle", { pitch = 0.9 + i * 0.15 })
			end
		end
		task.wait(0.25)
		if welcomeOpen then
			go.Visible = true
			Build.pop(go, 0.4)
		end
	end)

	local conn: RBXScriptConnection
	conn = go.Activated:Connect(function()
		conn:Disconnect()
		welcomeOpen = false
		Audio.play("Fanfare")
		Juice.flash(Theme.Gold, 0.25)
		local character = localPlayer.Character
		if character then
			Juice.burst(character:GetPivot().Position + Vector3.new(0, 3, 0), Theme.Gold, 36, "confetti")
		end
		TweenService:Create(dim, Theme.Ease.Quick, { BackgroundTransparency = 1 }):Play()
		local out = TweenService:Create(scale, Theme.Ease.In, { Scale = 0 })
		out.Completed:Once(function()
			welcomeGui.Enabled = false
		end)
		out:Play()
		onClosed()
	end)
end

local function apply(step: number)
	if step == currentStep then
		return
	end
	local previous = currentStep
	currentStep = step

	markerTarget = nil -- resolvido no loop (streaming/atributos podem chegar depois)
	bannerKey = ""

	if step == 0 then
		if previous > 0 then
			Audio.play("Fanfare")
			Juice.burst((localPlayer.Character and localPlayer.Character:GetPivot().Position or Vector3.zero) + Vector3.new(0, 4, 0), Theme.Gold, 40, "confetti")
			local NotifyController = require(script.Parent.NotifyController) :: any
			NotifyController.show(Locale.t("n.tutorialDone"), "reward")
		end
		if banner.Visible then
			local t = TweenService:Create(Build.scaleOf(banner), Theme.Ease.In, { Scale = 0 })
			t.Completed:Once(function()
				if currentStep == 0 then
					banner.Visible = false
				end
			end)
			t:Play()
		end
		return
	end

	setBannerKey(stepKey(step), false)
	-- Boas-vindas no primeiro passo pendente ao entrar (ovo, ou domar para quem já chocou).
	local first = (step == EGG and previous ~= EGG) or (step == 1 and previous == -1)
	if first and not welcomeOpen then
		banner.Visible = false
		openWelcome(function()
			if currentStep > 0 then
				showBanner(currentStep)
			end
		end)
		return
	end
	if not welcomeOpen then
		showBanner(step)
		if previous > 0 then
			Audio.play("Sparkle")
		end
	end
end

local function buildWelcome(parent: Instance)
	welcomeGui = Build.new("ScreenGui", {
		Name = "Welcome",
		ResetOnSpawn = false,
		DisplayOrder = 40, -- acima dos toasts (30), abaixo do flash (50)
		IgnoreGuiInset = true,
		Enabled = false,
		Parent = parent,
	})
	welcomeGui:SetAttribute("NeedsCursor", true)
	local dim = Build.new("Frame", {
		Name = "Dim",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 1,
		Parent = welcomeGui,
	})
	local card = Build.new("Frame", {
		Name = "Card",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(0.9, 0, 0, 360),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Parent = dim,
	}, {
		Build.corner(Theme.Corner),
		Build.gradient(Theme.BgLight, Theme.Bg),
		Build.stroke(Theme.Stroke, 4),
		Build.new("UISizeConstraint", { MaxSize = Vector2.new(480, 360) }),
	})
	Build.text({
		Name = "Title",
		Size = UDim2.new(1, -30, 0, 50),
		Position = UDim2.fromOffset(15, 14),
		Text = Locale.t("welcome.title"),
		TextColor3 = Theme.Gold,
		MaxTextSize = 40,
		Parent = card,
	})
	local rows = Build.new("Frame", {
		Name = "Rows",
		Position = UDim2.fromOffset(20, 76),
		Size = UDim2.new(1, -40, 0, 186),
		BackgroundTransparency = 1,
		Parent = card,
	}, { Build.list(Enum.FillDirection.Vertical, 10, Enum.HorizontalAlignment.Center) })
	local icons = { "😤", "🍯", "🐾" }
	for i = 1, 3 do
		local row = Build.new("Frame", {
			Name = `Row{i}`,
			LayoutOrder = i,
			Size = UDim2.new(1, 0, 0, 54),
			BackgroundColor3 = Theme.BgDark,
			BackgroundTransparency = 0.25,
			Parent = rows,
		}, { Build.corner(Theme.CornerSmall) })
		Build.text({ Name = "Icon", Size = UDim2.fromOffset(46, 46), Position = UDim2.fromOffset(6, 4), Text = icons[i], MaxTextSize = 34, Parent = row })
		Build.text({
			Name = "Text",
			Size = UDim2.new(1, -66, 1, -10),
			Position = UDim2.fromOffset(58, 5),
			Text = Locale.t(`welcome.{i}`),
			TextXAlignment = Enum.TextXAlignment.Left,
			MaxTextSize = 24,
			Parent = row,
		})
	end
	Build.button({
		Name = "Go",
		Text = Locale.t("welcome.go"),
		Color = Theme.Good,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -18),
		Size = UDim2.fromOffset(200, 60),
		TextSize = 34,
		Parent = card,
	})
end

function TutorialController.Init()
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local gui = Build.new("ScreenGui", {
		Name = "Tutorial",
		ResetOnSpawn = false,
		DisplayOrder = 4,
		Parent = playerGui,
	})
	banner = Build.new("Frame", {
		Name = "Banner",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -22),
		Size = UDim2.new(0.55, 0, 0, 46),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Visible = false,
		Parent = gui,
	}, {
		Build.corner(UDim.new(0, 12)),
		Build.gradient(Color3.fromRGB(36,50,75),Color3.fromRGB(14,22,38)),
		Build.stroke(Theme.Gold, 1.4),
		Build.new("UISizeConstraint", { MaxSize = Vector2.new(480, 46) }),
	})
	stepLabel = Build.text({
		Name = "Step",
		Size = UDim2.fromOffset(56, 34),
		Position = UDim2.fromOffset(8, 6),
		TextColor3 = Theme.Gold,
		TextStrokeTransparency = 1,
		MaxTextSize = 18,
		Parent = banner,
	})
	bannerText = Build.text({
		Name = "Text",
		Size = UDim2.new(1, -76, 1, -10),
		Position = UDim2.fromOffset(66, 5),
		TextColor3 = Theme.Text,
		TextStrokeTransparency = 1,
		TextXAlignment = Enum.TextXAlignment.Left,
		MaxTextSize = 17,
		Parent = banner,
	})

	marker = Build.new("BillboardGui", {
		Name = "TutorialMarker",
		Size = UDim2.fromOffset(90, 110),
		StudsOffset = Vector3.new(0, 6, 0),
		AlwaysOnTop = true,
		LightInfluence = 0,
		Enabled = false,
		ResetOnSpawn = false,
		Parent = playerGui,
	})
	local arrow = Build.text({ Name = "Arrow", Size = UDim2.new(1, 0, 0, 70), Text = "⬇", TextColor3 = Theme.Gold, TextStrokeTransparency = 0, MaxTextSize = 70, Parent = marker })
	markerDist = Build.text({ Name = "Dist", Position = UDim2.fromOffset(0, 72), Size = UDim2.new(1, 0, 0, 30), MaxTextSize = 24, Parent = marker })

	-- Trilha: Beam com brilhos correndo do pé do jogador até o alvo.
	trailTo = Build.new("Attachment", { Name = "TutorialTrailTo", Parent = workspace.Terrain })
	trailFrom = Build.new("Attachment", { Name = "TutorialTrailFrom", Parent = workspace.Terrain })
	trail = Build.new("Beam", {
		Name = "TutorialTrail",
		Attachment0 = trailFrom,
		Attachment1 = trailTo,
		Texture = TRAIL_TEXTURE,
		TextureMode = Enum.TextureMode.Static,
		TextureLength = 3,
		TextureSpeed = 1.2,
		Width0 = 1.8,
		Width1 = 1.8,
		FaceCamera = true,
		LightEmission = 1,
		LightInfluence = 0,
		Segments = 40,
		Color = ColorSequence.new(Theme.Gold, Color3.fromRGB(255, 250, 200)),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.9),
			NumberSequenceKeypoint.new(0.12, 0.15),
			NumberSequenceKeypoint.new(1, 0.1),
		}),
		Enabled = false,
		Parent = workspace.Terrain,
	})

	local function arrange()
		gui.Enabled = localPlayer:GetAttribute("BattleTarget") == nil
		local small = gui.AbsoluteSize.X < 850
		banner.Size = UDim2.new(if small then .66 else .52, 0, 0, 46)
		banner.Position = UDim2.new(.5, 0, 1, if gui.AbsoluteSize.X < 540 then -130 else -16)
	end
	localPlayer:GetAttributeChangedSignal("BattleTarget"):Connect(arrange)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(arrange)
	arrange()
	buildWelcome(playerGui)

	local accumulator = RESOLVE_INTERVAL
	RunService.PreRender:Connect(function(dt)
		local character = localPlayer.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if currentStep <= 0 or welcomeOpen or not root or localPlayer:GetAttribute("Cinema") then
			marker.Enabled = false
			trail.Enabled = false
			return
		end

		accumulator += dt
		if accumulator >= RESOLVE_INTERVAL or (markerTarget and not markerTarget:IsDescendantOf(workspace)) then
			accumulator = 0
			local target, key = resolve(currentStep, root.Position)
			if target ~= markerTarget then
				markerTarget = target
				marker.Adornee = target
				if target then
					Build.pop(arrow, 0.4)
				end
			end
			setBannerKey(key, true)
		end

		local target = markerTarget
		marker.Enabled = target ~= nil
		if not target then
			trail.Enabled = false
			return
		end
		local t = os.clock()
		arrow.Position = UDim2.fromOffset(0, math.abs(math.sin(t * 4)) * -14)
		local d = (root.Position - target.Position).Magnitude
		markerDist.Text = `{math.floor(d)}m`

		-- Trilha rente ao chão (altura do pé), some quando o jogador chega.
		local foot = root.Position - Vector3.new(0, 2.6, 0)
		trailFrom.WorldPosition = foot
		trailTo.WorldPosition = Vector3.new(target.Position.X, foot.Y, target.Position.Z)
		trail.Enabled = d > ARRIVED_DISTANCE
		-- Pulso suave de largura para a trilha "respirar".
		local w = 1.6 + math.sin(t * 5) * 0.25
		trail.Width0 = w
		trail.Width1 = w
	end)

	Locale.Changed:Connect(function()
		if bannerKey ~= "" then
			bannerText.Text = Locale.t(bannerKey)
		end
		local card = (welcomeGui :: any).Dim.Card
		card.Title.Text = Locale.t("welcome.title")
		for i = 1, 3 do
			card.Rows[`Row{i}`].Text.Text = Locale.t(`welcome.{i}`)
		end
		card.Go.Text = Locale.t("welcome.go")
	end)
end

function TutorialController.Start()
	StateController.Changed:Connect(function(data)
		apply(stepFor(data))
	end)
end

return TutorialController
