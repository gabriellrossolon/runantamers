--!strict
-- UI própria para ProximityPrompts (Style = Custom): tecla/toque conforme o dispositivo
-- (UserInputService.PreferredInput), texto localizado, cor da raridade, pop ao aparecer e ao ativar.
-- Prompts de coleta de outros jogadores ficam ocultos.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Locale = require(Shared.Locale)
local Theme = require(script.Parent.Parent.UI.Theme)
local Build = require(script.Parent.Parent.UI.Build)
local Art = require(script.Parent.Parent.UI.Art)
local Audio = require(script.Parent.Parent.Lib.Audio)
local Commands = require(script.Parent.Parent.Lib.Commands)

local PromptController = {}

local localPlayer = Players.LocalPlayer
local active: { [ProximityPrompt]: LayerCollector } = {}

local function choice(prompt: ProximityPrompt): boolean
	local kind = prompt:GetAttribute("Kind")
	return kind == "Tame"
end

function PromptController.canChoose(): boolean
	for prompt, layer in active do
		if choice(prompt) and layer.Enabled then return true end
	end
	return false
end

local function keyText(prompt: ProximityPrompt): string
	local preferred = UserInputService.PreferredInput
	if preferred == Enum.PreferredInput.Gamepad then
		return UserInputService:GetStringForKeyCode(prompt.GamepadKeyCode)
	elseif preferred == Enum.PreferredInput.Touch then
		return "👆"
	end
	return UserInputService:GetStringForKeyCode(prompt.KeyboardKeyCode)
end

local function accentFor(prompt: ProximityPrompt): Color3
	local kind = prompt:GetAttribute("Kind")
	if kind == "Tame" then
		return Theme.Gold
	elseif kind == "Forage" then
		return Color3.fromRGB(120, 220, 110)
	elseif kind == "Portal" then
		return Color3.fromRGB(150, 220, 255)
	elseif kind == "Egg" then
		return Color3.fromRGB(150, 230, 255)
	elseif kind == "Market" then
		return Color3.fromRGB(240, 170, 70)
	elseif kind == "Dummy" then
		return Color3.fromRGB(255, 222, 130)
	elseif kind == "Heal" then
		return Color3.fromRGB(110, 245, 170)
	elseif kind == "Fusion" then
		return Color3.fromRGB(196, 140, 255)
	elseif kind == "Reset" then
		return Theme.Bad
	end
	local model = prompt:FindFirstAncestorOfClass("Model")
	local rarity = model and model:GetAttribute("Rarity") :: string?
	if rarity and Config.Rarities[rarity] then
		return Config.Rarities[rarity].Color
	end
	return Theme.Energy
end

