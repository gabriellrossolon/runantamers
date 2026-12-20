--!strict
-- Vida do Domador no cliente (só visual; a vida mora no TamerService, chega pelos atributos
-- TamerHp / TamerMaxHp / TamerDown do Player).
--  * Cartão junto ao time, com: rosto do jogador, nome, vida.
--    Aparece em luta ou quando falta vida; some sozinha cheia e fora de luta.
--  * Dano: a barra treme, o rastro branco desce devagar, a moldura pisca. Vida baixa: bordas
--    vermelhas pulsando como batimento.
--  * Desmaio: animação de queda, câmera sobe devagar, cor some, tela escurece com "Você desmaiou!",
--    o Gold perdido e "Voltando para a cidade..."; na volta, a tela clareia com brilho.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")
local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Net = require(Shared.Net)
local Locale = require(Shared.Locale)
local Format = require(Shared.Util.Format)
local Theme = require(script.Parent.Parent.UI.Theme)
local Build = require(script.Parent.Parent.UI.Build)
local Art = require(script.Parent.Parent.UI.Art)
local Audio = require(script.Parent.Parent.Lib.Audio)
local Juice = require(script.Parent.Parent.Lib.Juice)
local MusicController = require(script.Parent.MusicController)

local TamerController = {}

local localPlayer = Players.LocalPlayer
local rgb = Color3.fromRGB
local GOOD_TOP, GOOD_BOTTOM = rgb(120, 230, 120), rgb(46, 160, 78)
local LOW_TOP, LOW_BOTTOM = rgb(255, 120, 110), rgb(190, 40, 60)
local LOW = 0.3

local gui: ScreenGui
local holder: CanvasGroup
local fill: Frame
local fillGradient: UIGradient
local ghost: Frame
local hpText: TextLabel
local skin: ImageLabel -- moldura do painel (pisca vermelha no dano)
local vignette: Frame
local shownHp = -1
local visibleNow = false
local lastHurt = -math.huge
local hurtPower = 0
local dying = false

local function hpFraction(): (number, number, number)
	local max = (localPlayer:GetAttribute("TamerMaxHp") :: number?) or Config.Tamer.MaxHp
	local hp = (localPlayer:GetAttribute("TamerHp") :: number?) or max
	return math.clamp(hp / math.max(max, 1), 0, 1), hp, max
end

-- Barra pequena em cima da cabeça do Domador: a vida fica perto da luta, não só no rodapé.
local headBar: BillboardGui? = nil
local headFill: Frame? = nil
local headGhost: Frame? = nil
local function buildHeadBar(character: Model)
	if headBar then headBar:Destroy() end
	local head = character:WaitForChild("Head", 5) :: BasePart?
	if not head then return end
	local bb = Instance.new("BillboardGui")
	bb.Name = "TamerHpTag"
	bb.Size = UDim2.fromOffset(96, 10)
	bb.StudsOffset = Vector3.new(0, 2.1, 0)
	bb.LightInfluence = 0
	bb.AlwaysOnTop = true
	bb.MaxDistance = 80
	bb.Enabled = visibleNow
	bb.Adornee = head
	local back = Instance.new("Frame")
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = rgb(25, 20, 35)
	back.BorderSizePixel = 0
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = back
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.new(0, 0, 0)
	stroke.Thickness = 1.5
	stroke.Parent = back
	local g = Instance.new("Frame")
	g.Size = UDim2.fromScale(1, 1)
	g.BackgroundColor3 = Color3.new(1, 1, 1)
	g.BorderSizePixel = 0
	corner:Clone().Parent = g
	g.Parent = back
	local f = Instance.new("Frame")
	f.Size = UDim2.fromScale(1, 1)
	f.BackgroundColor3 = rgb(110, 230, 90)
	f.BorderSizePixel = 0
	corner:Clone().Parent = f
	f.Parent = back
	back.Parent = bb
	bb.Parent = localPlayer:WaitForChild("PlayerGui")
	headBar, headFill, headGhost = bb, f, g
end

local function setVisible(on: boolean)
	if headBar then headBar.Enabled = on end
	if on == visibleNow then
		return
	end
	visibleNow = on
	if on then
		holder.Visible = true
		local scale = Build.scaleOf(holder)
		scale.Scale = 0.8
		TweenService:Create(scale, Theme.Ease.Pop, { Scale = 1 }):Play()
		TweenService:Create(holder, Theme.Ease.Smooth, { GroupTransparency = 0 }):Play()
	else
		local t = TweenService:Create(holder, TweenInfo.new(0.35), { GroupTransparency = 1 })
		t.Completed:Once(function()
			if not visibleNow then
				holder.Visible = false
			end
		end)
		t:Play()
	end
