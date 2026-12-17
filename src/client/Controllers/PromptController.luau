--!strict
-- UI própria para ProximityPrompts (Style = Custom): tecla/toque conforme o dispositivo
-- (UserInputService.PreferredInput), texto localizado, cor da raridade, pop ao aparecer e ao ativar.
-- Prompts de coleta de outros jogadores ficam ocultos.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Locale = require(Shared.Locale)
local Theme = require(script.Parent.Parent.UI.Theme)
local Build = require(script.Parent.Parent.UI.Build)
local Audio = require(script.Parent.Parent.Lib.Audio)

local PromptController = {}

local localPlayer = Players.LocalPlayer
local active: { [ProximityPrompt]: LayerCollector } = {}

local function choice(prompt: ProximityPrompt): boolean
	local kind = prompt:GetAttribute("Kind")
	return kind == "Tame" or kind == "Defeat"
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
	elseif kind == "Defeat" then
		return Color3.fromRGB(255, 95, 80)
	elseif kind == "Forage" then
		return Color3.fromRGB(120, 220, 110)
	elseif kind == "Portal" then
		return Color3.fromRGB(150, 220, 255)
	elseif kind == "Egg" then
		return Color3.fromRGB(150, 230, 255)
	elseif kind == "Market" then
		return Color3.fromRGB(240, 170, 70)
	end
	local model = prompt:FindFirstAncestorOfClass("Model")
	local rarity = model and model:GetAttribute("Rarity") :: string?
	if rarity and Config.Rarities[rarity] then
		return Config.Rarities[rarity].Color
	end
	return Theme.Energy
end

local function show(prompt: ProximityPrompt)
	if active[prompt] then
		return
	end
	local owner = prompt:GetAttribute("OwnerUserId")
	if owner and owner ~= localPlayer.UserId then
		return
	end
	local accent = accentFor(prompt)
	local finish = choice(prompt)
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local bb: LayerCollector
	if finish then
		bb = Build.new("ScreenGui", {
			Name = prompt.Name, ResetOnSpawn = false, DisplayOrder = 9, Parent = playerGui,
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
		Size = if finish then UDim2.fromOffset(145,52) else UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		AutoButtonColor = false,
		Text = "",
		Parent = bb,
	}, {
		Build.corner(UDim.new(0, 12)),
		Build.gradient(Color3.fromRGB(36,50,75),Color3.fromRGB(14,22,38)),
		Build.stroke(accent, 1.6),
	})
	if finish then
		local function fit()
			local direction = if prompt:GetAttribute("Kind") == "Tame" then -1 else 1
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
		Size = UDim2.fromOffset(36, 36),
		Position = UDim2.fromOffset(8, 8),
		BackgroundColor3 = accent,
		Parent = frame,
	}, { Build.corner(UDim.new(0, 12)), Build.stroke(accent, 1) })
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
		Position = UDim2.fromOffset(52, 28),
		Size = UDim2.new(1, -59, 0, 19),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = if objKey then Locale.t(objKey) else prompt.ObjectText,
		TextColor3 = accent,
		MaxTextSize = 14,
		Parent = frame,
	})
	if finish or object.Text=="" then
		object.Visible = false
		action.Size = UDim2.new(1,-59,1,-8)
	end
	if not prompt:GetAttribute("LocKey") then
		action.Text = prompt.ActionText
	end
	-- Toque: o próprio cartão é o botão.
	frame.Activated:Connect(function()
		prompt:InputHoldBegin()
		task.wait(prompt.HoldDuration + .04)
		if prompt.Parent then prompt:InputHoldEnd() end
	end)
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