-- Selvagem atordoado: escolha no meio da tela, DOMAR (segura E, é o próprio ProximityPrompt) ou
-- EXECUTAR (F, Commands.execute). Arte do lote 1 (ButtonGreen/ButtonPurple, BarFrame) e ícones (Paw, Essence).
-- A barra de tempo lê "StunEnds" (atributo local que o BattleController escreve).
local function choiceButton(parent: Instance, art: string, icon: string, title: string, key: string, glow: Color3, x: number): (TextButton, TextLabel, UIScale)
	local button = Build.new("TextButton", {
		Name = title, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, x, 0, 104),
		Size = UDim2.fromOffset(236, 80), BackgroundTransparency = 1, AutoButtonColor = false, Text = "", Parent = parent,
	})
	Art.frame(art, { Name = "Skin", ZIndex = 1, Parent = button }, 0.2)
	local halo = Build.new("ImageLabel", {
		Name = "Halo", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 40, 1, 40),
		BackgroundTransparency = 1, Image = "rbxasset://textures/ui/Controls/RadialFill.png", ImageColor3 = glow, ImageTransparency = 0.7,
		ZIndex = 0, Parent = button,
	})
	Art.icon(icon, { Name = "Icon", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 14, 0.5, -3), Size = UDim2.fromOffset(50, 50), ZIndex = 3, Parent = button })
	Build.text({
		Name = "Title", Position = UDim2.fromOffset(68, 10), Size = UDim2.new(1, -124, 0, 40), TextXAlignment = Enum.TextXAlignment.Left,
		Text = title, MaxTextSize = 27, TextStrokeTransparency = 0, TextStrokeColor3 = Color3.fromRGB(20, 18, 40), ZIndex = 3, Parent = button,
	})
	local chip = Build.new("Frame", {
		Name = "Key", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, -3), Size = UDim2.fromOffset(38, 38),
		BackgroundColor3 = Color3.fromRGB(255, 248, 230), ZIndex = 3, Parent = button,
	}, { Build.corner(UDim.new(0, 10)), Build.stroke(Color3.fromRGB(20, 18, 40), 2.5) })
	local keyLabel = Build.text({ Size = UDim2.fromScale(1, 1), Text = key, TextColor3 = Color3.fromRGB(20, 18, 40), TextStrokeTransparency = 1, MaxTextSize = 22, ZIndex = 4, Parent = chip })
	local scale = Build.scaleOf(button)
	button.MouseEnter:Connect(function()
		TweenService:Create(scale, Theme.Ease.Quick, { Scale = 1.06 }):Play()
		TweenService:Create(halo, Theme.Ease.Quick, { ImageTransparency = 0.45 }):Play()
		Audio.play("UiHover", { volume = 0.4 })
	end)
	button.MouseLeave:Connect(function()
		TweenService:Create(scale, Theme.Ease.Quick, { Scale = 1 }):Play()
		TweenService:Create(halo, Theme.Ease.Quick, { ImageTransparency = 0.7 }):Play()
	end)
	return button, keyLabel, scale
end

