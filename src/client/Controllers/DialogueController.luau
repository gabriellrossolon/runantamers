--!strict
-- Conversa com NPC (tutorial e falas soltas). Só cliente, só visual: nunca mexe em economia.
--   DialogueController.play(speaker, keys, model): caixa embaixo da tela com retrato 3D, nome e texto
--     em máquina de escrever. Clique/E/Espaço/A adianta (completa a frase, depois passa); "Pular" encerra.
--     Rende (yield) até acabar; devolve true se o jogador pulou.
--   DialogueController.bubble(speaker, key, model, seconds?): balão curto no canto, sem travar o jogo
--     (dicas na hora certa, inclusive em luta).

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Locale = require(Shared.Locale)
local Theme = require(script.Parent.Parent.UI.Theme)
local Build = require(script.Parent.Parent.UI.Build)
local Art = require(script.Parent.Parent.UI.Art)
local Audio = require(script.Parent.Parent.Lib.Audio)

local DialogueController = {}

local CHARS_PER_SECOND = 48
local localPlayer = Players.LocalPlayer

local gui: ScreenGui
local box: Frame
local nameLabel: TextLabel
local bodyLabel: TextLabel
local nextHint: TextLabel
local skipButton: TextButton
local portrait: ViewportFrame
local catcher: TextButton
local bubbleFrame: Frame
local bubbleName: TextLabel
local bubbleText: TextLabel
local bubblePortrait: ViewportFrame

local open = false
local advance: (() -> ())? = nil
local skip: (() -> ())? = nil
local bubbleToken = 0

-- Retrato: cópia do modelo (só peças, sem scripts nem prompts) num ViewportFrame, enquadrando a cabeça.
local function fillPortrait(view: ViewportFrame, model: Model?)
	view:ClearAllChildren()
	if not model then
		return
	end
	local head = model:FindFirstChild("Head") :: BasePart?
	if not head then
		return
	end
	local world = Instance.new("WorldModel")
	world.Parent = view
	local copy = model:Clone()
	for _, d in copy:GetDescendants() do
		if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("ProximityPrompt") or d:IsA("BillboardGui") or d:IsA("ParticleEmitter") then
			d:Destroy()
		end
	end
	copy.Parent = world
	local copyHead = copy:FindFirstChild("Head") :: BasePart
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	local face = copyHead.CFrame
	camera.CFrame = CFrame.lookAt((face * CFrame.new(0.9, 0.1, -6.2)).Position, (face * CFrame.new(0, -0.35, 0)).Position)
	camera.Parent = view
	view.CurrentCamera = camera
end

local function setPrompts(on: boolean)
	ProximityPromptService.Enabled = on
end

function DialogueController.isOpen(): boolean
	return open
end

-- Conversa completa (rende até o fim). keys: chaves do Locale, uma por fala.
-- "Voz" 8-bit de cada NPC: tom base + quanto o tom varia a cada sílaba (Oren grave e calmo, Mel aguda
-- e saltitante, Bento bem grave, Lyra média e "cantada").
local VOICES: { [string]: { Pitch: number, Range: number, Every: number } } = {
	["npc.title.Guide"] = { Pitch = 0.78, Range = 0.12, Every = 0.085 },
	["npc.title.Stable"] = { Pitch = 0.62, Range = 0.08, Every = 0.1 },
	["npc.title.Market"] = { Pitch = 1.32, Range = 0.28, Every = 0.06 },
	["npc.title.Mentor"] = { Pitch = 1.02, Range = 0.2, Every = 0.075 },
}
local DEFAULT_VOICE = { Pitch = 1, Range = 0.15, Every = 0.075 }

-- Um bip por sílaba (só em letra; espaço e pontuação ficam em silêncio).
function DialogueController.voiceFor(speakerKey: string): { Pitch: number, Range: number, Every: number }
	return VOICES[speakerKey] or DEFAULT_VOICE
end

