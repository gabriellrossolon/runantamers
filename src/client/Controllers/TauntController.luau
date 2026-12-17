--!strict
-- Provocar (GDD §2b): o jogador mira um monstro selvagem com a câmera e aperta G (controle: R1,
-- celular: botão). O servidor decide tudo: o monstro ruge, corre até o jogador e ataca primeiro,
-- e o líder escolhido pula na frente para defender. Aqui só mira, intenção e juice local.
--   Mira: o monstro livre mais perto do centro da tela, dentro do alcance (Config.Combat.TauntRange).
--   Juice: contorno vermelho + placa "G Provocar" no alvo (pop ao trocar), grito "Ei!" na cabeça,
--   som, leve soco de FOV. Sem alvo: "?" e som de erro baixinho.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Commands = require(script.Parent.Parent.Lib.Commands)
local Locale = require(Shared.Locale)
local Theme = require(script.Parent.Parent.UI.Theme)
local Build = require(script.Parent.Parent.UI.Build)
local Audio = require(script.Parent.Parent.Lib.Audio)
local Juice = require(script.Parent.Parent.Lib.Juice)
local BattleController = require(script.Parent.BattleController)

local TauntController = {}

local localPlayer = Players.LocalPlayer
local Cfg = Config.Combat
local AIM_CONE = math.rad(9) -- folga além do tamanho aparente do monstro
local ANGRY = Color3.fromRGB(255, 80, 60)

local playerGui: PlayerGui
local target: Model? = nil
local highlight: Highlight
local marker: BillboardGui
local markerScale: UIScale
local touchButton: TextButton
local context: InputContext
local lastTaunt = 0

local function busy(): boolean
	local state = BattleController.state()
	if state and state.InBattle then
		return true
	end
	if localPlayer:GetAttribute("BattleTarget") ~= nil then
		return true
	end
	for _, g in playerGui:GetChildren() do
		if g:IsA("ScreenGui") and g.Enabled and g:GetAttribute("NeedsCursor") then
			return true
		end
	end
	return false
end

local function character(): (BasePart?, Humanoid?)
	local char = localPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health <= 0 then
		return nil, nil
	end
	return root, humanoid
end

-- O monstro livre mais perto do centro da tela, dentro do alcance.
local function findTarget(): Model?
	local root = character()
	local camera = workspace.CurrentCamera
	if not root or not camera then
		return nil
	end
	local eye = camera.CFrame.Position
	local look = camera.CFrame.LookVector
	local best: Model? = nil
	local bestScore = math.huge
	for _, m in CollectionService:GetTagged("WildCreature") do
		if not m:IsA("Model") or not m.Parent or m:GetAttribute("ReservedBy") ~= nil or m:GetAttribute("Stunned") then
			continue
		end
		local pos = m:GetPivot().Position
		local size = m:GetExtentsSize()
		local radius = size.Magnitude / 2
		if (pos - root.Position).Magnitude > Cfg.TauntRange + radius then
			continue
		end
		local center = pos + Vector3.new(0, size.Y * 0.4, 0)
		local to = center - eye
		local dist = to.Magnitude
		if dist < 0.1 then
			continue
		end
		local angle = math.acos(math.clamp(to.Unit:Dot(look), -1, 1))
		local allowed = math.atan(radius / dist) + AIM_CONE
		if angle <= allowed then
			local score = angle / allowed + dist / 400
			if score < bestScore then
				bestScore = score
				best = m
			end
		end
	end
	return best
end

local function setTarget(m: Model?)
	if m == target then
		return
	end
	target = m
	highlight.Adornee = m
	highlight.Enabled = m ~= nil
	marker.Adornee = m and m.PrimaryPart
	marker.Enabled = m ~= nil
	if m then
		marker.StudsOffsetWorldSpace = Vector3.new(0, m:GetExtentsSize().Y + 2.2, 0)
		markerScale.Scale = 0.3
		TweenService:Create(markerScale, Theme.Ease.Pop, { Scale = 1 }):Play()
		Audio.play("UiHover", { volume = 0.35, pitch = 0.9 })
	end
end