local function showChoice(prompt: ProximityPrompt)
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local gui = Build.new("ScreenGui", { Name = prompt.Name, ResetOnSpawn = false, DisplayOrder = 9, IgnoreGuiInset = true, Parent = playerGui })
	local body = Build.new("Frame", {
		Name = "Body", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -40),
		Size = UDim2.fromOffset(500, 150), BackgroundTransparency = 1, Parent = gui,
	})
	local title = Build.text({
		Name = "Stunned", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 0), Size = UDim2.new(1, 0, 0, 40),
		Text = Locale.t("choice.stunned"), TextColor3 = Theme.Gold, TextStrokeTransparency = 0, TextStrokeColor3 = Color3.fromRGB(70, 35, 10),
		MaxTextSize = 34, Parent = body,
	})
	Build.new("UIGradient", { Color = ColorSequence.new(Color3.fromRGB(255, 248, 200), Color3.fromRGB(255, 170, 50)), Rotation = 90, Parent = title })
	-- Tempo do atordoamento (esvazia).
	local track = Build.new("Frame", {
		Name = "Timer", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 42), Size = UDim2.fromOffset(300, 16),
		BackgroundTransparency = 1, Parent = body,
	})
	local fill = Art.bar(track, Theme.Gold, 0.12)
	local tame, tameKey, tameScale = choiceButton(body, "ButtonGreen", "Paw", Locale.t("choice.tame"), keyText(prompt), Color3.fromRGB(120, 255, 140), -126)
	local execute, _, execScale = choiceButton(body, "ButtonPurple", if Config.UiArt.Icons.Essence then "Essence" else "Burst", Locale.t("choice.execute"),
		if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then "Y" elseif UserInputService.PreferredInput == Enum.PreferredInput.Touch then "👆" else "F",
		Theme.Essence, 126)
	-- Segurar para domar: barra dentro do botão verde.
	local holdTrack = Build.new("Frame", {
		Name = "Hold", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -9), Size = UDim2.new(1, -40, 0, 6),
		BackgroundColor3 = Color3.fromRGB(16, 40, 20), BackgroundTransparency = 0.25, ZIndex = 4, Parent = tame,
	}, { Build.corner(UDim.new(1, 0)) })
	local holdFill = Build.new("Frame", {
		Size = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.fromRGB(200, 255, 170), ZIndex = 5, Parent = holdTrack,
	}, { Build.corner(UDim.new(1, 0)) })
	local holdTween: Tween? = nil
	local conns = {}
	table.insert(conns, prompt.PromptButtonHoldBegan:Connect(function()
		if holdTween then holdTween:Cancel() end
		holdFill.Size = UDim2.fromScale(0, 1)
		holdTween = TweenService:Create(holdFill, TweenInfo.new(prompt.HoldDuration, Enum.EasingStyle.Linear), { Size = UDim2.fromScale(1, 1) })
		holdTween:Play()
		TweenService:Create(tameScale, TweenInfo.new(prompt.HoldDuration, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 1.1 }):Play()
	end))
	table.insert(conns, prompt.PromptButtonHoldEnded:Connect(function()
		if holdTween then holdTween:Cancel() end
		TweenService:Create(holdFill, TweenInfo.new(0.2), { Size = UDim2.fromScale(0, 1) }):Play()
		TweenService:Create(tameScale, Theme.Ease.Pop, { Scale = 1 }):Play()
	end))
	local held = false
	tame.MouseButton1Down:Connect(function()
		held = true
		prompt:InputHoldBegin()
	end)
	local function release()
		if held then
			held = false
			if prompt.Parent then prompt:InputHoldEnd() end
		end
	end
	tame.MouseButton1Up:Connect(release)
	tame.MouseLeave:Connect(release)
	local function doExecute()
		Build.pop(execute, 0.35)
		Build.flash(execute, Theme.Essence, 0.35)
		Audio.play("CaptureHit", { pitch = 0.8, volume = 0.7 })
		Commands.execute()
	end
	execute.Activated:Connect(doExecute)
	-- F/Y pelo teclado/controle: o BattleController já executa; aqui só o botão reage.
	table.insert(conns, UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and (input.KeyCode == Enum.KeyCode.F or input.KeyCode == Enum.KeyCode.ButtonY) then
			Build.pop(execute, 0.35)
			Build.flash(execute, Theme.Essence, 0.35)
		end
	end))
	table.insert(conns, UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
		tameKey.Text = keyText(prompt)
	end))
	-- Respiração leve dos dois botões e barra de tempo.
	table.insert(conns, RunService.RenderStepped:Connect(function()
		local t = os.clock()
		local ends = localPlayer:GetAttribute("StunEnds") :: number?
		local total = Config.Combat.StunDuration
		local left = if ends then math.clamp((ends - workspace:GetServerTimeNow()) / total, 0, 1) else 1
		fill.Size = UDim2.fromScale(left, 1)
		fill.ImageColor3 = Theme.Gold:Lerp(Theme.Bad, 1 - left)
		local halo = execute:FindFirstChild("Halo") :: ImageLabel
		halo.Size = UDim2.new(1, 40 + math.sin(t * 4) * 8, 1, 40 + math.sin(t * 4) * 8)
		local halo2 = tame:FindFirstChild("Halo") :: ImageLabel
		halo2.Size = UDim2.new(1, 40 + math.sin(t * 4 + 1.5) * 8, 1, 40 + math.sin(t * 4 + 1.5) * 8)
	end))
	gui.Destroying:Connect(function()
		for _, c in conns do c:Disconnect() end
	end)
	-- Entrada: título desce, botões sobem um depois do outro.
	local s = Build.scaleOf(body)
	s.Scale = 0.4
	TweenService:Create(s, Theme.Ease.Pop, { Scale = 1 }):Play()
	Audio.play("Notify", { pitch = 1.15, volume = 0.6 })
	active[prompt] = gui
end

