--!strict
-- Velocidade base e corrida. Só cliente (o personagem é do cliente; a captura valida distância
-- no servidor). Input pelo Input Action System: Shift (segurar), L1 no controle, botão na tela
-- no celular (alterna). Juice: FOV abre, poeira nos pés, linhas de velocidade, whoosh.
-- Obs.: a Character Controller Library ainda é beta; quando sair do beta, migrar a corrida para ela.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Theme = require(script.Parent.Parent.UI.Theme)
local Build = require(script.Parent.Parent.UI.Build)
local Audio = require(script.Parent.Parent.Lib.Audio)
local Juice = require(script.Parent.Parent.Lib.Juice)

local MovementController = {}

local Move = Config.Movement
local localPlayer = Players.LocalPlayer

local wantSprint = false
local sprinting = false
local sprintMounted = false
local humanoid: Humanoid? = nil
local dust: ParticleEmitter? = nil
local touchButton: TextButton
local linesGui: ScreenGui
local lineTimer = 0
local rng = Random.new()

local function isTouch(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
end

local function moving(h: Humanoid): boolean
	return h.MoveDirection.Magnitude > 0.1 and h.FloorMaterial ~= Enum.Material.Air
end

-- Linha de velocidade: risco fino que sai da borda da tela e some.
local function spawnSpeedLine()
	local side = rng:NextInteger(0, 3)
	local x, y
	if side == 0 then
		x, y = rng:NextNumber(0, 0.12), rng:NextNumber(0.1, 0.9)
	elseif side == 1 then
		x, y = rng:NextNumber(0.88, 1), rng:NextNumber(0.1, 0.9)
	elseif side == 2 then
		x, y = rng:NextNumber(0.1, 0.9), rng:NextNumber(0, 0.1)
	else
		x, y = rng:NextNumber(0.1, 0.9), rng:NextNumber(0.9, 1)
	end
	local dir = Vector2.new(x - 0.5, y - 0.5).Unit
	local line = Build.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(x, y),
		Size = UDim2.fromOffset(rng:NextInteger(60, 140), 3),
		Rotation = math.deg(math.atan2(dir.Y, dir.X)),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.55,
		BorderSizePixel = 0,
		Parent = linesGui,
	}, { Build.corner(UDim.new(1, 0)) })
	local t = TweenService:Create(line, TweenInfo.new(0.3, Enum.EasingStyle.Quad), {
		Position = UDim2.fromScale(x + dir.X * 0.08, y + dir.Y * 0.08),
		BackgroundTransparency = 1,
	})
	t.Completed:Once(function()
		line:Destroy()
	end)
	t:Play()
end

local function mounted(): boolean
	return localPlayer:GetAttribute("Mounted") == true
end

-- Velocidade conforme o estado: a pé (andar/correr) ou no Disco Rúnico (deslizar/turbo).
local function speedFor(on: boolean): number
	if mounted() then
		return if on then Config.Mount.BoostSpeed else Config.Mount.Speed
	end
	return if on then Move.SprintSpeed * (1 + (localPlayer:GetAttribute("TalentSprint") or 0)) else Move.WalkSpeed
end

local function setSprinting(on: boolean)
	local riding = mounted()
	if on == sprinting and riding == sprintMounted then
		return
	end
	local started = on and not sprinting
	sprintMounted = riding
	sprinting = on
	if humanoid then
		humanoid.WalkSpeed = speedFor(on)
	end
	Juice.fovOffset("Sprint", if not on then nil elseif riding then Config.Mount.BoostFovOffset else Move.SprintFovOffset)
	if on and riding then
		Audio.play("DodgeWhoosh", { pitch = 0.9, volume = 0.6 })
		Juice.fovPunch(4, 0.3)
	elseif started then
		Audio.play("Sprint")
		Juice.fovPunch(3, 0.25)
		local root = humanoid and humanoid.RootPart
		if root then
			Juice.burst(root.Position - Vector3.new(0, 2.6, 0), Color3.fromRGB(220, 200, 160), 8, "smoke")
		end
	end
	if dust then
		dust.Enabled = on and not riding
	end
