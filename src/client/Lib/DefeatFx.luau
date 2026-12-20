--!strict
local Juice = require(script.Parent.Juice)
local Audio = require(script.Parent.Audio)
local Config = require(game:GetService("ReplicatedStorage").Shared.Config)

-- Tomba mantendo o ponto mais baixo da caixa do corpo no chão.
-- O modelo já saiu da tabela de spawns do servidor e não aceita interações.
return function(model: Model, ground: Vector3, color: Color3): (number) -> boolean
	local start = os.clock()
	local pivot = model:GetPivot()
	local box, size = model:GetBoundingBox()
	local relative = box:ToObjectSpace(pivot)
	local pieces: { BasePart } = {}
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			item.CanCollide, item.CanTouch, item.CanQuery = false, false, false
			if item.Transparency < 1 then table.insert(pieces, item) end
		elseif item:IsA("BillboardGui") or item:IsA("Highlight") or item:IsA("ParticleEmitter") then
			item.Enabled = false
		end
	end
	local landed = false
	local pulse = 0
	local glow = Instance.new("Highlight")
	glow.FillColor = color
	glow.OutlineColor = color:Lerp(Color3.new(1, 1, 1), 0.5)
	glow.DepthMode = Enum.HighlightDepthMode.Occluded
	glow.Parent = model
	Audio.playAt("Roar", ground, { volume = 0.52, pitch = 0.72 })
	return function(now: number): boolean
		if not model.Parent then return true end
		local t = math.clamp((now - start) / Config.Combat.DefeatDuration, 0, 1)
		local fall = math.clamp(t / 0.34, 0, 1)
		local rebound = math.clamp((t - 0.34) / 0.13, 0, 1)
		local angle = fall ^ 2 * 1.52 - 0.14 * math.sin(rebound * math.pi)
		local rotation = box.Rotation * CFrame.Angles(0, 0, -angle)
		local y = (math.abs(rotation.RightVector.Y) * size.X + math.abs(rotation.UpVector.Y) * size.Y
			+ math.abs(rotation.LookVector.Y) * size.Z) * 0.5
		local drift = box.RightVector * (size.X * 0.26 * fall ^ 2)
		local center = ground + Vector3.new(drift.X, y, drift.Z)
		model:PivotTo(CFrame.new(center) * rotation * relative)
		if fall >= 1 and not landed then
			landed = true
			Juice.shockwave(ground, color, math.clamp(size.Magnitude, 4, 11))
			Juice.burst(ground + Vector3.yAxis * 0.3, Color3.fromRGB(209, 185, 157), 14, "dust", 0.85)
			Audio.playAt("Hit", ground, { volume = 0.8, pitch = 0.57 })
		end
		local dissolve = math.clamp((t - 0.43) / 0.53, 0, 1)
		glow.FillTransparency = 0.86 - math.sin(dissolve * math.pi) * 0.68
		glow.OutlineTransparency = math.max(0.35, dissolve)
		if dissolve > 0 then
			for _, part in pieces do
				local height = math.clamp((part.Position.Y - ground.Y) / math.max(2 * y, 0.1), 0, 1)
				part.LocalTransparencyModifier = math.clamp((dissolve - height * 0.45) / 0.55, 0, 1)
			end
			if now >= pulse and dissolve < 1 then
				pulse = now + 0.07
				local point = center + Vector3.yAxis * ((2 * dissolve - 1) * y)
				Juice.burst(point, color, 5, "specs", 0.8)
				Juice.burst(point, color:Lerp(Color3.new(1, 1, 1), 0.5), 3, "spark", 0.55)
			end
		end
		if t >= 1 then
			glow:Destroy()
			Juice.burst(center, color, 8, "star", 0.65)
			Audio.playAt("Sparkle", center, { volume = 0.45, pitch = 0.83 })
			return true
		end
		return false
	end
end