local function show(prompt: ProximityPrompt)
	if active[prompt] then
		return
	end
	local owner = prompt:GetAttribute("OwnerUserId")
	if owner and owner ~= localPlayer.UserId then
		return
	end
	if choice(prompt) then
		showChoice(prompt)
		return
	end
	local accent = accentFor(prompt)
	local finish = choice(prompt)
	local fusion = prompt:GetAttribute("Kind")=="Fusion"
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local bb: LayerCollector
	if finish or fusion then
		bb = Build.new("ScreenGui", {
			Name = prompt.Name, ResetOnSpawn = false, DisplayOrder = 9, Parent = playerGui,
			Enabled = finish or not localPlayer:GetAttribute("BattleTarget"),
		})
	else
		bb = Build.new("BillboardGui", {
			Name = "Prompt", Size = UDim2.fromOffset(186, 52), StudsOffset = Vector3.new(0,1.5,0),
			AlwaysOnTop = true, LightInfluence = 0, Active = true, Adornee = prompt.Parent,
			Enabled = not localPlayer:GetAttribute("BattleTarget"), Parent = playerGui,
		})
	end
	local frame = Build.new("TextButton", {
		Name = "Body",
		Size = if finish or fusion then UDim2.fromOffset(145,52) else UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Text = "",
		Parent = bb,
	})
	-- Moldura do painel (arte do lote 1), levemente tingida pela cor da ação.
	Art.frame("Panel", { Name = "Skin", ZIndex = 0, ImageColor3 = accent:Lerp(Color3.new(1, 1, 1), 0.55), Parent = frame }, 0.12)
	if fusion then
		local function fit()
			local size=bb.AbsoluteSize
			frame.AnchorPoint=Vector2.new(.5,1)
			local bottom=if size.X<540 then 248 elseif size.X<1080 or size.Y<510 or UserInputService.PreferredInput==Enum.PreferredInput.Touch then 155 else 34
			frame.Position=UDim2.new(.5,0,1,-math.min(bottom,size.Y*.46))
		end
		bb:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
		fit()
	elseif finish then
		local function fit()
			local direction = if bb.AbsoluteSize.X < 640 then -1 else 0
			local width = math.min(145, (bb.AbsoluteSize.X-30)/2)
			frame.Size = UDim2.fromOffset(width, 52)
			frame.AnchorPoint = Vector2.new(.5,1)
			frame.Position = UDim2.new(.5,direction*(width/2+5),1,
				if UserInputService.PreferredInput == Enum.PreferredInput.Touch and bb.AbsoluteSize.X<540 then -140 else -22)
		end
		bb:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
		fit()
	end
	local key = Build.new("Frame", {
		Name = "Key",
		Size = UDim2.fromOffset(34, 34),
		Position = UDim2.fromOffset(9, 9),
		BackgroundColor3 = accent,
		Parent = frame,
	}, { Build.corner(UDim.new(0, 10)), Build.stroke(Color3.fromRGB(14, 22, 38), 1.5) })
	local keyLabel = Build.text({ Size = UDim2.fromScale(1, 1), Text = keyText(prompt), TextColor3 = Theme.BgDark, TextStrokeTransparency = 1, MaxTextSize = 19, Parent = key })
	local action = Build.text({
		Name = "Action",
		Position = UDim2.fromOffset(52, 4),
		Size = UDim2.new(1, -59, 0, 24),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = Locale.t((prompt:GetAttribute("LocKey") :: string?) or "", nil),
		MaxTextSize = 18,
		Parent = frame,
	})
	local objKey = prompt:GetAttribute("LocObjectKey") :: string?
	local object = Build.text({
		Name = "Object",
		Position = UDim2.fromOffset(52, 27),
		Size = UDim2.new(1, -59, 0, 17),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = if objKey then Locale.t(objKey) else prompt.ObjectText,
		TextColor3 = accent,
		MaxTextSize = 14,
		Parent = frame,
	})
	if finish or fusion or object.Text=="" then
		object.Visible = false
		action.Size = UDim2.new(1,-59,1,-8)
	end
	if not prompt:GetAttribute("LocKey") then
		action.Text = prompt.ActionText
	end
	-- Segurar: barra que enche embaixo do cartão e a tecla pulsando enquanto segura.
	if prompt.HoldDuration > 0.2 then
		local track = Build.new("Frame", {
			Name = "HoldTrack",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -3),
			Size = UDim2.new(1, -24, 0, 4),
			BackgroundColor3 = Theme.BgDark,
			BackgroundTransparency = 0.2,
			ZIndex = 3,
			Parent = frame,
		}, { Build.corner(UDim.new(1, 0)) })
		local fill = Build.new("Frame", {
			Name = "Fill",
			Size = UDim2.fromScale(0, 1),
			BackgroundColor3 = accent:Lerp(Color3.new(1, 1, 1), 0.25),
			ZIndex = 4,
			Parent = track,
		}, { Build.corner(UDim.new(1, 0)) })
		local keyScale = Build.scaleOf(key)
		local fillTween: Tween? = nil
		local began = prompt.PromptButtonHoldBegan:Connect(function()
			if fillTween then fillTween:Cancel() end
			fill.Size = UDim2.fromScale(0, 1)
			fillTween = TweenService:Create(fill, TweenInfo.new(prompt.HoldDuration, Enum.EasingStyle.Linear), { Size = UDim2.fromScale(1, 1) })
			fillTween:Play()
			TweenService:Create(keyScale, TweenInfo.new(prompt.HoldDuration, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 1.18 }):Play()
		end)
		local ended = prompt.PromptButtonHoldEnded:Connect(function()
			if fillTween then fillTween:Cancel() end
			TweenService:Create(fill, TweenInfo.new(0.25, Enum.EasingStyle.Quad), { Size = UDim2.fromScale(0, 1) }):Play()
			TweenService:Create(keyScale, Theme.Ease.Pop, { Scale = 1 }):Play()
		end)
		bb.Destroying:Connect(function()
			began:Disconnect()
			ended:Disconnect()
		end)
		-- Toque: segurar o próprio cartão (soltar ou sair dele cancela).
		local held = false
		frame.MouseButton1Down:Connect(function()
			held = true
			prompt:InputHoldBegin()
		end)
		local function release()
			if held then
				held = false
				if prompt.Parent then prompt:InputHoldEnd() end
			end
		end
		frame.MouseButton1Up:Connect(release)
		frame.MouseLeave:Connect(release)
	else
		-- Toque: o próprio cartão é o botão.
		frame.Activated:Connect(function()
			prompt:InputHoldBegin()
			task.wait(prompt.HoldDuration + .04)
			if prompt.Parent then prompt:InputHoldEnd() end
		end)
	end
	local inputConn = UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
		keyLabel.Text = keyText(prompt)
	end)
	bb.Destroying:Connect(function()
		inputConn:Disconnect()
	end)

	local scale = Build.scaleOf(frame)
	scale.Scale = 0.3
	TweenService:Create(scale, Theme.Ease.Pop, { Scale = 1 }):Play()
	active[prompt] = bb
end

local function hide(prompt: ProximityPrompt)
	local bb = active[prompt]
	if not bb then
		return
	end
	active[prompt] = nil
	local frame = bb:FindFirstChild("Body") :: GuiObject?
	if frame then
		local t = TweenService:Create(Build.scaleOf(frame), Theme.Ease.In, { Scale = 0 })
		t.Completed:Once(function()
			bb:Destroy()
		end)
		t:Play()
	else
		bb:Destroy()
	end
end

function PromptController.Start()
	localPlayer:GetAttributeChangedSignal("BattleTarget"):Connect(function()
		local fighting = localPlayer:GetAttribute("BattleTarget") ~= nil
		for prompt, layer in active do
			if not choice(prompt) then layer.Enabled = not fighting end
		end
	end)
	ProximityPromptService.PromptShown:Connect(function(prompt)
		if prompt.Style == Enum.ProximityPromptStyle.Custom then
			show(prompt)
		end
	end)
	ProximityPromptService.PromptHidden:Connect(hide)
	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		local bb = active[prompt]
		local frame = bb and bb:FindFirstChild("Body") :: GuiObject?
		if frame then
			Build.pop(frame, 0.25)
		end
		Audio.play("UiClick", { pitch = 1.1 })
	end)
end

return PromptController