function TauntController.taunt()
	local root, humanoid = character()
	if not root or not humanoid or busy() then
		return
	end
	local t = os.clock()
	if t - lastTaunt < Cfg.TauntCooldown then
		return
	end
	local m = target
	local spawnId = m and m:GetAttribute("SpawnId") :: string?
	if not m or not spawnId then
		Juice.worldText(root.Position + Vector3.new(0, 3.5, 0), "?", Theme.TextDim, 30)
		Audio.play("Error", { volume = 0.3 })
		Build.shake(touchButton, 4)
		return
	end
	lastTaunt = t
	Commands.attack(spawnId)
	-- Grito do jogador (os outros veem a reação do monstro, vinda do servidor).
	Juice.worldText(root.Position + Vector3.new(0, 3.5, 0), Locale.t("battle.tauntShout"), ANGRY, 46)
	Audio.play("Notify", { pitch = 1.5, volume = 0.7 })
	Juice.fovPunch(-4, 0.3)
	Build.pop(touchButton, 0.2)
	pcall(function()
		humanoid:PlayEmote("point")
	end)
	setTarget(nil)
end

function TauntController.Init()
	playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui
	highlight = Build.new("Highlight", {
		Name = "TauntTarget",
		FillTransparency = 1,
		OutlineColor = ANGRY,
		OutlineTransparency = 0.1,
		DepthMode = Enum.HighlightDepthMode.Occluded,
		Enabled = false,
		Parent = playerGui,
	})
	marker = Build.new("BillboardGui", {
		Name = "TauntMarker",
		Size = UDim2.fromOffset(142, 36),
		AlwaysOnTop = true,
		LightInfluence = 0,
		MaxDistance = 200,
		Enabled = false,
		Parent = playerGui,
	})
	local chip = Build.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Parent = marker,
	}, { Build.corner(UDim.new(0, 12)), Build.gradient(Color3.fromRGB(41,49,74), Color3.fromRGB(14,22,38)), Build.stroke(ANGRY, 1.6) })
	markerScale = Build.scaleOf(chip)
	local keyLabel = Build.text({
		Name = "Key",
		Size = UDim2.new(0, 32, 1, -8),
		Position = UDim2.fromOffset(6, 4),
		Text = "G",
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.1,
		TextColor3 = Color3.fromRGB(150, 30, 40),
		TextStrokeTransparency = 1,
		MaxTextSize = 18,
		Parent = chip,
	})
	Build.corner(UDim.new(1, 0)).Parent = keyLabel
	Build.text({
		Name = "Label",
		Size = UDim2.new(1, -46, 1, -6),
		Position = UDim2.fromOffset(42, 3),
		Text = Locale.t("battle.taunt"),
		MaxTextSize = 18,
		Parent = chip,
	})
	local function refreshKey()
		local preferred = UserInputService.PreferredInput
		keyLabel.Text = if preferred == Enum.PreferredInput.Gamepad then "R1" elseif preferred == Enum.PreferredInput.Touch then "!" else "G"
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refreshKey)
	refreshKey()

	-- Celular: botão grande à direita, só aparece com alvo na mira.
	local gui = Build.new("ScreenGui", { Name = "Taunt", ResetOnSpawn = false, DisplayOrder = 7, Parent = playerGui })
	touchButton = Build.new("TextButton", {
		Name = "TauntButton",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -14, 1, -134),
		Size = UDim2.fromOffset(90, 56),
		BackgroundColor3 = Color3.new(1, 1, 1),
		AutoButtonColor = false,
		Text = "",
		Visible = false,
		Parent = gui,
	}, { Build.corner(UDim.new(0, 12)), Build.gradient(Color3.fromRGB(41,49,74), Color3.fromRGB(14,22,38)), Build.stroke(ANGRY, 1.6) })
	Build.text({ Size = UDim2.new(1, -12, 0, 30), Position = UDim2.new(0, 6, 0.5, -15), Text = Locale.t("battle.taunt"), MaxTextSize = 18, Parent = touchButton })
	touchButton.Activated:Connect(TauntController.taunt)

	local inputs = ReplicatedStorage:FindFirstChild("Inputs") or Build.new("Folder", { Name = "Inputs", Parent = ReplicatedStorage })
	context = Build.new("InputContext", { Name = "TauntContext", Priority = 1400, Enabled = true, Parent = inputs })
	local action = Build.new("InputAction", { Name = "Taunt", Parent = context })
	Build.new("InputBinding", { Name = "Key", KeyCode = Enum.KeyCode.G, Parent = action })
	Build.new("InputBinding", { Name = "Pad", KeyCode = Enum.KeyCode.ButtonR1, Parent = action })
	action.Pressed:Connect(TauntController.taunt)
end

function TauntController.Start()
	local nextScan = 0
	RunService.PreRender:Connect(function()
		local t = os.clock()
		if t < nextScan then
			return
		end
		nextScan = t + 0.1
		local free = not busy()
		context.Enabled = free
		setTarget(if free then findTarget() else nil)
		touchButton.Visible = target ~= nil and UserInputService.PreferredInput == Enum.PreferredInput.Touch
	end)
end

return TauntController