function DialogueController.play(speakerKey: string, keys: { string }, model: Model?): boolean
	if open then
		return false
	end
	open = true
	local skipped = false
	gui.Enabled = true
	setPrompts(false)
	nameLabel.Text = Locale.t(speakerKey)
	fillPortrait(portrait, model)
	box.Visible = true
	local scale = Build.scaleOf(box)
	scale.Scale = 0.6
	TweenService:Create(scale, Theme.Ease.Pop, { Scale = 1 }):Play()
	Audio.play("PanelOpen", { pitch = 1.15, volume = 0.6 })

	local bob = RunService.RenderStepped:Connect(function()
		local t = os.clock()
		nextHint.Position = UDim2.new(1, -34, 1, -30 + math.sin(t * 6) * 3)
		local cam = portrait.CurrentCamera
		if cam then
			portrait.Rotation = math.sin(t * 1.6) * 1.2
		end
	end)

	for index, key in keys do
		if skipped then
			break
		end
		local text = Locale.t(key)
		bodyLabel.Text = text
		bodyLabel.MaxVisibleGraphemes = 0
		nextHint.Visible = false
		Build.pop(portrait, 0.06)
		local total = utf8.len(text) or #text
		local shown = 0
		local typing = true
		local done = false
		advance = function()
			if typing then
				typing = false
				bodyLabel.MaxVisibleGraphemes = -1
			else
				done = true
			end
		end
		skip = function()
			skipped = true
			done = true
			typing = false
		end
		local started = os.clock()
		local lastTick = 0
		while typing do
			local count = math.floor((os.clock() - started) * CHARS_PER_SECOND)
			if count >= total then
				typing = false
				break
			end
			if count ~= shown then
				shown = count
				bodyLabel.MaxVisibleGraphemes = count
				local voice = DialogueController.voiceFor(speakerKey)
				local offset = utf8.offset(text, count)
				local char = if offset then string.sub(text, offset, offset) else ""
				if os.clock() - lastTick > voice.Every and string.match(char, "[%w\128-\255]") then
					lastTick = os.clock()
					Audio.play("Voice", { pitch = voice.Pitch + (math.random() * 2 - 1) * voice.Range })
				end
			end
			RunService.RenderStepped:Wait()
		end
		bodyLabel.MaxVisibleGraphemes = -1
		nextHint.Text = if index == #keys then "✓" else "▼"
		nextHint.Visible = true
		while not done do
			RunService.RenderStepped:Wait()
		end
		if not skipped then
			Audio.play("UiClick", { pitch = 1.1, volume = 0.5 })
		end
	end

	advance = nil
	skip = nil
	bob:Disconnect()
	local out = TweenService:Create(scale, Theme.Ease.In, { Scale = 0 })
	out:Play()
	out.Completed:Wait()
	box.Visible = false
	gui.Enabled = false
	setPrompts(true)
	open = false
	return skipped
end

-- Balão curto (não trava): retrato pequeno + nome + frase, some sozinho.
function DialogueController.bubble(speakerKey: string, key: string, model: Model?, seconds: number?)
	bubbleToken += 1
	local token = bubbleToken
	bubbleName.Text = Locale.t(speakerKey)
	bubbleText.Text = Locale.t(key)
	fillPortrait(bubblePortrait, model)
	bubbleFrame.Visible = true
	local bounds = (bubbleFrame.Parent :: ScreenGui).AbsoluteSize
	local fight = localPlayer:GetAttribute("BattleTarget") ~= nil
	local stacked = bounds.X < 540
	local small = bounds.X < 840 or bounds.Y < 510 or UserInputService.PreferredInput == Enum.PreferredInput.Touch
	local x = if small and not stacked then 212 else 14
	local scale = math.min(1,(bounds.X-x-14)/400,if bounds.Y<460 then .72 else 1)
	Build.scaleOf(bubbleFrame).Scale = scale
	local y = if stacked then (if fight then 246 else 232) elseif small then (if bounds.X<610 then 138 else 100) else 96
	bubbleFrame.Position = UDim2.fromOffset(-420,y)
	TweenService:Create(bubbleFrame, TweenInfo.new(0.35, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(x,y) }):Play()
	Audio.play("Notify", { pitch = 1.2, volume = 0.55 })
	task.delay(seconds or 7, function()
		if bubbleToken ~= token then
			return
		end
		local t = TweenService:Create(bubbleFrame, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = UDim2.fromOffset(-420,y) })
		t.Completed:Once(function()
			if bubbleToken == token then
				bubbleFrame.Visible = false
			end
		end)
		t:Play()
	end)
end

