--!strict
-- Tela de "domado!" (pedido do dono, 19/12/2026): emocionante sem cansar.
--  * epic(): primeira vez que a espécie entra na coleção (ou a primeira captura do tutorial).
--    Fundo escurece, raios, "NOVA ESPÉCIE!", criatura 3D girando, nome, raridade/variante/tamanho,
--    Força contando e o carimbo "Registrado no Bestiário". Fecha com um toque (ou sozinha) e a carta
--    voa para o time.
--  * toast(): espécie repetida. Notificação compacta na lateral (MVP §7) com retrato 3D, nome e
--    "DOMADO!"; não trava nada. Clique abre Criaturas. Rara ou com variante ganha brilho extra.
-- Só apresentação: os dados já vieram confirmados do servidor (CaptureEnded).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Locale = require(Shared.Locale)
local Format = require(Shared.Util.Format)
local Formulas = require(Shared.Util.Formulas)
local CreatureVisual = require(script.Parent.Parent.Lib.CreatureVisual)
local FormFx = require(script.Parent.Parent.Lib.FormFx)
local Theme = require(script.Parent.Theme)
local Build = require(script.Parent.Build)
local ElementBadge = require(script.Parent.ElementBadge)
local ClassBadge = require(script.Parent.ClassBadge)
local Audio = require(script.Parent.Parent.Lib.Audio)
local Juice = require(script.Parent.Parent.Lib.Juice)
local VariantFx = require(script.Parent.Parent.Lib.VariantFx)

export type Payload = {
	Species: string,
	Variant: string?, -- elemento da variante (Config/Variants) ou nil
	Size: string,
	Rarity: string,
	Level: number?, -- nível em que foi domado (Config/Levels)
	TutorialHint: boolean?,
}

local TameReveal = {}

local gui: ScreenGui? = nil
local current: (() -> ())? = nil -- fecha o que estiver na tela (só um por vez)

local function screen(): ScreenGui
	if gui and gui.Parent then
		return gui
	end
	gui = Build.new("ScreenGui", {
		Name = "TameReveal",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 26,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
	})
	return gui :: ScreenGui
end

local function fit(scale: UIScale, base: number)
	local function rescale()
		local vp = workspace.CurrentCamera.ViewportSize
		scale.Scale = math.clamp(math.min(vp.Y / base, vp.X / (base * 1.2)), 0.55, 1.1)
	end
	rescale()
	return workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
end

local function rarityColor(rarity: string): Color3
	local def = Config.Rarities[rarity]
	return if def then def.Color else Theme.Gold
end

-- Criatura 3D num ViewportFrame. Devolve o modelo e a altura (para girar no lugar).
local function portrait(parent: GuiObject, payload: Payload, distance: number): (Model?, number)
	local viewport = Build.new("ViewportFrame", {
		Name = "Portrait",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(215, 215, 225),
		LightColor = Color3.new(1, 1, 1),
		LightDirection = Vector3.new(-1, -1.2, 0.8),
		ZIndex = parent.ZIndex + 1,
		Parent = parent,
	})
	local ok, model = pcall(CreatureVisual.model, payload.Species)
	if not ok or not model then
		return nil, 0
	end
	pcall(CreatureVisual.applyVariants, model, payload.Species, payload.Variant, payload.Size, false)
	VariantFx.uiAura(viewport, payload.Variant)
	local _, size = model:GetBoundingBox()
	model:PivotTo(CFrame.new(0, -size.Y / 2, 0))
	model.Parent = viewport
	FormFx.preview(model)
	local cam = Instance.new("Camera")
	cam.FieldOfView = 38
	local r = size.Magnitude / 2
	cam.CFrame = CFrame.lookAt(Vector3.new(0, r * 0.3, -r * distance), Vector3.new(0, size.Y * 0.04, 0))
	cam.Parent = viewport
	viewport.CurrentCamera = cam
	return model, size.Y
end