end

local function bindCharacter(character: Model)
	local h = character:WaitForChild("Humanoid", 10) :: Humanoid?
	local root = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	if not h or not root then
		return
	end
	humanoid = h
	sprinting = false
	h.WalkSpeed = Move.WalkSpeed
	Juice.fovOffset("Sprint", nil)

	local feet = Build.new("Attachment", { Name = "SprintDust", Position = Vector3.new(0, -2.8, 0), Parent = root })
	dust = Build.new("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/smoke_main.dds",
		Color = ColorSequence.new(Color3.fromRGB(230, 215, 180)),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1.8) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(0.35, 0.6),
		Speed = NumberRange.new(1, 3),
		SpreadAngle = Vector2.new(40, 40),
		Rate = 28,
		LightInfluence = 0.6,
		Enabled = false,
		Parent = feet,
	})
end

function MovementController.isSprinting(): boolean
	return sprinting
end

function MovementController.Init()
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	linesGui = Build.new("ScreenGui", {
		Name = "SpeedLines",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 1,
		Parent = playerGui,
	})

	local gui = Build.new("ScreenGui", { Name = "Movement", ResetOnSpawn = false, DisplayOrder = 5, Parent = playerGui })
	-- Botão de corrida no celular: acima do pulo, no canto inferior direito.
	touchButton = Build.button({
		Name = "Sprint",
		Text = "🏃",
		Color = Theme.BgLight,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -119, 1, -132),
		Size = UDim2.fromOffset(52, 52),
		TextSize = 26,
		Silent = true,
		Parent = gui,
	})
	Build.corner(UDim.new(1, 0)).Parent = touchButton
	local function refreshTouch()
		touchButton.Visible = isTouch()
		local size = gui.AbsoluteSize
		local stacked = size.X < 540 and size.Y >= 510
		touchButton.Position = if stacked then UDim2.new(.5,26,1,-34)
			elseif localPlayer:GetAttribute("BattleTarget") then UDim2.new(0,76,1,-122)
			else UDim2.new(1,-24,1,-122)
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refreshTouch)
	Players.LocalPlayer:GetAttributeChangedSignal("BattleTarget"):Connect(refreshTouch)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(refreshTouch)
	refreshTouch()

	-- Input Action System: Shift / L1 seguram; no toque o botão alterna.
	local inputs = ReplicatedStorage:FindFirstChild("Inputs") or Build.new("Folder", { Name = "Inputs", Parent = ReplicatedStorage })
	local context = Build.new("InputContext", { Name = "MovementContext", Priority = 100, Parent = inputs })
	local action = Build.new("InputAction", { Name = "Sprint", Parent = context })
	Build.new("InputBinding", { Name = "Keyboard", KeyCode = Enum.KeyCode.LeftShift, Parent = action })
	Build.new("InputBinding", { Name = "Gamepad", KeyCode = Enum.KeyCode.ButtonL1, Parent = action })
	Build.new("InputBinding", { Name = "Touch", UIButton = touchButton, Parent = action })
	action.Pressed:Connect(function()
		wantSprint = if isTouch() then not wantSprint else true
		Build.setButtonColor(touchButton, if wantSprint then Theme.Gold else Theme.BgLight)
		Build.pop(touchButton, 0.2)
	end)
	action.Released:Connect(function()
		if not isTouch() then
			wantSprint = false
		end
	end)

	RunService.PreRender:Connect(function(dt)
		local h = humanoid
		if not h or h.Health <= 0 then
			return
		end
		setSprinting(wantSprint and moving(h))
		local speed = speedFor(sprinting)
		if h.WalkSpeed ~= speed then
			h.WalkSpeed = speed
		end
		if sprinting then
			lineTimer -= dt
			if lineTimer <= 0 then
				lineTimer = 0.05
				spawnSpeedLine()
			end
		end
	end)
end

function MovementController.Start()
	localPlayer.CharacterAdded:Connect(bindCharacter)
	if localPlayer.Character then
		task.spawn(bindCharacter, localPlayer.Character)
	end
end

return MovementController