function DialogueController.Init()
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	gui = Build.new("ScreenGui", {
		Name = "Dialogue",
		ResetOnSpawn = false,
		DisplayOrder = 38,
		IgnoreGuiInset = true,
		Enabled = false,
		Parent = playerGui,
	})
	gui:SetAttribute("NeedsCursor", true)
	-- Clique em qualquer lugar adianta a fala.
	catcher = Build.new("TextButton", {
		Name = "Catcher", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Parent = gui,
	})
	catcher.Activated:Connect(function()
		if advance then
			advance()
		end
	end)
	-- Faixa escura suave atrás da caixa (o mundo continua visível).
	Build.new("Frame", {
		Name = "Shade", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 260),
		BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, Parent = gui,
	}, { Build.new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(1, 0.45) }) })

	box = Build.new("Frame", {
		Name = "Box", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -26),
		Size = UDim2.new(0.92, 0, 0, 168), BackgroundTransparency = 1, Visible = false, Parent = gui,
	}, { Build.new("UISizeConstraint", { MaxSize = Vector2.new(820, 168) }) })
	Art.frame("Panel", { Name = "Skin", ZIndex = 0, Parent = box }, 0.4)
	local frameOuter = Build.new("Frame", {
		Name = "PortraitFrame", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 14, 1, -14),
		Size = UDim2.fromOffset(150, 168), BackgroundColor3 = Color3.fromRGB(30, 46, 70), Parent = box,
	}, { Build.corner(UDim.new(0, 18)), Build.stroke(Theme.Gold, 3), Build.gradient(Color3.fromRGB(70, 110, 150), Color3.fromRGB(24, 34, 58)) })
	portrait = Build.new("ViewportFrame", {
		Name = "Portrait", Size = UDim2.new(1, -8, 1, -8), Position = UDim2.fromOffset(4, 4),
		BackgroundTransparency = 1, Ambient = Color3.fromRGB(170, 170, 190), LightColor = Color3.fromRGB(255, 244, 220),
		LightDirection = Vector3.new(-0.4, -0.6, -1), Parent = frameOuter,
	}, { Build.corner(UDim.new(0, 15)) })
	local plate = Build.new("Frame", {
		Name = "NamePlate", Position = UDim2.fromOffset(176, -18), Size = UDim2.fromOffset(250, 40),
		BackgroundColor3 = Color3.fromRGB(46, 74, 92), ZIndex = 3, Parent = box,
	}, { Build.corner(UDim.new(1, 0)), Build.stroke(Theme.Gold, 2.5) })
	nameLabel = Build.text({
		Name = "Name", Size = UDim2.new(1, -20, 1, -6), Position = UDim2.fromOffset(10, 3), Text = "",
		TextColor3 = Theme.Gold, MaxTextSize = 24, ZIndex = 4, Parent = plate,
	})
	bodyLabel = Build.text({
		Name = "Body", Position = UDim2.fromOffset(180, 30), Size = UDim2.new(1, -230, 1, -50), Text = "",
		TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextWrapped = true,
		TextScaled = false, TextSize = 24, Font = Theme.FontBody, TextColor3 = Theme.Text, TextStrokeTransparency = 1, Parent = box,
	})
	nextHint = Build.text({
		Name = "Next", AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(30, 30), Text = "▼",
		TextColor3 = Theme.Gold, MaxTextSize = 26, Visible = false, Parent = box,
	})
	skipButton = Build.button({
		Name = "Skip", Text = Locale.t("dialog.skip"), Color = Theme.BgLight,
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, -20), Size = UDim2.fromOffset(110, 40), TextSize = 22, Parent = box,
	}, function()
		if skip then
			skip()
		end
	end)
	skipButton.ZIndex = 5

	-- Teclado/controle: E, Espaço, Enter ou A adiantam.
	UserInputService.InputBegan:Connect(function(input, processed)
		if not open or not advance then
			return
		end
		local k = input.KeyCode
		if k == Enum.KeyCode.E or k == Enum.KeyCode.Space or k == Enum.KeyCode.Return or k == Enum.KeyCode.ButtonA then
			advance()
		end
		local _ = processed
	end)

	-- Balão curto (canto superior esquerdo, abaixo do HUD; na luta esse canto fica livre).
	local bubbleGui = Build.new("ScreenGui", { Name = "DialogueBubble", ResetOnSpawn = false, DisplayOrder = 36, Parent = playerGui })
	bubbleFrame = Build.new("Frame", {
		Name = "Bubble", Position = UDim2.new(0, -420, 0, 96), Size = UDim2.fromOffset(400, 104),
		BackgroundTransparency = 1, Visible = false, Parent = bubbleGui,
	})
	Art.frame("Panel", { Name = "Skin", ZIndex = 0, Parent = bubbleFrame }, 0.25)
	local small = Build.new("Frame", {
		Name = "PortraitFrame", Position = UDim2.fromOffset(10, 10), Size = UDim2.fromOffset(84, 84),
		BackgroundColor3 = Color3.fromRGB(30, 46, 70), Parent = bubbleFrame,
	}, { Build.corner(UDim.new(0, 14)), Build.stroke(Theme.Gold, 2), Build.gradient(Color3.fromRGB(70, 110, 150), Color3.fromRGB(24, 34, 58)) })
	bubblePortrait = Build.new("ViewportFrame", {
		Size = UDim2.new(1, -6, 1, -6), Position = UDim2.fromOffset(3, 3), BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(170, 170, 190), LightColor = Color3.fromRGB(255, 244, 220), LightDirection = Vector3.new(-0.4, -0.6, -1), Parent = small,
	}, { Build.corner(UDim.new(0, 12)) })
	bubbleName = Build.text({
		Name = "Name", Position = UDim2.fromOffset(104, 8), Size = UDim2.new(1, -116, 0, 24), Text = "",
		TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Theme.Gold, MaxTextSize = 20, Parent = bubbleFrame,
	})
	bubbleText = Build.text({
		Name = "Text", Position = UDim2.fromOffset(104, 32), Size = UDim2.new(1, -116, 1, -40), Text = "",
		TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextWrapped = true,
		TextScaled = false, TextSize = 18, Font = Theme.FontBody, TextColor3 = Theme.Text, TextStrokeTransparency = 1, Parent = bubbleFrame,
	})

	Locale.Changed:Connect(function()
		skipButton.Text = Locale.t("dialog.skip")
	end)
end

function DialogueController.Start() end

return DialogueController