local function chip(parent: Instance, text: string, bg: Color3, order: number): Frame
	local frame = Build.new("Frame", {
		Name = "Chip",
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 30),
		BackgroundColor3 = bg,
		LayoutOrder = order,
		Parent = parent,
	}, { Build.corner(UDim.new(1, 0)), Build.stroke(bg:Lerp(Color3.new(1, 1, 1), 0.45), 1.5) })
	Build.new("UIPadding", { PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14), Parent = frame })
	Build.text({
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
		Text = text,
		TextColor3 = Theme.BgDark,
		TextStrokeTransparency = 1,
		MaxTextSize = 20,
		TextScaled = false,
		TextSize = 20,
		Parent = frame,
	})
	return frame
end

local function details(payload: Payload): { string }
	local bits = {}
	if payload.Variant then
		table.insert(bits, Locale.t("var.tag"))
	end
	if payload.Size ~= "Normal" then
		table.insert(bits, Locale.t(`size.{payload.Size}`))
	end
	return bits
end

-- Destino da carta ao fechar: a fileira do time na HUD de batalha (se existir).
local function teamTarget(): GuiObject?
	local battle = Players.LocalPlayer.PlayerGui:FindFirstChild("Battle")
	local target = battle and battle:FindFirstChild("Team", true)
	return if target and target:IsA("GuiObject") and target.Visible then target else nil
end

-- Confete de estrelinhas na tela, saindo do centro do quadro.
local function confetti(parent: GuiObject, color: Color3, count: number)
	for i = 1, count do
		local star = Build.text({
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.42),
			Size = UDim2.fromOffset(26, 26),
			Text = if i % 3 == 0 then "✦" else "★",
			TextColor3 = if i % 2 == 0 then color else Theme.Gold,
			TextStrokeTransparency = 1,
			MaxTextSize = 26,
			ZIndex = 4,
			Parent = parent,
		})
		local angle = (i / count) * math.pi * 2 + math.random() * 0.4
		local dist = 220 + math.random() * 200
		local dur = 0.9 + math.random() * 0.5
		TweenService:Create(star, TweenInfo.new(dur, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
			Position = UDim2.new(0.5, math.cos(angle) * dist, 0.42, math.sin(angle) * dist * 0.75),
			Rotation = math.random(-180, 180),
		}):Play()
		local fade = TweenService:Create(star, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, dur - 0.3), { TextTransparency = 1 })
		fade.Completed:Once(function()
			star:Destroy()
		end)
		fade:Play()
	end
end

-- Faixa de brilho que atravessa um quadro (UIGradient deslizando).
local function shine(frame: GuiObject, delay: number)
	local sheen = Build.new("Frame", {
		Name = "Sheen",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.55,
		ZIndex = frame.ZIndex + 6,
		Parent = frame,
	}, { Build.corner(Theme.Corner) })
	local gradient = Build.new("UIGradient", {
		Rotation = 20,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.42, 1),
			NumberSequenceKeypoint.new(0.5, 0.2),
			NumberSequenceKeypoint.new(0.58, 1),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Offset = Vector2.new(-1, 0),
		Parent = sheen,
	})
	local tween = TweenService:Create(gradient, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut, 0, false, delay), { Offset = Vector2.new(1, 0) })
	tween.Completed:Once(function()
		sheen:Destroy()
	end)
	tween:Play()
end

