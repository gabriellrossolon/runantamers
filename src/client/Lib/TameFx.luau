--!strict
-- Domado no mundo (pedido do dono, 19/12/2026), visto por todos: a criatura dá dois pulinhos
-- felizes soltando corações, gira encolhendo e vira uma bolinha de luz que voa em arco até o
-- Domador. Só visual: o servidor já entregou a criatura e remove o modelo depois de TameDuration.
-- Devolve um passo (now) -> terminou?, no mesmo formato do DefeatFx.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Juice = require(script.Parent.Juice)
local Audio = require(script.Parent.Audio)

local HOP = 0.55 -- dois pulinhos
local SHRINK = 0.32 -- gira e encolhe
local FLIGHT = 0.55 -- bolinha até o Domador
local PINK = Color3.fromRGB(255, 120, 170)

local function ownerRoot(userId: number): BasePart?
	local owner = Players:GetPlayerByUserId(userId)
	local character = owner and owner.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function orb(color: Color3): (BasePart, Trail)
	local ball = Instance.new("Part")
	ball.Name = "TameOrb"
	ball.Shape = Enum.PartType.Ball
	ball.Size = Vector3.one * 1.3
	ball.Material = Enum.Material.Neon
	ball.Color = color:Lerp(Color3.new(1, 1, 1), 0.35)
	ball.Anchored, ball.CanCollide, ball.CanQuery, ball.CanTouch, ball.CastShadow = true, false, false, false, false
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 12
	light.Brightness = 3
	light.Parent = ball
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 0.5, 0)
	a0.Parent = ball
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -0.5, 0)
	a1.Parent = ball
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = a0, a1
	trail.Color = ColorSequence.new(Color3.new(1, 1, 1), color)
	trail.Transparency = NumberSequence.new(0.1, 1)
	trail.Lifetime = 0.28
	trail.LightEmission = 1
	trail.FaceCamera = true
	trail.Parent = ball
	ball.Parent = Juice.folder()
	return ball, trail
end

return function(model: Model, color: Color3, ownerUserId: number): (number) -> boolean
	local start = os.clock()
	local pivot = model:GetPivot()
	local _, size = model:GetBoundingBox()
	local scale0 = model:GetScale()
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			item.CanCollide, item.CanTouch, item.CanQuery = false, false, false
		elseif item:IsA("BillboardGui") or item:IsA("ProximityPrompt") then
			item.Enabled = false
		end
	end
	local glow = Instance.new("Highlight")
	glow.FillColor = Color3.new(1, 1, 1)
	glow.OutlineColor = color
	glow.FillTransparency = 1
	glow.OutlineTransparency = 0.2
	glow.DepthMode = Enum.HighlightDepthMode.Occluded
	glow.Parent = model
	-- Corações e estrelinhas no primeiro pulo.
	local top = pivot.Position + Vector3.yAxis * (size.Y + 0.5)
	Juice.worldText(top, "♥", PINK, 44)
	task.delay(0.22, function()
		Juice.worldText(top + Vector3.new(1.2, 0.6, 0), "♥", PINK, 32)
	end)
	Juice.burst(top, color, 12, "star", 0.9)
	Audio.playAt("Sparkle", pivot.Position, { volume = 0.6, pitch = 1.5 })

	local ball: BasePart? = nil
	local from: Vector3? = nil
	local landed = false
	return function(now: number): boolean
		local age = now - start
		if age < HOP then
			if not model.Parent then return true end
			local a = age / HOP
			local hop = math.abs(math.sin(a * math.pi * 2)) * (1.6 - a * 0.5)
			local squash = 1 + 0.08 * math.sin(a * math.pi * 4)
			model:ScaleTo(scale0 * squash)
			model:PivotTo(pivot * CFrame.new(0, hop, 0) * CFrame.Angles(0, a * 0.6, 0))
			return false
		end
		if age < HOP + SHRINK then
			if not model.Parent then return true end
			local a = (age - HOP) / SHRINK
			local e = TweenService:GetValue(a, Enum.EasingStyle.Back, Enum.EasingDirection.In)
			model:ScaleTo(math.max(scale0 * 0.04, scale0 * (1 - e * 0.96)))
			model:PivotTo(pivot * CFrame.new(0, 1 + a * 2, 0) * CFrame.Angles(0, 0.6 + a * math.pi * 3, 0))
			glow.FillTransparency = 1 - a * 0.9
			return false
		end
		if not ball then
			-- Vira luz: estoura num brilho e a bolinha sai voando.
			from = pivot.Position + Vector3.yAxis * 3
			for _, item in model:GetDescendants() do
				if item:IsA("BasePart") then
					item.LocalTransparencyModifier = 1
				elseif item:IsA("Decal") or item:IsA("Texture") then
					item.Transparency = 1
				end
			end
			glow:Destroy()
			ball = (orb(color))
			Juice.burst(from :: Vector3, Color3.new(1, 1, 1), 1, "flash", 1.4)
			Juice.burst(from :: Vector3, color, 14, "spark")
			Audio.playAt("LassoThrow", from :: Vector3, { volume = 0.5, pitch = 1.4 })
		end
		local b = ball :: BasePart
		local root = ownerRoot(ownerUserId)
		local goal = if root then root.Position + Vector3.yAxis * 1 else (from :: Vector3)
		local a = math.clamp((age - HOP - SHRINK) / FLIGHT, 0, 1)
		local e = TweenService:GetValue(a, Enum.EasingStyle.Sine, Enum.EasingDirection.In)
		local p0 = from :: Vector3
		local apex = p0:Lerp(goal, 0.5) + Vector3.yAxis * (5 + (goal - p0).Magnitude * 0.12)
		local p = p0:Lerp(apex, e):Lerp(apex:Lerp(goal, e), e)
		b.CFrame = CFrame.new(p)
		if a >= 1 and not landed then
			landed = true
			Juice.burst(goal, color, 16, "spark")
			Juice.burst(goal, Color3.new(1, 1, 1), 8, "star", 0.8)
			Audio.playAt("Collect", goal, { volume = 0.7, pitch = 1.3 })
			local fade = TweenService:Create(b, TweenInfo.new(0.15), { Transparency = 1, Size = Vector3.one * 3 })
			fade.Completed:Once(function()
				b:Destroy()
			end)
			fade:Play()
			return true
		end
		return false
	end
end
