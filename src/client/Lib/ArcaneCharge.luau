--!strict
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local Audio = require(script.Parent.Audio)
local Juice = require(script.Parent.Juice)
local Feedback = require(script.Parent.CombatFeedback)

local Charge = {}
local white = Color3.new(1, 1, 1)
local violet = Color3.fromRGB(197, 226, 255)
local amber = Color3.fromRGB(251, 248, 224)

local function orb(parent: Instance, size: number, color: Color3): Part
	local part = Instance.new("Part")
	part.Name = "ArcaneLight"
	part.Shape = Enum.PartType.Ball
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
	part.Material = Enum.Material.Neon
	part.Size = Vector3.one * size
	part.Color = color
	part.Parent = parent
	return part
end

function Charge.begin(character: Model, element: Color3?)
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not hand or not hand:IsA("BasePart") or not root or not root:IsA("BasePart") then return nil end
	local group = Instance.new("Folder")
	group.Name = "ArcaneCharge"
	group.Parent = Juice.folder()
	local core = orb(group, 0.1, white)
	local light = Instance.new("PointLight")
	light.Range = 9
	light.Parent = core
	local seal = orb(group, 1, violet)
	seal.Name = "PalmSeal"
	seal.Shape = Enum.PartType.Block
	seal.Transparency = 1
	local rune = Instance.new("Decal")
	rune.Face = Enum.NormalId.Back
	rune.Texture = Juice.PFX.ritual
	rune.Parent = seal
	local floor = seal:Clone()
	floor.Name = "CasterSeal"
	local floorRune = floor:FindFirstChildOfClass("Decal") :: Decal
	floorRune.Face = Enum.NormalId.Top
	floorRune.Transparency = 1
	floor.Parent = group
	local ground = RaycastParams.new()
	ground.FilterType = Enum.RaycastFilterType.Exclude
	ground.FilterDescendantsInstances = { character, Juice.folder() }
	ground.RespectCanCollide = true
	local nextGround = 0
	local groundY: number? = nil
	local motes: { Part } = {}
	local trails: { Trail } = {}
	for i = 1, 3 do
		local bead = orb(group, 0.14, violet)
		local a, b = Instance.new("Attachment"), Instance.new("Attachment")
		a.Position, b.Position = Vector3.yAxis * 0.06, -Vector3.yAxis * 0.06
		a.Parent, b.Parent = bead, bead
		local trail = Instance.new("Trail")
		trail.Attachment0, trail.Attachment1 = a, b
		trail.FaceCamera = true
		trail.Lifetime = 0.14
		trail.LightEmission = 1
		trail.WidthScale = NumberSequence.new(1, 0)
		trail.Transparency = NumberSequence.new(0.05, 1)
		trail.Parent = bead
		trails[i] = trail
		motes[i] = bead
	end
	local hum = Audio.sustain("CaptureStart")
	local ready = false
	local nextSpark = 0
	local lastColor: Color3? = nil
	local pose = Feedback.hold(character)
	local function update(age: number, progress: number, dir: Vector3, empowered: boolean)
		if not hand.Parent or not root.Parent then return false end
		pose.direction = dir
		local color = element or (if empowered then amber else violet)
		local center = hand.Position + dir * 0.55 + Vector3.yAxis * 0.22
		local size = 0.14 + progress ^ 1.5 * 0.63 + 0.05 * math.sin(age * 14)
		core.Position = center
		core.Size = Vector3.one * size
		light.Brightness = 0.4 + progress * 2.5
		local frame = CFrame.lookAlong(center, dir)
		local width = 1.1 + 2.55 * progress
		seal.Size = Vector3.new(width, width, 0.04)
		seal.CFrame = frame * CFrame.Angles(0, 0, age * 1.9)
		rune.Transparency = 0.44 - progress * 0.4
		if age >= nextGround then
			nextGround = age + 0.06
			local hit = workspace:Raycast(root.Position, -Vector3.yAxis * 5.5, ground)
			groundY = if hit and hit.Normal.Y > 0.96 then hit.Position.Y else nil
		end
		local y = groundY
		if y then
			local diameter = 2 + 4.4 * (1 - (1 - progress) ^ 3)
			floor.Size = Vector3.new(diameter, 0.03, diameter)
			floor.CFrame = CFrame.new(root.Position.X, y + 0.075, root.Position.Z) * CFrame.Angles(0, -age * 1.25, 0)
			floorRune.Transparency = 0.58 - 0.36 * progress
		else
			floorRune.Transparency = 1
		end
		if lastColor ~= color then
			lastColor = color
			light.Color = color
			core.Color = color:Lerp(white, 0.24)
			rune.Color3 = Color3.new(color.R * 1.65, color.G * 1.65, color.B * 1.65)
			floorRune.Color3 = rune.Color3
			for i, bead in motes do
				bead.Color = color
				trails[i].Color = ColorSequence.new(white, color)
			end
		end
		for i, bead in motes do
			local theta = age * 6 + progress * 3 + i * math.pi * 2 / 3
			local r = 1.65 - progress * 0.68
			bead.Position = frame:PointToWorldSpace(Vector3.new(math.cos(theta) * r, math.sin(theta) * r, math.sin(theta * 2) * 0.42))
		end
		if age >= nextSpark then
			nextSpark = age + 0.14
			Juice.burst(center, color, 2, "spark", 0.35)
		end
		if hum and hum.Parent then
			hum.PlaybackSpeed = 0.48 + progress * 0.72
			hum.Volume = if Audio.enabled then (if ready then 0.09 else 0.12 + progress * 0.18) else 0
		end
		Juice.fovOffset("Conjure", -5 * progress)
		if progress >= 1 and not ready then
			ready = true
			Audio.play("Sparkle", { pitch = 1.45, volume = 0.8 })
			Feedback.pulse(false)
			Juice.burst(center, color, 10, "star", 0.65)
		end
		return true
	end
	local function finish(release: boolean)
		pose.stop()
		Juice.fovOffset("Conjure", nil)
		if hum and hum.Parent then
			TweenService:Create(hum, TweenInfo.new(0.1), { Volume = 0 }):Play()
			Debris:AddItem(hum, 0.12)
		end
		if release and lastColor then
			Juice.burst(core.Position, light.Color, 1, "flash", 0.9)
			Juice.burst(core.Position, light.Color, 9, "spark", 0.7)
		end
		group:Destroy()
	end
	return { update = update, finish = finish }
end

return Charge
