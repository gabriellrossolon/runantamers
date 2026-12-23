--!strict
-- Câmera segue o mouse (PC): com o mouse travado no centro, mover o mouse gira a câmera sem clicar e arrastar.
-- O cursor volta sozinho quando alguma tela precisa dele (ScreenGui com atributo NeedsCursor ligado: painéis,
-- captura, boas-vindas), com o chat/caixa de texto em foco ou o menu do Roblox aberto.
-- Alt esquerdo (ou o botão dos Ajustes) liga/desliga. Toque e controle não mudam.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Locale = require(Shared.Locale)
local Build = require(script.Parent.Parent.UI.Build)
local Theme = require(script.Parent.Parent.UI.Theme)
local Juice = require(script.Parent.Parent.Lib.Juice)
local Audio = require(script.Parent.Parent.Lib.Audio)

local CameraController = {}
CameraController.channeling = false
-- Mira no ombro por um tempo (magias de disparo: Cometa, Raio). os.clock() até quando vale.
CameraController.aimUntil = 0

CameraController.enabled = false -- preferência (SettingsController.MouseLock); padrão = câmera do Roblox (dono, 22/12/2026)
-- Direção que o corpo encara enquanto mirando em luta (a esquiva vira o corpo para onde rola).
CameraController.faceOverride = nil :: Vector3?
local locked = false
local playerGui: PlayerGui
local dot: Frame
local hint: TextLabel
local hintShown = false

local function isMouse(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
end

local function cursorNeeded(): boolean
	if GuiService.MenuIsOpen or UserInputService:GetFocusedTextBox() ~= nil then
		return true
	end
	for _, g in playerGui:GetChildren() do
		if g:IsA("ScreenGui") and g.Enabled and g:GetAttribute("NeedsCursor") then
			return true
		end
	end
	return false
end

local function showHint()
	if hintShown then
		return
	end
	hintShown = true
	hint.Text = Locale.t("hint.mouseLook")
	hint.Visible = true
	hint.TextTransparency = 1
	hint.TextStrokeTransparency = 1
	TweenService:Create(hint, Theme.Ease.Smooth, { TextTransparency = 0, TextStrokeTransparency = 0.4 }):Play()
	task.delay(5, function()
		local t = TweenService:Create(hint, TweenInfo.new(0.6), { TextTransparency = 1, TextStrokeTransparency = 1 })
		t.Completed:Once(function()
			hint.Visible = false
		end)
		t:Play()
	end)
end

local function setLocked(on: boolean)
	if locked == on then
		return
	end
	locked = on
	UserInputService.MouseIconEnabled = not on
	if on then
		showHint()
	else
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	end
end

function CameraController.setEnabled(on: boolean)
	CameraController.enabled = on
end

function CameraController.Init()
	playerGui = Players.LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui
	local gui = Build.new("ScreenGui", { Name = "Crosshair", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 4, Parent = playerGui })
	dot = Build.new("Frame", {
		Name = "Dot",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(8, 8),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.15,
		Visible = false,
		Parent = gui,
	}, { Build.corner(UDim.new(1, 0)), Build.new("UIStroke", { Thickness = 1.5, Color = Color3.fromRGB(30, 26, 48), Transparency = 0.3 }) })
	hint = Build.new("TextLabel", {
		Name = "Hint",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.7, 0),
		Size = UDim2.fromOffset(420, 26),
		BackgroundTransparency = 1,
		Font = Enum.Font.FredokaOne,
		TextSize = 20,
		TextColor3 = Color3.new(1, 1, 1),
		TextStrokeTransparency = 0.4,
		Visible = false,
		Parent = gui,
	})
	-- Sem "soltar o cursor" pelo Alt (dono, 19/12/2026): o Alt+Tab soltava o mouse sem querer. Todo menu
	-- tem atalho (G, K, Tab; Estábulo e Mercado pelos NPCs) e libera o cursor sozinho (atributo NeedsCursor).
end

function CameraController.Start()
	-- Deslocamento na direção da tela, inclusive ao andar para trás ou de lado.
	local offset = 0
	local turning: Humanoid? = nil
	local previousRotate = true
	local orientation: AlignOrientation? = nil
	local pivot: Attachment? = nil
	local function releaseAim()
		if orientation then orientation:Destroy() end
		if pivot then pivot:Destroy() end
		orientation, pivot = nil, nil
		if turning then
			turning.AutoRotate = previousRotate
			turning = nil
		end
		Juice.fovOffset("Aim", nil)
	end
	RunService:BindToRenderStep("SparkShoulder", Enum.RenderPriority.Camera.Value - 1, function(dt)
		local player = Players.LocalPlayer
		local char = player.Character
		local humanoid = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local camera = workspace.CurrentCamera
		if not humanoid or not root or not root:IsA("BasePart") or not camera then
			releaseAim()
			return
		end
		local zoom = (camera.Focus.Position - camera.CFrame.Position).Magnitude
		local fighting = player:GetAttribute("BattleTarget") ~= nil or CameraController.channeling
			or os.clock() < CameraController.aimUntil
		local aiming = fighting and (locked or not isMouse()) and not humanoid.Sit and humanoid.Health > 0 and not cursorNeeded()
		if turning and (turning ~= humanoid or not aiming) then releaseAim() end
		if not fighting and offset == 0 then return end
		if aiming then
			if not turning then
				turning = humanoid
				previousRotate = humanoid.AutoRotate
				humanoid.AutoRotate = false
				local anchor = Instance.new("Attachment")
				anchor.Name = "BattleFacing"
				anchor.Parent = root
				pivot = anchor
				local align = Instance.new("AlignOrientation")
				align.Mode = Enum.OrientationAlignmentMode.OneAttachment
				align.Attachment0 = anchor
				align.CFrame = root.CFrame.Rotation
				align.MaxTorque = 85000
				align.MaxAngularVelocity = 14
				align.Responsiveness = 28
				align.Parent = root
				orientation = align
			end
			-- M2 pertence ao segundo espaço do Grimório.
			local forward = CameraController.faceOverride or camera.CFrame.LookVector * Vector3.new(1, 0, 1)
			if orientation and forward.Magnitude > 0.05 then
				orientation.CFrame = CFrame.lookAlong(Vector3.zero, forward)
			end
		end
		local goal = if fighting then math.clamp((zoom - 1) * 0.42, 0, 3) else 0
		offset += (goal - offset) * (1 - math.exp(-dt * 10))
		if offset < 0.01 then offset = 0 end
		local shift = (camera.CFrame.RightVector + Vector3.yAxis * 0.23) * offset
		humanoid.CameraOffset = root.CFrame:VectorToObjectSpace(shift)
	end)
	-- Depois da câmera padrão: o PlayerModule recoloca MouseBehavior a cada quadro.
	RunService:BindToRenderStep("SparkMouseLook", Enum.RenderPriority.Camera.Value + 1, function()
		local want = CameraController.enabled and isMouse() and not cursorNeeded()
		setLocked(want)
		-- Sem ponto fixo no meio da tela (dono, 19/12/2026): a mira só aparece quando importa
		-- (o retículo das magias, em luta e ao mirar/canalizar).
		dot.Visible = false
		if want then
			UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		end
	end)
end

return CameraController
