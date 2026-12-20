--!strict
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Juice = require(script.Parent.Juice)
local player = Players.LocalPlayer
local Feedback = {}
local violet = Color3.fromRGB(206, 234, 255)
local mint = Color3.fromRGB(101, 255, 208)
local gold = Color3.fromRGB(255, 210, 86)
local cross: Frame
local marks: { Frame } = {}
local gems: { Frame } = {}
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

function Feedback.init(chargeHits: number)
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
	for i = 1, chargeHits do
		local gem = Instance.new("Frame")
		gem.Name = "Charge"
		gem.AnchorPoint = Vector2.one * 0.5
		gem.Position = UDim2.fromOffset((i - (chargeHits + 1) / 2) * 13, 31)
		gem.Rotation = 45
		gem.BorderSizePixel = 0
		local outline = Instance.new("UIStroke")
		outline.Color = Color3.fromRGB(43, 24, 76)
		outline.Thickness = 1.5
		outline.Parent = gem
		gem.Parent = cross
		gems[i] = gem
	end
	for i = 1, 16 do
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

-- Cor do retículo pela magia em uso (elemento). nil = padrão (branco/violeta do Pulso).
local tint: Color3? = nil
function Feedback.tint(color: Color3?)
	tint = color
end

function Feedback.sight(at: Vector2?, hit: boolean, ready: boolean, charge: number?, progress: number?)
	cross.Visible = at ~= nil
	if not at then return end
	cross.Position = UDim2.fromOffset(at.X, at.Y)
	local t = os.clock()
	local recoil = math.clamp(1 - (t - fired) / 0.24, 0, 1)
	local confirm = math.clamp(1 - (t - confirmed) / 0.22, 0, 1)
	local radius = (if progress then 39 - progress * 17 elseif hit then 12 else 16) + recoil * 10 + confirm * 5
	local count = charge or 0
	local full = count >= #gems
	local color = if confirm > 0 then hitColor elseif hit then (if full then gold else (tint or violet)) else (tint or Color3.new(1, 1, 1))
	for i, gem in gems do
		gem.Visible = charge ~= nil
		gem.Position = UDim2.fromOffset((i - (#gems + 1) / 2) * 13, if progress then 54 else 31)
		local size = if full then 7 + math.sin(t * 9) elseif i <= count then 7 else 5
		gem.Size = UDim2.fromOffset(size, size)
		gem.BackgroundColor3 = if full then gold elseif i <= count then violet else Color3.fromRGB(53, 42, 76)
		gem.BackgroundTransparency = if i <= count then 0 else 0.35
	end
	for i, mark in marks do
		local major = (i - 1) % 4 == 0
		mark.Visible = major or progress ~= nil
		if not mark.Visible then continue end
		local degrees = (i - 1) * 22.5 - 90 + (if progress then progress * 90 else 45 + confirm * 45)
		local a = math.rad(degrees)
		mark.Position = UDim2.fromOffset(math.cos(a) * radius, math.sin(a) * radius)
		mark.Rotation = degrees + 45
		local width = if major then 5 + confirm * 4 else 3
		mark.Size = UDim2.fromOffset(width, width)
		local lit = progress and i <= progress * 16
		mark.BackgroundColor3 = if lit then (if full then gold elseif tint then tint elseif hit then mint else violet) else color
		mark.BackgroundTransparency = if progress and not lit then 0.68 elseif ready or confirm > 0 then 0 else 0.62
	end
end

function Feedback.confirm(strong: boolean)
	confirmed = os.clock()
	hitColor = if strong then gold else mint
	Feedback.pulse(strong)
end

local Spells=require(game.ReplicatedStorage.Shared.Config.Spells)
local function gesture(character: Model, dir: Vector3, holding: boolean, kind: string?, left: boolean?)
	local pose = { direction = dir, stop = function() end }
	local side = if left then "Left" else "Right"
	local joint = character:FindFirstChild(side.."Shoulder", true) or character:FindFirstChild(side.." Shoulder", true)
	if not joint or not (joint:IsA("Motor6D") or joint:IsA("AnimationConstraint")) then return pose end
	local shoulder = joint :: any
	local torso = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
	if not torso or not torso:IsA("BasePart") then return pose end
	local start = os.clock()
	local support = kind == "Heal" or kind == "Buff"
	local duration = if support then 0.72 else 0.42
	local conn: RBXScriptConnection
	conn = RunService.PreSimulation:Connect(function()
		local age = os.clock() - start
		if (not holding and age >= duration) or not shoulder.Parent or not torso.Parent or not character.Parent then
			conn:Disconnect()
			return
		end
		local localDir = torso.CFrame:VectorToObjectSpace(pose.direction)
		local yaw = math.clamp(math.atan2(-localDir.X, -localDir.Z), -1.15, 1.15)
		local pitch = math.pi / 2 + math.asin(math.clamp(localDir.Y, -0.8, 0.8))
		local rot = CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch + (if holding then 0.37 + 0.05 * math.sin(age * 6) else 0.16 * math.sin(age * 14)), 0, 0)
		if joint:IsA("AnimationConstraint") and not shoulder.Attachment0 then return end
		local axis = if joint:IsA("Motor6D") then joint.C0.Rotation else shoulder.Attachment0.CFrame.Rotation
		local blend = math.clamp(if holding then age / 0.18 else math.min(0.88 + age / 0.065, (duration - age) / 0.24), 0, 1)
		if support then
			local rise = 1 - (1 - math.min(age / 0.4, 1))^3
			local sign = if left then -1 else 1
			if kind == "Heal" then
				-- Abre as mãos do centro do peito para os lados.
				rot = CFrame.Angles(0, sign * (0.36 - rise * 1.55), 0) * CFrame.Angles(1.1 + rise * 0.82, 0, 0)
			else
				-- Ergue os braços acima da cabeça para invocar o raio.
				rot = CFrame.Angles(0, 0, sign * 0.38) * CFrame.Angles(1 + rise * 1.95, 0, 0)
			end
			blend = math.min(blend, age / 0.12)
		end
		shoulder.Transform = shoulder.Transform:Lerp(axis:Inverse() * rot * axis, blend)
	end)
	pose.stop = function() conn:Disconnect() end
	return pose
end

function Feedback.hold(character: Model)
	return gesture(character, character:GetPivot().LookVector, true)
end
-- Gesto aditivo no ombro, depois do Animator. R6 e R15 usam eixos locais diferentes.
function Feedback.cast(character: Model, dir: Vector3, mine: boolean, charged: boolean?, spell: string?, tintColor: Color3?, mastery: number?)
	local def=spell and Spells.Defs[spell]
	local kind=def and def.Kind
	local level=mastery or 1
	if mine then
		fired = os.clock()
		Juice.fovPunch(if charged then -4 else -2, 0.22)
		Feedback.pulse(false)
	end
	if kind ~= "Stream" then gesture(character, dir, false, kind) end
	if kind == "Heal" or kind == "Buff" then gesture(character, dir, false, kind, true) end
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	if not hand or not hand:IsA("BasePart") then return end
	local color = tintColor or (if charged then gold else violet)
	Juice.burst(hand.Position, color, 5+level, "star", 0.5+.06*level)
	if level>=3 then
		Juice.burst(hand.Position,color,if level>=5 then 12 else 6,"spark",.86)
		if level>=5 and mine then Juice.shake(.09) end
	end
	local glow = Instance.new("PointLight")
	glow.Color = color
	glow.Range = 7+level
	glow.Brightness = 4
	glow.Parent = hand
	TweenService:Create(glow, TweenInfo.new(0.32), { Brightness = 0 }):Play()
	game:GetService("Debris"):AddItem(glow, 0.35)
end
return Feedback