end

local function refreshVisibility()
	local frac = hpFraction()
	local battle = localPlayer:GetAttribute("BattleTarget") ~= nil
	setVisible(not dying and not localPlayer:GetAttribute("Cinema") and (battle or frac < 0.999))
end

local function hurt(damage: number, maximum: number)
	hurtPower = math.clamp(damage / math.max(1, maximum * 0.35), 0, 1)
	Juice.shake(0.32 + hurtPower * 0.36)
	if Juice.shakeEnabled then Juice.fovPunch(-2 - 3 * hurtPower, 0.3) end
	Juice.flash(Theme.Bad, 0.12 + hurtPower * 0.12)
	Audio.play("Hit", { volume = 1, pitch = 0.94 - hurtPower * 0.32 })
	Audio.play("CaptureMiss", { volume = 0.45, pitch = 0.62 })
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not character or not root or not root:IsA("BasePart") then return end
	Juice.worldText(root.Position + Vector3.yAxis * 4, `-{damage}`, Theme.Bad, 48 + hurtPower * 14)
	Juice.burst(root.Position, rgb(255, 94, 62), 14, "spark", 1 + hurtPower)
	if Juice.flashEnabled then
		local glow = Instance.new("Highlight")
		glow.DepthMode = Enum.HighlightDepthMode.Occluded
		glow.FillColor, glow.OutlineColor = Theme.Bad, rgb(255, 205, 146)
		glow.FillTransparency = 0.18
		glow.Parent = character
		TweenService:Create(glow, TweenInfo.new(0.4), { FillTransparency = 1, OutlineTransparency = 1 }):Play()
		game:GetService("Debris"):AddItem(glow, 0.45)
	end
end

local function onHp()
	local frac, hp, max = hpFraction()
	hpText.Text = `{math.ceil(hp)}/{max}`
	local low = frac <= LOW
	fillGradient.Color = ColorSequence.new(if low then LOW_TOP else GOOD_TOP, if low then LOW_BOTTOM else GOOD_BOTTOM)
	fill.Size = UDim2.fromScale(frac, 1)
	if headFill and headGhost then
		headFill.Size = UDim2.fromScale(frac, 1)
		headFill.BackgroundColor3 = if low then rgb(240, 70, 60) elseif frac < 0.6 then rgb(255, 160, 60) else rgb(110, 230, 90)
		TweenService:Create(headGhost, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = UDim2.fromScale(frac, 1) }):Play()
	end
	if shownHp >= 0 and hp < shownHp then
		-- Levou dano: rastro branco desce depois, barra treme, moldura pisca.
		lastHurt = os.clock()
		hurt(shownHp - hp, max)
		Build.shake(holder, 7)
		skin.ImageColor3 = rgb(255, 110, 100)
		TweenService:Create(skin, TweenInfo.new(0.5), { ImageColor3 = Color3.new(1, 1, 1) }):Play()
		task.delay(0.45, function()
			if os.clock() - lastHurt >= 0.44 then
				TweenService:Create(ghost, TweenInfo.new(0.5, Enum.EasingStyle.Quad), { Size = UDim2.fromScale(frac, 1) }):Play()
			end
		end)
		setVisible(true)
	else
		ghost.Size = UDim2.fromScale(math.max(frac, ghost.Size.X.Scale), 1)
		if hp >= max then
			ghost.Size = UDim2.fromScale(1, 1)
		end
	end
	shownHp = hp
	refreshVisibility()
end

-- Bordas vermelhas (4 faixas com degradê) que pulsam como batimento quando a vida está baixa.
local function buildVignette(parent: Instance): Frame
	local root = Build.new("Frame", { Name = "LowHp", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = parent })
	local sides = {
		{ UDim2.new(1, 0, 0.22, 0), UDim2.fromScale(0, 0), 90 },
		{ UDim2.new(1, 0, 0.22, 0), UDim2.fromScale(0, 0.78), -90 },
		{ UDim2.new(0.16, 0, 1, 0), UDim2.fromScale(0, 0), 0 },
		{ UDim2.new(0.16, 0, 1, 0), UDim2.fromScale(0.84, 0), 180 },
	}
	for _, side in sides do
		Build.new("Frame", {
			Size = side[1], Position = side[2], BackgroundColor3 = rgb(200, 20, 40), BorderSizePixel = 0, Parent = root,
		}, {
			Build.new("UIGradient", {
				Rotation = side[3],
				Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) }),
			}),
		})
	end
	return root
