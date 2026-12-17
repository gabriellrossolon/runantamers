--!strict
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Juice = require(script.Parent.Juice)
local player = Players.LocalPlayer
local Feedback = {}
local violet = Color3.fromRGB(192, 154, 255)
local mint = Color3.fromRGB(101, 255, 208)
local gold = Color3.fromRGB(255, 210, 86)
local cross: Frame
local marks: { Frame } = {}
local fired = -1
local confirmed = -1
local hitColor = mint

function Feedback.pulse(heavy: boolean)
	if not Juice.shakeEnabled then return end
	local h = Instance.new("HapticEffect")
	h.Type = if heavy then Enum.HapticEffectType.GameplayCollision else Enum.HapticEffectType.UIClick
	h.Parent = player.PlayerGui
	h:Play()
	game:GetService("Debris"):AddItem(h, 1)
end

function Feedback.init()
	local gui = Instance.new("ScreenGui")
	gui.Name = "ArcaneSight"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 6
	gui.Parent = player.PlayerGui
	cross = Instance.new("Frame")
	cross.BackgroundTransparency = 1
	cross.Visible = false
	cross.Size = UDim2.fromOffset(0, 0)
	cross.Parent = gui
	for i = 1, 4 do
		local mark = Instance.new("Frame")
		mark.BorderSizePixel = 0
		mark.AnchorPoint = Vector2.one * 0.5
		mark.Rotation = i * 90
		local edge = Instance.new("UIStroke")
		edge.Color = Color3.fromRGB(32, 18, 62)
		edge.Transparency = 0.28
		edge.Parent = mark
		mark.Parent = cross
		marks[i] = mark
	end
end

function Feedback.sight(at: Vector2?, hit: boolean, ready: boolean)
	cross.Visible = at ~= nil
	if not at then return end
	cross.Position = UDim2.fromOffset(at.X, at.Y)
	local t = os.clock()
	local recoil = math.clamp(1 - (t - fired) / 0.24, 0, 1)
	local confirm = math.clamp(1 - (t - confirmed) / 0.22, 0, 1)
	local radius = (if hit then 11 else 16) + recoil * 10 + confirm * 5
	local color = if confirm > 0 then hitColor elseif hit then violet else Color3.new(1, 1, 1)
	for i, mark in marks do
		local degrees = i * 90 + (if confirm > 0 then 45 else 0)
		local a = math.rad(degrees)
		mark.Position = UDim2.fromOffset(math.cos(a) * radius, math.sin(a) * radius)
		mark.Rotation = degrees
		mark.Size = UDim2.fromOffset(6 + confirm * 6, if hit then 3 else 2)
		mark.BackgroundColor3 = color
		mark.BackgroundTransparency = if ready or confirm > 0 then 0 else 0.62
	end
end

function Feedback.confirm(strong: boolean)
	confirmed = os.clock()
	hitColor = if strong then gold else mint
	Feedback.pulse(strong)
end

-- Gesto aditivo no ombro, depois do Animator. R6 e R15 usam eixos locais diferentes.
function Feedback.cast(character: Model, dir: Vector3, mine: boolean)
	if mine then
		fired = os.clock()
		Juice.fovPunch(-2, 0.22)
		Feedback.pulse(false)
	end
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	if not hand or not hand:IsA("BasePart") then return end
	local color = violet
	Juice.burst(hand.Position, color, 6, "star", 0.55)
	local glow = Instance.new("PointLight")
	glow.Color = color
	glow.Range = 8
	glow.Brightness = 4
	glow.Parent = hand
	TweenService:Create(glow, TweenInfo.new(0.32), { Brightness = 0 }):Play()
	game:GetService("Debris"):AddItem(glow, 0.35)
	local joint = character:FindFirstChild("RightShoulder", true) or character:FindFirstChild("Right Shoulder", true)
	if not joint or not (joint:IsA("Motor6D") or joint:IsA("AnimationConstraint")) then return end
	local shoulder = joint :: any
	local torso = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
	if not torso or not torso:IsA("BasePart") then return end
	local start = os.clock()
	local conn: RBXScriptConnection
	conn = RunService.PreSimulation:Connect(function()
		local age = os.clock() - start
		if age >= 0.42 or not shoulder.Parent or not torso.Parent then
			conn:Disconnect()
			return
		end
		local localDir = torso.CFrame:VectorToObjectSpace(dir)
		local yaw = math.clamp(math.atan2(-localDir.X, -localDir.Z), -1.15, 1.15)
		local pitch = math.pi / 2 + math.asin(math.clamp(localDir.Y, -0.8, 0.8))
		local rot = CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch + 0.16 * math.sin(age * 14), 0, 0)
		local axis = if joint:IsA("Motor6D") then joint.C0.Rotation else shoulder.Attachment0.CFrame.Rotation
		local blend = math.clamp(math.min(age / 0.065, (0.42 - age) / 0.24), 0, 1)
		shoulder.Transform = shoulder.Transform:Lerp(axis:Inverse() * rot * axis, blend)
	end)
end
return Feedback