-- Primeira vez da espécie: a revelação completa.
function TameReveal.epic(payload: Payload)
	if current then
		current()
	end
	local holder = screen()
	local color = rarityColor(payload.Rarity)
	local rarityIndex = Config.Rarities[payload.Rarity] and Config.Rarities[payload.Rarity].Index or 1

	local dim = Build.new("TextButton", {
		Name = "Dim",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Text = "",
		ZIndex = 1,
		Parent = holder,
	})
	Build.new("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.35),
			NumberSequenceKeypoint.new(0.5, 0),
			NumberSequenceKeypoint.new(1, 0.35),
		}),
		Rotation = 90,
		Parent = dim,
	})
	TweenService:Create(dim, TweenInfo.new(0.35, Enum.EasingStyle.Quad), { BackgroundTransparency = 0.38 }):Play()

	local stage = Build.new("Frame", {
		Name = "Stage",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.48),
		Size = UDim2.fromOffset(560, 620),
		BackgroundTransparency = 1,
		ZIndex = 2,
		Parent = holder,
	})
	local stageScale = Build.new("UIScale", { Parent = stage })
	local fitConn = fit(stageScale, 860)
	local popScale = Build.new("UIScale", { Name = "Pop", Scale = 0.2, Parent = Build.new("Frame", {
		Name = "PopHost", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 2, Parent = stage,
	}) })
	local host = popScale.Parent :: Frame

	-- Raios e brilho girando atrás da criatura.
	local glow = Build.new("ImageLabel", {
		Name = "Glow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.4),
		Size = UDim2.fromOffset(620, 620),
		BackgroundTransparency = 1,
		Image = "rbxassetid://12082081459",
		ImageColor3 = color,
		ImageTransparency = 0.25,
		ZIndex = 2,
		Parent = host,
	})
	local rays = Build.text({
		Name = "Rays",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.4),
		Size = UDim2.fromOffset(560, 560),
		Text = "✺",
		TextColor3 = color:Lerp(Color3.new(1, 1, 1), 0.3),
		TextTransparency = 0.6,
		TextStrokeTransparency = 1,
		MaxTextSize = 540,
		ZIndex = 3,
		Parent = host,
	})

	local header = Build.text({
		Name = "Header",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 30),
		Size = UDim2.new(1, 0, 0, 64),
		Text = Locale.t("cap.new"),
		TextColor3 = Theme.Gold,
		TextStrokeColor3 = Color3.fromRGB(60, 30, 0),
		TextStrokeTransparency = 0,
		MaxTextSize = 60,
		TextTransparency = 1,
		ZIndex = 8,
		Parent = stage,
	})
	local headerScale = Build.new("UIScale", { Scale = 2.4, Parent = header })

	local view = Build.new("Frame", {
		Name = "View",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.4),
		Size = UDim2.fromOffset(360, 320),
		BackgroundTransparency = 1,
		ZIndex = 5,
		Parent = host,
	})
	local model, height = portrait(view, payload, 2.6)

	local name = Build.text({
		Name = "Name",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.66, 0),
		Size = UDim2.new(1, 0, 0, 62),
		Text = VariantFx.name(payload.Species, payload.Variant),
		TextColor3 = if payload.Variant then VariantFx.color(payload.Variant):Lerp(Color3.new(1, 1, 1), 0.25) else color:Lerp(Color3.new(1, 1, 1), 0.15),
		TextStrokeColor3 = Color3.fromRGB(15, 12, 28),
		TextStrokeTransparency = 0,
		MaxTextSize = 58,
		TextTransparency = 1,
		ZIndex = 8,
		Parent = stage,
	})
	local chips = Build.new("Frame", {
		Name = "Chips",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.66, 66),
		Size = UDim2.new(1, 0, 0, 30),
		BackgroundTransparency = 1,
		ZIndex = 8,
		Parent = stage,
	}, { Build.list(Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center) })
	if payload.Level then
		chip(chips, Locale.t("lvl.short", { n = payload.Level }), Theme.Gold, 0)
	end
	chip(chips, Locale.t(`rarity.{payload.Rarity}`), color, 1)
	local element = Formulas.elementOf({ Species = payload.Species, Element = payload.Variant })
	if element then
		ElementBadge.chip(chips, element, 30, Locale.t(`el.{element}`), { LayoutOrder = 2, ZIndex = 8 })
	end
	-- Classe da espécie (Config/Classes): a função dela no time, logo na revelação.
	ClassBadge.chip(chips, payload.Species, 30, { LayoutOrder = 2, ZIndex = 8 })
	for i, bit in details(payload) do
		chip(chips, bit, if i == 1 and payload.Variant then VariantFx.color(payload.Variant):Lerp(Color3.new(1, 1, 1), 0.35) else Theme.Gold, i + 2)
	end
	local chipsScale = Build.new("UIScale", { Scale = 0, Parent = chips })
	local power = Formulas.creaturePower({ Species = payload.Species, Element = payload.Variant, Size = payload.Size, Level = payload.Level })
	local powerLabel = Build.text({
		Name = "Power",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.66, 106),
		Size = UDim2.new(1, 0, 0, 30),
		Text = "",
		TextColor3 = Color3.fromRGB(255, 180, 120),
		MaxTextSize = 28,
		ZIndex = 8,
		Parent = stage,
	})
	local stamp = Build.text({
		Name = "Stamp",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 150, 0.4, 118),
		Size = UDim2.fromOffset(250, 44),
		Rotation = -9,
		Text = "📖 " .. Locale.t("tame.bestiary"),
		TextColor3 = Theme.Gold,
		BackgroundColor3 = Color3.fromRGB(40, 26, 12),
		BackgroundTransparency = 0.1,
		MaxTextSize = 20,
		TextTransparency = 1,
		ZIndex = 9,
		Visible = false,
		Parent = stage,
	})
	Build.corner(UDim.new(0, 10)).Parent = stamp
	Build.stroke(Theme.Gold, 2.5).Parent = stamp
	Build.padding(6).Parent = stamp
	local stampScale = Build.new("UIScale", { Scale = 3, Parent = stamp })
	local tapLabel = Build.text({
		Name = "Tap",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, 0),
		Size = UDim2.new(1, 0, 0, 26),
		Text = Locale.t("tame.tap"),
		TextColor3 = Theme.TextDim,
		MaxTextSize = 22,
		TextTransparency = 1,
		ZIndex = 8,
		Parent = stage,
	})
	local tip: TextLabel? = nil
	if payload.TutorialHint then
		local label = Build.text({
			Name = "Tip",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -34),
			Size = UDim2.fromOffset(380, 44),
			Text = "⬅ " .. Locale.t("hint.equip"),
			BackgroundColor3 = Theme.Gold,
			BackgroundTransparency = 0,
			TextColor3 = Theme.BgDark,
			TextStrokeTransparency = 1,
			MaxTextSize = 22,
			ZIndex = 9,
			Visible = false,
			Parent = stage,
		})
		Build.corner(UDim.new(0, 22)).Parent = label
		Build.padding(6).Parent = label
		tip = label
	end

	-- Sequência: estouro -> título cai -> criatura -> nome -> chips/Força -> carimbo -> "toque".
	local start = os.clock()
	Audio.play("CaptureSuccess")
	Audio.play("Fanfare", { volume = 0.85 })
	Juice.flash(Color3.new(1, 1, 1), 0.5)
	TweenService:Create(popScale, TweenInfo.new(0.55, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	TweenService:Create(headerScale, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out, 0, false, 0.1), { Scale = 1 }):Play()
	TweenService:Create(header, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, 0.1), { TextTransparency = 0 }):Play()
	confetti(stage, color, 26)
	if rarityIndex >= 3 then
		task.delay(0.15, function()
			Audio.play("RareReveal", { volume = 0.7 })
		end)
	end
	task.delay(0.45, function()
		if not name.Parent then return end
		Audio.play("EggReveal", { volume = 0.6, pitch = 1.15 })
		name.Position = UDim2.new(0.5, 0, 0.66, 18)
		TweenService:Create(name, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { TextTransparency = 0, Position = UDim2.new(0.5, 0, 0.66, 0) }):Play()
	end)
	task.delay(0.7, function()
		if not chips.Parent then return end
		TweenService:Create(chipsScale, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		Build.countTo(powerLabel, 0, power, 0.7, function(n)
			return `💪 {Locale.t("inv.strength", { n = Format.number(math.floor(n + 0.5)) })}`
		end)
		Audio.play("UiHover", { pitch = 1.4, volume = 0.5 })
	end)
	task.delay(1.25, function()
		if not stamp.Parent then return end
		stamp.Visible = true
		TweenService:Create(stamp, TweenInfo.new(0.12), { TextTransparency = 0 }):Play()
		local slam = TweenService:Create(stampScale, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 1 })
		slam.Completed:Once(function()
			Juice.shake(0.12)
			Audio.play("Purchase", { pitch = 0.8, volume = 0.6 })
			Build.pop(stamp, 0.12)
		end)
		slam:Play()
	end)
	task.delay(1.6, function()
		if tapLabel.Parent then
			TweenService:Create(tapLabel, TweenInfo.new(0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { TextTransparency = 0.15 }):Play()
		end
		local label = tip
		if label and label.Parent then
			label.Visible = true
			Build.pop(label, 0.3)
			Audio.play("Sparkle", { pitch = 1.3 })
		end
	end)

	local spin = RunService.PreRender:Connect(function()
		local t = os.clock() - start
		rays.Rotation = t * 30
		glow.Rotation = -t * 12
		glow.ImageTransparency = 0.25 + 0.1 * math.sin(t * 3)
		if model and model.Parent then
			-- Gira devagar e dá um pulinho feliz a cada volta.
			local hop = math.max(0, math.sin(t * 4.2)) ^ 3 * height * 0.12
			model:PivotTo(CFrame.new(0, -height / 2 + hop, 0) * CFrame.Angles(0, math.pi + t * 1.1, 0))
		end
	end)

	local closed = false
	local inputConn: RBXScriptConnection? = nil
	local function close()
		if closed then return end
		closed = true
		if current == close then current = nil end
		spin:Disconnect()
		fitConn:Disconnect()
		if inputConn then inputConn:Disconnect() end
		TweenService:Create(dim, TweenInfo.new(0.3), { BackgroundTransparency = 1 }):Play()
		for _, label in { header, name, powerLabel, tapLabel, stamp } do
			TweenService:Create(label, TweenInfo.new(0.2), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
		stamp.Visible = false
		chips.Visible = false
		if tip then tip.Visible = false end
		-- A criatura (com o brilho) encolhe e voa até o time.
		local target = teamTarget()
		local fly = TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.In)
		if target then
			local inset = game:GetService("GuiService"):GetGuiInset()
			local center = target.AbsolutePosition + target.AbsoluteSize / 2 + inset
			local vp = workspace.CurrentCamera.ViewportSize
			TweenService:Create(stage, fly, { Position = UDim2.fromScale(center.X / vp.X, center.Y / vp.Y) }):Play()
		end
		local shrink = TweenService:Create(popScale, fly, { Scale = 0.05 })
		shrink.Completed:Once(function()
			if target then
				Build.pop(target, 0.25)
				Build.flash(target, color, 0.35)
			end
			Audio.play("Equip", { pitch = 1.3 })
			dim:Destroy()
			stage:Destroy()
		end)
		shrink:Play()
	end
	current = close
	-- Toque/clique/tecla fecha depois de um instante (sem pular a revelação sem querer).
	local minTime = if payload.TutorialHint then 1.8 else 1.1
	local function skip()
		if os.clock() - start >= minTime then
			close()
		end
	end
	dim.Activated:Connect(skip)
	inputConn = UserInputService.InputBegan:Connect(function(input, processed)
		if processed and input.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
		local k = input.KeyCode
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
			or k == Enum.KeyCode.Space or k == Enum.KeyCode.Return or k == Enum.KeyCode.E or k == Enum.KeyCode.ButtonA then
			skip()
		end
	end)
	task.delay(if payload.TutorialHint then 6 else 4.6, close)
end

-- Espécie repetida: notificação compacta na lateral.
function TameReveal.toast(payload: Payload, onOpen: (() -> ())?)
	if current then
		current()
	end
	local holder = screen()
	local color = rarityColor(payload.Rarity)
	local rarityIndex = Config.Rarities[payload.Rarity] and Config.Rarities[payload.Rarity].Index or 1
	local special = rarityIndex >= 3 or payload.Variant ~= nil or payload.Size ~= "Normal"

	local anchor = Build.new("Frame", {
		Name = "ToastAnchor",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -16, 0.38, 0),
		Size = UDim2.fromOffset(330, 92),
		BackgroundTransparency = 1,
		Parent = holder,
	})
	local scale = Build.new("UIScale", { Parent = anchor })
	local fitConn = fit(scale, 820)
	local card = Build.new("TextButton", {
		Name = "Toast",
		Position = UDim2.fromOffset(380, 0),
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		AutoButtonColor = false,
		Text = "",
		ZIndex = 2,
		Parent = anchor,
	}, {
		Build.corner(Theme.Corner),
		Build.gradient(Color3.new(color.R * 0.45, color.G * 0.45, color.B * 0.45):Lerp(Theme.BgLight, 0.4), Theme.BgDark),
		Build.stroke(color, if special then 3 else 2),
	})
	local ring = Build.new("Frame", {
		Name = "Ring",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 10, 0.5, 0),
		Size = UDim2.fromOffset(74, 74),
		BackgroundColor3 = Color3.new(1, 1, 1),
		ZIndex = 3,
		Parent = card,
	}, { Build.corner(UDim.new(1, 0)), Build.gradient(color:Lerp(Color3.new(1, 1, 1), 0.3), color:Lerp(Theme.BgDark, 0.55)), Build.stroke(Color3.new(1, 1, 1), 2) })
	local model, height = portrait(ring, payload, 2.4)
	local nameLabel = Build.text({
		Name = "Name",
		Position = UDim2.fromOffset(96, 12),
		Size = UDim2.new(1, -106, 0, 32),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = VariantFx.name(payload.Species, payload.Variant),
		TextColor3 = if payload.Variant then VariantFx.color(payload.Variant):Lerp(Color3.new(1, 1, 1), 0.3) else color:Lerp(Color3.new(1, 1, 1), 0.2),
		MaxTextSize = 30,
		ZIndex = 4,
		Parent = card,
	})
	local bits = { Locale.t("cap.result.Success"), Locale.t(`rarity.{payload.Rarity}`) }
	if payload.Level then
		table.insert(bits, 2, Locale.t("lvl.short", { n = payload.Level }))
	end
	for _, bit in details(payload) do
		table.insert(bits, bit)
	end
	Build.text({
		Name = "Info",
		Position = UDim2.fromOffset(96, 48),
		Size = UDim2.new(1, -106, 0, 22),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = table.concat(bits, "  •  "),
		TextColor3 = Theme.Text,
		MaxTextSize = 19,
		ZIndex = 4,
		Parent = card,
	})
	local badge = Build.text({
		Name = "Check",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, 72, 0, 18),
		Size = UDim2.fromOffset(28, 28),
		Text = "✓",
		BackgroundColor3 = Theme.Good,
		BackgroundTransparency = 0,
		TextColor3 = Color3.new(1, 1, 1),
		MaxTextSize = 20,
		ZIndex = 6,
		Parent = card,
	})
	Build.corner(UDim.new(1, 0)).Parent = badge
	Build.stroke(Color3.new(1, 1, 1), 2).Parent = badge
	local badgeScale = Build.new("UIScale", { Scale = 0, Parent = badge })

	local start = os.clock()
	Audio.play("CaptureSuccess", { volume = 0.75 })
	TweenService:Create(card, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(0, 0) }):Play()
	task.delay(0.28, function()
		if not badge.Parent then return end
		TweenService:Create(badgeScale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		Audio.play("Sparkle", { volume = 0.5, pitch = 1.5 })
		Build.pop(nameLabel, 0.12)
	end)
	shine(card, 0.35)
	if special then
		task.delay(0.2, function()
			Audio.play("RareReveal", { volume = 0.45, pitch = 1.1 })
		end)
		shine(card, 1.1)
	end
	local spin = RunService.PreRender:Connect(function()
		if model and model.Parent then
			local t = os.clock() - start
			local hop = math.max(0, math.sin(t * 5)) ^ 3 * height * 0.1
			model:PivotTo(CFrame.new(0, -height / 2 + hop, 0) * CFrame.Angles(0, math.pi + t * 1.4, 0))
		end
	end)

	local closed = false
	local function close()
		if closed then return end
		closed = true
		if current == close then current = nil end
		local out = TweenService:Create(card, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Position = UDim2.fromOffset(380, 0) })
		out.Completed:Once(function()
			spin:Disconnect()
			fitConn:Disconnect()
			anchor:Destroy()
		end)
		out:Play()
	end
	current = close
	card.MouseEnter:Connect(function()
		TweenService:Create(Build.scaleOf(card), Theme.Ease.Quick, { Scale = 1.04 }):Play()
	end)
	card.MouseLeave:Connect(function()
		TweenService:Create(Build.scaleOf(card), Theme.Ease.Quick, { Scale = 1 }):Play()
	end)
	card.Activated:Connect(function()
		Audio.play("UiClick")
		close()
		if onOpen then
			onOpen()
		end
	end)
	task.delay(if special then 3.4 else 2.8, close)
end

return TameReveal
