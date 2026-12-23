--!strict
-- Troca de líder em luta (só para quem trocou): faixa rápida entrando de lado com o retrato 3D,
-- "VAI, NOME!" e o nome do ataque de entrada. Some sozinha; nunca bloqueia clique.
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Locale = require(Shared.Locale)
local CreatureVisual = require(script.Parent.Parent.Lib.CreatureVisual)
local FormFx = require(script.Parent.Parent.Lib.FormFx)
local Build = require(script.Parent.Build)
local Theme = require(script.Parent.Theme)

local SwapBanner = {}

local gui: ScreenGui? = nil
local current: Frame? = nil
local white = Color3.new(1, 1, 1)
local ink = Color3.fromRGB(14, 22, 38)

local function screen(): ScreenGui
	if gui and gui.Parent then
		return gui
	end
	gui = Build.new("ScreenGui", {
		Name = "SwapBanner", ResetOnSpawn = false, DisplayOrder = 24, IgnoreGuiInset = true,
		Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
	})
	return gui :: ScreenGui
end

local function portrait(parent: GuiObject, species: string, stage: number?)
	local viewport = Build.new("ViewportFrame", {
		Name = "Portrait", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(215, 215, 225), LightColor = white,
		LightDirection = Vector3.new(-1, -1.2, 0.8), ZIndex = 3, Parent = parent,
	})
	local ok, model = pcall(CreatureVisual.model, species, stage)
	if not ok or not model then
		return
	end
	local _, size = model:GetBoundingBox()
	model:PivotTo(CFrame.new(0, -size.Y / 2, 0) * CFrame.Angles(0, math.rad(-35), 0))
	model.Parent = viewport
	FormFx.preview(model)
	local cam = Instance.new("Camera")
	cam.FieldOfView = 34
	local r = size.Magnitude / 2
	cam.CFrame = CFrame.lookAt(Vector3.new(0, r * 0.25, -r * 2.3), Vector3.new(0, size.Y * 0.05, 0))
	cam.Parent = viewport
	viewport.CurrentCamera = cam
end

function SwapBanner.show(species: string, entranceId: string, color: Color3, stage: number?, awakening: boolean?)
	if current then
		current:Destroy()
		current = nil
	end
	local root = screen()
	local holder = Build.new("Frame", {
		Name = "Banner", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, -480, 0.34, 0),
		Size = UDim2.fromOffset(440, 96), BackgroundColor3 = white, BorderSizePixel = 0, Parent = root,
	})
	-- Cor da espécie à esquerda, sumindo para a direita.
	local fade = Build.gradient(ink:Lerp(color, 0.55), ink:Lerp(color, 0.15), 0)
	fade.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.02), NumberSequenceKeypoint.new(0.78, 0.1), NumberSequenceKeypoint.new(1, 1),
	})
	fade.Parent = holder
	local stripe = Build.new("Frame", {
		Name = "Stripe", Position = UDim2.new(0, 0, 1, -5), Size = UDim2.new(0.86, 0, 0, 5),
		BackgroundColor3 = color:Lerp(white, 0.25), BorderSizePixel = 0, ZIndex = 2, Parent = holder,
	})
	local top = stripe:Clone()
	top.Position = UDim2.fromOffset(0, 0)
	top.Size = UDim2.new(0.6, 0, 0, 3)
	top.Parent = holder
	local face = Build.new("Frame", {
		Name = "Face", Position = UDim2.fromOffset(18, -18), Size = UDim2.fromOffset(120, 120),
		BackgroundTransparency = 1, ZIndex = 3, Parent = holder,
	})
	portrait(face, species, stage)
	local title = Build.text({
		Name = "Go", Position = UDim2.fromOffset(146, 10), Size = UDim2.fromOffset(280, 50),
		TextXAlignment = Enum.TextXAlignment.Left, Text = if awakening then Locale.t("skill." .. entranceId) else Locale.t("battle.go", { name = string.upper(species) }),
		TextColor3 = white, MaxTextSize = 42, ZIndex = 3, Parent = holder,
	})
	Build.text({
		Name = "Entrance", Position = UDim2.fromOffset(148, 58), Size = UDim2.fromOffset(270, 26),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = if awakening then string.upper(species) else `{Locale.t("battle.entrance")} • {Locale.t("skill." .. entranceId)}`,
		TextColor3 = color:Lerp(white, 0.55), MaxTextSize = 20, Font = Theme.FontBody, ZIndex = 3, Parent = holder,
	})
	local scale = Build.new("UIScale", { Parent = holder })
	local cam = workspace.CurrentCamera
	if cam then
		scale.Scale = math.clamp(math.min(cam.ViewportSize.X / 1100, cam.ViewportSize.Y / 640), 0.62, 1.1)
	end
	current = holder
	TweenService:Create(holder, TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Position = UDim2.new(0, 0, 0.34, 0),
	}):Play()
	title.Position = UDim2.fromOffset(186, 10)
	TweenService:Create(title, TweenInfo.new(0.36, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(146, 10) }):Play()
	task.delay(if awakening then .82 else 1.15, function()
		if current ~= holder then
			return
		end
		local out = TweenService:Create(holder, TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Position = UDim2.new(0, -480, 0.34, 0),
		})
		out.Completed:Once(function()
			if current == holder then
				current = nil
			end
			holder:Destroy()
		end)
		out:Play()
	end)
end

return SwapBanner