end

local function buildHud()
	gui = Build.new("ScreenGui", {
		Name = "TamerHud", ResetOnSpawn = false, DisplayOrder = 9, IgnoreGuiInset = true,
		Parent = localPlayer:WaitForChild("PlayerGui"),
	})
	vignette = buildVignette(gui)
	vignette.Visible = false
	holder = Build.new("CanvasGroup", {
		Name = "Tamer", AnchorPoint = Vector2.new(.5,.5), Position = UDim2.fromScale(.5,.5), Size = UDim2.fromScale(1,1),
		BackgroundTransparency = 1, GroupTransparency = 1, Visible = false, Parent = gui,
	})
	skin = Art.frame("Panel", { Name = "Skin", ZIndex = 0, Parent = holder }, 0.13)
	local face = Build.new("ImageLabel", {
		Name = "Face", Position = UDim2.fromOffset(7, 6), Size = UDim2.fromOffset(34, 34),
		BackgroundColor3 = Theme.BgLight, Image = "", Parent = holder,
	}, { Build.corner(UDim.new(1, 0)), Build.stroke(Theme.Gold, 1.5) })
	task.spawn(function()
		local ok, image = pcall(function()
			return Players:GetUserThumbnailAsync(localPlayer.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size48x48)
		end)
		if ok then
			face.Image = image
		end
	end)
	Build.text({
		Name = "Name", Position = UDim2.fromOffset(48, 6), Size = UDim2.new(1, -60, 0, 16), TextTruncate = Enum.TextTruncate.AtEnd,
		Text = localPlayer.DisplayName, TextXAlignment = Enum.TextXAlignment.Left, TextStrokeTransparency = 1,
		MaxTextSize = 15, Parent = holder,
	})
	local barArt = Build.new("Frame", {
		Name = "Bar", Position = UDim2.fromOffset(45, 22), Size = UDim2.new(1, -54, 0, 19),
		BackgroundTransparency = 1, Parent = holder,
	})
	Art.frame("BarFrame", { ZIndex = 1, Parent = barArt }, 0.19)
	local back = Build.new("Frame", {
		Name = "Back", Position = UDim2.fromOffset(5, 4), Size = UDim2.new(1, -10, 1, -8),
		BackgroundColor3 = rgb(14, 10, 20), ZIndex = 2, Parent = barArt,
	}, { Build.corner(UDim.new(1, 0)) })
	ghost = Build.new("Frame", {
		Name = "Ghost", Size = UDim2.fromScale(1, 1), BackgroundColor3 = rgb(255, 240, 220), BackgroundTransparency = 0.2, ZIndex = 3, Parent = back,
	}, { Build.corner(UDim.new(1, 0)) })
	fill = Build.new("Frame", {
		Name = "Fill", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), ZIndex = 4, Parent = back,
	}, { Build.corner(UDim.new(1, 0)) })
	fillGradient = Build.gradient(GOOD_TOP, GOOD_BOTTOM)
	fillGradient.Parent = fill

	hpText = Build.text({
		Name="Hp", Size=UDim2.fromScale(1,1), Text="", ZIndex=5, TextStrokeTransparency=.15,
		TextStrokeColor3=rgb(15,34,32), MaxTextSize=13, Parent=back,
	})
end

function TamerController.mountHealth(slot: Frame)
	holder.Parent = slot
end

-- Cena de desmaio (só do próprio jogador).
local function faint(payload: any)
	if dying then
		return
	end
	dying = true
	refreshVisibility()
	localPlayer:SetAttribute("Cinema", true)
	MusicController.duck(true)
	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?

	-- Corpo: animação de queda, congelada no chão.
	local track: AnimationTrack? = nil
	if humanoid then
		humanoid:Move(Vector3.zero)
		humanoid.AutoRotate = false
		local animator = humanoid:FindFirstChildOfClass("Animator")
		if animator then
			local animation = Instance.new("Animation")
			animation.AnimationId = Config.Tamer.DeathAnimationId
			local ok, loaded = pcall(function()
				return animator:LoadAnimation(animation)
			end)
			if ok and loaded then
				track = loaded
				loaded.Priority = Enum.AnimationPriority.Action4
				loaded.Looped = false
				loaded:Play(0.08, 1, 1.15)
				task.delay(Config.Tamer.DeathAnimationHold / 1.15, function()
					if loaded.IsPlaying then
						loaded:AdjustSpeed(0)
					end
				end)
			end
		end
	end
	if root then
		root.AssemblyLinearVelocity = Vector3.zero
		root.Anchored = true
	end

	-- Golpe final: flash, tremor, baque.
	Juice.flash(Theme.Bad, 0.5)
	Juice.shake(0.7)
	Audio.play("CaptureFail", { volume = 0.8, pitch = 0.8 })
	if root then
		Audio.playAt("DodgeLand", root.Position, { volume = 1, pitch = 0.7 })
		task.delay(0.9, function()
			Juice.burst(root.Position - Vector3.new(0, 2.5, 0), rgb(226, 214, 192), 14, "dust", 1)
		end)
	end

	-- Cor some e a câmera sobe devagar olhando o corpo.
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "TamerDownGrade"
	grade.Parent = Lighting
	TweenService:Create(grade, TweenInfo.new(1.4), { Saturation = -0.85, Contrast = 0.1, TintColor = rgb(255, 225, 225) }):Play()
	local camera = workspace.CurrentCamera
	local startCam = camera.CFrame
	local focus = if root then root.Position else startCam.Position + startCam.LookVector * 10
	local back = (startCam.Position - focus) * Vector3.new(1, 0, 1)
	back = if back.Magnitude > 0.1 then back.Unit else Vector3.new(0, 0, 1)
	camera.CameraType = Enum.CameraType.Scriptable
	local t0 = os.clock()
	RunService:BindToRenderStep("TamerDownCam", Enum.RenderPriority.Camera.Value, function()
		local a = TweenService:GetValue(math.clamp((os.clock() - t0) / 3, 0, 1), Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
		local goal = CFrame.lookAt(focus + back * 7 + Vector3.new(0, 9 + a * 4, 0), focus)
		camera.CFrame = startCam:Lerp(goal, math.min(1, a * 1.6))
	end)

	-- Tela: escurece e mostra o recado.
	local screen = Build.new("ScreenGui", {
		Name = "TamerDown", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 45,
		Parent = localPlayer:WaitForChild("PlayerGui"),
	})
	local dim = Build.new("Frame", {
		Size = UDim2.fromScale(1, 1), BackgroundColor3 = rgb(10, 6, 14), BackgroundTransparency = 1, Parent = screen,
	})
	local title = Build.text({
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.42), Size = UDim2.new(0.8, 0, 0, 70),
		Text = Locale.t("tamer.down"), TextColor3 = rgb(255, 120, 120), MaxTextSize = 64, TextTransparency = 1, Parent = dim,
	})
	title.TextStrokeColor3 = rgb(60, 10, 20)
	local lostText = if (payload.Lost or 0) > 0 then Locale.t("tamer.lost", { gold = Format.number(payload.Lost) }) else ""
	local lost = Build.text({
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52), Size = UDim2.new(0.6, 0, 0, 34),
		Text = lostText, TextColor3 = Theme.Gold, MaxTextSize = 30, TextTransparency = 1, Parent = dim,
	})
	local going = Build.text({
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.6), Size = UDim2.new(0.6, 0, 0, 26),
		Text = Locale.t("tamer.back"), TextColor3 = Theme.TextDim, MaxTextSize = 22, TextTransparency = 1, Parent = dim,
	})
	task.delay(1.4, function()
		TweenService:Create(dim, TweenInfo.new(1.1, Enum.EasingStyle.Quad), { BackgroundTransparency = 0 }):Play()
		local scale = Build.scaleOf(title)
		scale.Scale = 0.6
		TweenService:Create(scale, TweenInfo.new(0.6, Enum.EasingStyle.Back), { Scale = 1 }):Play()
		TweenService:Create(title, TweenInfo.new(0.5), { TextTransparency = 0, TextStrokeTransparency = 0.2 }):Play()
		task.wait(0.55)
		if lostText ~= "" then
			TweenService:Create(lost, TweenInfo.new(0.4), { TextTransparency = 0, TextStrokeTransparency = 0.4 }):Play()
			Build.pop(lost, 0.3)
			Audio.play("Error", { volume = 0.4, pitch = 0.8 })
		end
		task.wait(0.4)
		TweenService:Create(going, TweenInfo.new(0.4), { TextTransparency = 0 }):Play()
	end)

	-- Volta (o servidor manda TamerRevived ao levar o jogador para a cidade).
	local connection: RBXScriptConnection
	local function wake()
		connection:Disconnect()
		RunService:UnbindFromRenderStep("TamerDownCam")
		if track then
			track:Stop(0.2)
		end
		local body = localPlayer.Character
		local h = body and body:FindFirstChildOfClass("Humanoid")
		local r = body and body:FindFirstChild("HumanoidRootPart") :: BasePart?
		-- Câmera volta atrás do jogador, na altura normal (não do alto onde a cena terminou).
		if r then
			local look = r.CFrame.LookVector * Vector3.new(1, 0, 1)
			look = if look.Magnitude > 0.1 then look.Unit else Vector3.new(0, 0, -1)
			camera.CFrame = CFrame.lookAt(r.Position - look * 12 + Vector3.new(0, 4.5, 0), r.Position + Vector3.new(0, 1.5, 0))
		end
		camera.CameraType = Enum.CameraType.Custom
		if r then
			r.Anchored = false
		end
		if h then
			h.AutoRotate = true
		end
		TweenService:Create(grade, TweenInfo.new(0.8), { Saturation = 0, Contrast = 0, TintColor = Color3.new(1, 1, 1) }):Play()
		task.delay(0.9, function()
			grade:Destroy()
		end)
		for _, label in { title, lost, going } do
			TweenService:Create(label, TweenInfo.new(0.3), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
		local out = TweenService:Create(dim, TweenInfo.new(0.9, Enum.EasingStyle.Quad), { BackgroundTransparency = 1 })
		out.Completed:Once(function()
			screen:Destroy()
		end)
		task.delay(0.25, function()
			out:Play()
			if r then
				Juice.burst(r.Position, Theme.Energy, 24, "star", 1.1)
				Juice.shockwave(r.Position - Vector3.new(0, 2.5, 0), Theme.Energy, 7)
			end
			Audio.play("Sparkle", { volume = 0.7, pitch = 0.9 })
		end)
		MusicController.duck(false)
		localPlayer:SetAttribute("Cinema", nil)
		dying = false
		refreshVisibility()
	end
	connection = Net.event("Fx").OnClientEvent:Connect(function(name: string)
		if name == "TamerRevived" then
			wake()
		end
	end)
end

-- Outro jogador desmaiou perto: poeira e estrelinhas (a animação dele já replica sozinha).
local function otherFaint(payload: any)
	if typeof(payload.Position) ~= "Vector3" then
		return
	end
	task.delay(0.9, function()
		Juice.burst(payload.Position - Vector3.new(0, 2.5, 0), rgb(226, 214, 192), 10, "dust", 0.9)
		Juice.burst(payload.Position + Vector3.new(0, 1, 0), Theme.Gold, 8, "star", 0.8)
	end)
end

function TamerController.Init()
	buildHud()
end

function TamerController.Start()
	localPlayer.CharacterAdded:Connect(function(character)
		buildHeadBar(character)
		onHp()
	end)
	if localPlayer.Character then
		task.spawn(function()
			buildHeadBar(localPlayer.Character :: Model)
			onHp()
		end)
	end
	localPlayer:GetAttributeChangedSignal("TamerHp"):Connect(onHp)
	localPlayer:GetAttributeChangedSignal("TamerMaxHp"):Connect(onHp)
	localPlayer:GetAttributeChangedSignal("BattleTarget"):Connect(refreshVisibility)
	localPlayer:GetAttributeChangedSignal("Cinema"):Connect(refreshVisibility)
	onHp()
	Net.event("Fx").OnClientEvent:Connect(function(name: string, payload: any)
		if name ~= "TamerDown" or type(payload) ~= "table" then
			return
		end
		if payload.UserId == localPlayer.UserId then
			task.spawn(faint, payload)
		else
			otherFaint(payload)
		end
	end)
	-- Vida baixa: batimento nas bordas.
	RunService.PreRender:Connect(function()
		local frac = hpFraction()
		local hit = math.max(0, 1 - (os.clock() - lastHurt) / 0.65) ^ 2
		local on = (frac <= LOW or hit > 0) and frac > 0 and not dying
		vignette.Visible = on
		if on then
			local beat = os.clock() * 1.6 % 1
			local pulse = math.max(math.exp(-beat * 9), 0.7 * math.exp(-math.max(0, beat - 0.18) * 9) * (if beat > 0.18 then 1 else 0))
			local opacity = math.max(if frac <= LOW then 0.38 + pulse * 0.3 else 0, hit * (0.66 + 0.34 * hurtPower))
			for _, side in vignette:GetChildren() do
				(side :: Frame).BackgroundTransparency = 1 - opacity
			end
		end
	end)
end

return TamerController
