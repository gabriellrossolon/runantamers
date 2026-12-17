--!strict
-- Domar com comida (GDD §4). 1) Seletor de comida (gosto já descoberto em cada carta).
-- 2) Minigame de alimentar: a comida corre na barra; aperte na faixa verde e ela voa até a boca.
-- O cliente só desenha o indicador (mesma fórmula do servidor, relógio sincronizado) e envia
-- "apertei". Resultado sempre vem do servidor. Juice: zoom, comida em arco, mordida, "NHAM!",
-- pitch subindo, tremor, partículas, carta de recompensa e confete ao domar.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Net = require(Shared.Net)
local Commands = require(script.Parent.Parent.Lib.Commands)
local Locale = require(Shared.Locale)
local Format = require(Shared.Util.Format)
local Formulas = require(Shared.Util.Formulas)
local CreatureVisual = require(Shared.CreatureVisual)
local Theme = require(script.Parent.Parent.UI.Theme)
local Build = require(script.Parent.Parent.UI.Build)
local PanelLib = require(script.Parent.Parent.UI.Panel)
local Audio = require(script.Parent.Parent.Lib.Audio)
local Juice = require(script.Parent.Parent.Lib.Juice)
local WorldFxController = require(script.Parent.WorldFxController)
local StateController = require(script.Parent.StateController)

local CaptureController = {}

local gui: ScreenGui
local root: Frame
local titleLabel: TextLabel
local subLabel: TextLabel
local bar: Frame
local zone: Frame
local indicator: Frame
local pipsRow: Frame
local livesRow: Frame
local timerFill: Frame
local hitButton: TextButton
local fleeButton: TextButton
local readyLabel: TextLabel
local inputContext: InputContext
local uiScale: UIScale
local hintLabel: TextLabel
-- Primeira captura da vida do jogador: mostra dicas (tutorial).
local tutorialCapture = false

local session: any = nil
local hitCount = 0

local function serverNow(): number
	return workspace:GetServerTimeNow()
end

local function rarityColor(rarity: string): Color3
	return Config.Rarities[rarity].Color
end

local function creaturePosition(): Vector3?
	if not session then
		return nil
	end
	local model = WorldFxController.wildModel(session.SpawnId)
	if model and model.Parent then
		session.LastPos = model:GetPivot().Position + Vector3.new(0, 3, 0)
	end
	return session.LastPos
end

local function rebuildPips()
	for _, c in pipsRow:GetChildren() do
		if c:IsA("Frame") then
			c:Destroy()
		end
	end
	for i = 1, session.HitsNeeded do
		local filled = i <= session.Hits
		Build.new("Frame", {
			Name = `Pip{i}`,
			LayoutOrder = i,
			Size = UDim2.fromOffset(22, 22),
			BackgroundColor3 = if filled then Theme.Gold else Theme.BgDark,
			Parent = pipsRow,
		}, { Build.corner(UDim.new(1, 0)), Build.stroke(Theme.Gold, 2) })
	end
	for _, c in livesRow:GetChildren() do
		if c:IsA("TextLabel") then
			c:Destroy()
		end
	end
	for i = 1, session.MaxFailures do
		local alive = i <= session.MaxFailures - session.Failures
		Build.text({
			Name = `Life{i}`,
			LayoutOrder = i,
			Size = UDim2.fromOffset(24, 24),
			Text = if alive then "❤" else "🖤",
			TextColor3 = if alive then Theme.Bad else Theme.Locked,
			MaxTextSize = 22,
			Parent = livesRow,
		})
	end
end

local function placeZone(animate: boolean)
	local goal = {
		Position = UDim2.fromScale(session.ZoneCenter, 0.5),
		Size = UDim2.fromScale(session.ZoneWidth, 1),
	}
	if animate then
		TweenService:Create(zone, TweenInfo.new(0.25, Enum.EasingStyle.Back), goal):Play()
	else
		zone.Position = goal.Position
		zone.Size = goal.Size
	end
end

local function floatText(text: string, color: Color3)
	local label = Build.text({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(indicator.Position.X.Scale, 0, 0, -10),
		Size = UDim2.fromOffset(220, 44),
		Text = text,
		TextColor3 = color,
		TextStrokeTransparency = 0,
		MaxTextSize = 38,
		ZIndex = 20,
		Parent = bar,
	})
	Build.pop(label, 0.6)
	TweenService:Create(label, TweenInfo.new(0.7, Enum.EasingStyle.Quad), {
		Position = label.Position - UDim2.fromOffset(0, 60),
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	}):Play()
	task.delay(0.75, function()
		label:Destroy()
	end)
end

local function hintText(): string
	local preferred = UserInputService.PreferredInput
	if preferred == Enum.PreferredInput.KeyboardAndMouse then
		return Locale.t("hint.captureKey")
	elseif preferred == Enum.PreferredInput.Gamepad then
		return Locale.t("hint.capturePad")
	end
	return Locale.t("hint.capture")
end

local function showHint()
	hintLabel.Text = hintText()
	hintLabel.Visible = true
	local scale = Build.scaleOf(hintLabel)
	scale.Scale = 0
	task.delay(0.35, function()
		if hintLabel.Visible then
			TweenService:Create(scale, TweenInfo.new(0.5, Enum.EasingStyle.Elastic), { Scale = 1 }):Play()
			Audio.play("Notify")
		end
	end)
end

local function hideHint()
	if not hintLabel.Visible then
		return
	end
	local t = TweenService:Create(Build.scaleOf(hintLabel), Theme.Ease.In, { Scale = 0 })
	t.Completed:Once(function()
		hintLabel.Visible = false
	end)
	t:Play()
end

-- ===== Intro da captura (só visual) =====
-- Personagem vira pra criatura, "!" de surpresa, laço de energia da mão até a criatura,
-- anéis se fechando em volta dela e faixas de cinema. O laço pulsa nos acertos e treme nos erros.
local letterTop: Frame
local letterBottom: Frame
local lasso: { Beam: Beam, Target: Attachment, Conn: RBXScriptConnection, Pulse: number, Wobble: number }? = nil

local function letterbox(on: boolean)
	local h = if on then UDim2.fromScale(1, 0.075) else UDim2.fromScale(1, 0)
	TweenService:Create(letterTop, TweenInfo.new(0.35, Enum.EasingStyle.Quad), { Size = h }):Play()
	TweenService:Create(letterBottom, TweenInfo.new(0.35, Enum.EasingStyle.Quad), { Size = h }):Play()
end

local function surprise(model: Model, color: Color3)
	local part = model.PrimaryPart
	if not part then
		return
	end
	local bb = Build.new("BillboardGui", {
		Name = "Surprise",
		Adornee = part,
		Size = UDim2.fromScale(3, 3),
		StudsOffset = Vector3.new(0, 4.5, 0),
		AlwaysOnTop = true,
		LightInfluence = 0,
		Parent = Juice.folder(),
	})
	local label = Build.text({ Size = UDim2.fromScale(1, 1), Text = "!", TextColor3 = color, TextStrokeTransparency = 0, MaxTextSize = 100, Parent = bb })
	local scale = Build.scaleOf(label)
	scale.Scale = 0
	TweenService:Create(scale, TweenInfo.new(0.45, Enum.EasingStyle.Elastic), { Scale = 1 }):Play()
	task.delay(0.8, function()
		TweenService:Create(label, TweenInfo.new(0.25), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		task.delay(0.3, function()
			bb:Destroy()
		end)
	end)
end

local function closingRings(model: Model, color: Color3)
	local part = model.PrimaryPart
	if not part then
		return
	end
	for i = 1, 3 do
		task.delay((i - 1) * 0.12, function()
			local bb = Build.new("BillboardGui", {
				Adornee = part,
				Size = UDim2.fromScale(16, 16),
				AlwaysOnTop = false,
				LightInfluence = 0,
				Parent = Juice.folder(),
			})
			local ring = Build.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				Parent = bb,
			}, { Build.corner(UDim.new(1, 0)) })
			local stroke = Build.stroke(color, 5)
			stroke.Parent = ring
			TweenService:Create(bb, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = UDim2.fromScale(4, 4) }):Play()
			local fade = TweenService:Create(stroke, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 1, Thickness = 2 })
			fade.Completed:Once(function()
				bb:Destroy()
			end)
			fade:Play()
			Audio.play("Sparkle", { pitch = 0.8 + i * 0.2, volume = 0.5 })
		end)
	end
end

local function lassoStop(success: boolean)
	local l = lasso
	if not l then
		return
	end
	lasso = nil
	l.Conn:Disconnect()
	local beam = l.Beam
	if success then
		-- Laço aperta e some.
		TweenService:Create(beam, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Width0 = 0, Width1 = 0, CurveSize0 = 0, CurveSize1 = 0 }):Play()
	else
		-- Laço arrebenta: tremida e some rápido.
		beam.CurveSize0 = 6
		beam.CurveSize1 = -6
		TweenService:Create(beam, TweenInfo.new(0.15), { Width0 = 0, Width1 = 0 }):Play()
	end
	task.delay(0.35, function()
		beam:Destroy()
		l.Target:Destroy()
	end)
end

local function lassoStart(model: Model, color: Color3)
	lassoStop(false)
	local character = Players.LocalPlayer.Character
	local part = model.PrimaryPart
	if not character or not part then
		return
	end
	-- Mão direita (R15 e R6 têm RightGripAttachment); sem ela, sai do tronco.
	local from = (character:FindFirstChild("RightGripAttachment", true) or character:FindFirstChild("RootAttachment", true)) :: Attachment?
	if not from then
		return
	end
	local target = Build.new("Attachment", { Name = "LassoTarget", Parent = part })
	local beam = Build.new("Beam", {
		Name = "Lasso",
		Attachment0 = from,
		Attachment1 = target,
		Texture = "rbxasset://textures/particles/sparkles_main.dds",
		TextureMode = Enum.TextureMode.Static,
		TextureLength = 2,
		TextureSpeed = 2.5,
		Width0 = 0,
		Width1 = 0,
		CurveSize0 = 5,
		CurveSize1 = -3,
		FaceCamera = true,
		LightEmission = 1,
		LightInfluence = 0,
		Segments = 30,
		Color = ColorSequence.new(Color3.new(1, 1, 1), color),
		Parent = Juice.folder(),
	})
	TweenService:Create(beam, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Width0 = 0.35, Width1 = 0.6 }):Play()
	Audio.play("LassoThrow")
	local state = { Beam = beam, Target = target, Conn = (nil :: any) :: RBXScriptConnection, Pulse = 0, Wobble = 0 }
	state.Conn = RunService.PreRender:Connect(function(dt)
		local t = os.clock()
		state.Pulse = math.max(0, state.Pulse - dt * 4)
		state.Wobble = math.max(0, state.Wobble - dt * 3)
		local shake = state.Wobble * math.sin(t * 60) * 4
		beam.CurveSize0 = 2 + math.sin(t * 3) * 0.8 + shake
		beam.CurveSize1 = -1.5 + math.cos(t * 2.5) * 0.6 - shake
		if beam.Width0 > 0.05 then
			beam.Width0 = 0.35 + state.Pulse * 0.6
			beam.Width1 = 0.6 + state.Pulse * 0.9
		end
	end)
	lasso = state
end

local function lassoPulse()
	if lasso then
		lasso.Pulse = 1
	end
end

local function lassoWobble()
	if lasso then
		lasso.Wobble = 1
	end
end

-- ===== Comida voando até a boca (só visual) =====
-- Acerto: a comida faz um arco da mão até a boca, o monstro morde (pulo + "NHAM!").
-- Erro: a comida passa raspando, quica no chão e some.
local function handPosition(): Vector3?
	local character = Players.LocalPlayer.Character
	local hand = character and (character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm") or character:FindFirstChild("HumanoidRootPart")) :: BasePart?
	return hand and hand.Position
end

local function throwFood(hit: boolean, perfect: boolean?)
	local s = session
	local from = handPosition()
	local to = creaturePosition()
	if not s or not from or not to then
		return
	end
	local item = Config.Food.ById[s.FoodId]
	local carrier = Build.new("Part", {
		Name = "ThrownFood",
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Transparency = 1,
		Size = Vector3.one * 0.2,
		CFrame = CFrame.new(from),
		Parent = Juice.folder(),
	})
	local bb = Build.new("BillboardGui", { Size = UDim2.fromScale(2.6, 2.6), LightInfluence = 0, AlwaysOnTop = true, Parent = carrier })
	local icon = Build.text({ Size = UDim2.fromScale(1, 1), Text = item and item.Icon or "🍖", MaxTextSize = 80, TextStrokeTransparency = 1, Parent = bb })
	local target = if hit then to else to + (to - from).Unit * 3 + Vector3.new(math.random(-2, 2), -2.5, math.random(-2, 2))
	local mid = from:Lerp(target, 0.5) + Vector3.new(0, 4, 0)
	local duration = 0.32
	local start = os.clock()
	Audio.play("LassoThrow", { pitch = 1.4, volume = 0.6 })
	local conn
	conn = RunService.PreRender:Connect(function()
		local a = math.clamp((os.clock() - start) / duration, 0, 1)
		local p = from:Lerp(mid, a):Lerp(mid:Lerp(target, a), a)
		carrier.CFrame = CFrame.new(p)
		icon.Rotation = a * 540
		if a >= 1 then
			conn:Disconnect()
			if hit then
				carrier:Destroy()
				local color = if item then item.Color else Theme.Gold
				Juice.burst(to, color, if perfect then 22 else 12, "star")
				Juice.worldText(to + Vector3.new(0, 2, 0), Locale.t(if perfect then "cap.pop.perfect" else "cap.pop.hit"), if perfect then Theme.Gold else Theme.Good, if perfect then 54 else 44)
				Audio.play("Collect", { pitch = 0.8 + math.random() * 0.2 })
				if s.SpawnId then
					WorldFxController.punch(s.SpawnId, if perfect then 1.4 else 1)
				end
			else
				-- Quica e some.
				local bounce = TweenService:Create(carrier, TweenInfo.new(0.35, Enum.EasingStyle.Bounce), { CFrame = CFrame.new(target - Vector3.new(0, 1.5, 0)) })
				bounce:Play()
				Juice.burst(target, Color3.fromRGB(210, 190, 160), 6, "smoke")
				task.delay(0.5, function()
					carrier:Destroy()
				end)
			end
		end
	end)
end

-- ===== Seletor de comida =====
local picker: Frame
local pickerRow: ScrollingFrame
local pickerTitle: TextLabel
local pickerTimer: Frame
local pickerState: any = nil

local TASTE_BADGE = {
	Love = { Text = "❤", Color = Color3.fromRGB(255, 110, 150) },
	Like = { Text = "😐", Color = Color3.fromRGB(200, 200, 215) },
	Dislike = { Text = "✖", Color = Color3.fromRGB(150, 220, 110) },
	Unknown = { Text = "?", Color = Theme.Gold },
}
local TASTE_ORDER = { Love = 1, Unknown = 2, Like = 3, Dislike = 4 }

local function knownTaste(species: string, foodType: string): string
	local data = StateController.data
	local entry = data and data.Bestiary and data.Bestiary[species]
	local t = type(entry) == "table" and type(entry.Tastes) == "table" and entry.Tastes[foodType]
	return if type(t) == "string" then t else "Unknown"
end

local function closePicker()
	if not pickerState then
		return
	end
	pickerState = nil
	local t = TweenService:Create(Build.scaleOf(picker), Theme.Ease.In, { Scale = 0 })
	t.Completed:Once(function()
		if not pickerState then
			picker.Visible = false
			if not session then
				gui.Enabled = false
			end
		end
	end)
	t:Play()
	Juice.fovHold(nil)
end

local function pickFood(foodId: string, card: GuiObject)
	if not pickerState then
		return
	end
	Build.pop(card, 0.2)
	Build.flash(card, Theme.Gold, 0.3)
	Audio.play("UiClick", { pitch = 1.2 })
	Commands.feed(foodId)
	closePicker()
end

local function openPicker(payload: any)
	pickerState = payload
	PanelLib.closeAll()
	for _, c in pickerRow:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	pickerTitle.Text = Locale.t("cap.pickTitle", { species = payload.Species })
	local data = StateController.data
	local list = {}
	for id, count in (data and data.Food or {}) do
		local item = Config.Food.ById[id]
		if item and count > 0 then
			table.insert(list, { Item = item, Count = count, Taste = knownTaste(payload.Species, item.Type) })
		end
	end
	table.sort(list, function(a, b)
		local ta, tb = TASTE_ORDER[a.Taste], TASTE_ORDER[b.Taste]
		if ta ~= tb then
			return ta < tb
		end
		if a.Item.Quality ~= b.Item.Quality then
			return a.Item.Quality > b.Item.Quality
		end
		return a.Item.Id < b.Item.Id
	end)
	local first: GuiObject? = nil
	for i, entry in list do
		local item = entry.Item
		local badge = TASTE_BADGE[entry.Taste]
		local card = Build.button({ Name = item.Id, Size = UDim2.fromOffset(112, 150), LayoutOrder = i, Color = Theme.BgLight }, nil)
		card.Text = ""
		card.Parent = pickerRow
		local stroke = card:FindFirstChildOfClass("UIStroke") :: UIStroke
		stroke.Color = Config.Food.Qualities[item.Quality].Color
		stroke.Thickness = 3
		stroke.Transparency = 0
		Build.text({ Name = "Icon", Size = UDim2.new(1, 0, 0, 58), Position = UDim2.fromOffset(0, 6), Text = item.Icon, MaxTextSize = 50, Parent = card })
		Build.text({ Name = "FoodName", Size = UDim2.new(1, -8, 0, 20), Position = UDim2.fromOffset(4, 66), Text = Locale.t(`food.{item.Id}`), MaxTextSize = 16, Parent = card })
		Build.text({ Name = "Stars", Size = UDim2.new(1, -8, 0, 14), Position = UDim2.fromOffset(4, 86), Text = string.rep("★", item.Quality), TextColor3 = Config.Food.Qualities[item.Quality].Color, MaxTextSize = 14, Parent = card })
		local tag = Build.new("Frame", {
			Name = "Taste",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -8),
			Size = UDim2.new(1, -16, 0, 26),
			BackgroundColor3 = Theme.BgDark,
			Parent = card,
		}, { Build.corner(UDim.new(1, 0)), Build.stroke(badge.Color, 2) })
		Build.text({ Size = UDim2.fromScale(1, 1), Text = `{badge.Text} {Locale.t("taste." .. entry.Taste)}`, TextColor3 = badge.Color, MaxTextSize = 15, Parent = tag })
		local countChip = Build.new("Frame", {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -4, 0, 4),
			Size = UDim2.fromOffset(38, 22),
			BackgroundColor3 = Theme.BgDark,
			Parent = card,
		}, { Build.corner(UDim.new(1, 0)) })
		Build.text({ Size = UDim2.fromScale(1, 1), Text = `x{entry.Count}`, MaxTextSize = 15, Parent = countChip })
		card.Activated:Connect(function()
			pickFood(item.Id, card)
		end)
		-- Entrada em cascata.
		local sc = Build.scaleOf(card)
		sc.Scale = 0
		task.delay(0.04 * i, function()
			TweenService:Create(sc, Theme.Ease.Pop, { Scale = 1 }):Play()
		end)
		first = first or card
	end
	gui.Enabled = true
	root.Visible = false
	picker.Visible = true
	local scale = Build.scaleOf(picker)
	scale.Scale = 0.4
	TweenService:Create(scale, Theme.Ease.Pop, { Scale = 1 }):Play()
	Audio.play("Notify", { pitch = 1.1 })
	Juice.fovHold(60)
	if first and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		game:GetService("GuiService").SelectedObject = first
	end
end

local function intro(payload: any, color: Color3)
	local model = WorldFxController.wildModel(payload.SpawnId)
	if not model or not model.PrimaryPart then
		return
	end
	-- Vira o personagem para a criatura (só rotação no eixo Y).
	local character = Players.LocalPlayer.Character
	local rootPart = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if rootPart then
		local p = model.PrimaryPart.Position
		rootPart.CFrame = CFrame.lookAt(rootPart.Position, Vector3.new(p.X, rootPart.Position.Y, p.Z))
	end
	surprise(model, color)
	letterbox(true)
	task.delay(0.15, function()
		if session and session.SpawnId == payload.SpawnId and model.Parent then
			closingRings(model, color)
		end
	end)
end

local function open(payload: any)
	session = payload
	hitCount = 0
	local color = rarityColor(payload.Rarity)
	titleLabel.Text = Locale.t("cap.feedTitle", { species = payload.Species })
	titleLabel.TextColor3 = color
	local item = Config.Food.ById[payload.FoodId]
	local icon = indicator:FindFirstChild("Icon") :: TextLabel?
	if icon and item then
		icon.Text = item.Icon
	end
	local badge = TASTE_BADGE[payload.Taste or "Like"]
	local bits = { Locale.t(`rarity.{payload.Rarity}`), `{badge.Text} {Locale.t("taste." .. (payload.Taste or "Like"))}` }
	if payload.Mutation ~= "Normal" then
		table.insert(bits, Locale.t(`mut.{payload.Mutation}`))
	end
	if payload.Size ~= "Normal" then
		table.insert(bits, Locale.t(`size.{payload.Size}`))
	end
	subLabel.Text = table.concat(bits, " • ")
	hitButton.Text = Locale.t("cap.hit")
	fleeButton.Text = Locale.t("cap.flee")
	local data = StateController.data
	tutorialCapture = data ~= nil and data.Stats.Captures == 0
	hintLabel.Visible = false
	if tutorialCapture then
		showHint()
	end
	zone.BackgroundColor3 = Theme.Good
	rebuildPips()
	placeZone(false)

	root.Visible = true
	gui.Enabled = true
	PanelLib.closeAll()
	local scale = Build.scaleOf(root)
	scale.Scale = 0.4
	TweenService:Create(scale, Theme.Ease.Pop, { Scale = 1 }):Play()
	inputContext.Enabled = true

	Audio.play("CaptureStart")
	Juice.fovHold(55)
	Juice.shake(0.15)
	local pos = creaturePosition()
	if pos then
		Juice.burst(pos, color, 14, "spark")
		WorldFxController.punch(payload.SpawnId, 0.6)
	end
	intro(payload, color)
end

local function close()
	inputContext.Enabled = false
	hideHint()
	letterbox(false)
	Juice.fovHold(nil)
	local scale = Build.scaleOf(root)
	local t = TweenService:Create(scale, Theme.Ease.In, { Scale = 0 })
	t.Completed:Once(function()
		if not session then
			gui.Enabled = false
		end
	end)
	t:Play()
end

local function attempt()
	if not session then
		return
	end
	if serverNow() < session.Start then
		Build.shake(readyLabel, 4)
		return
	end
	Build.pop(indicator, 0.5)
	Commands.feedAttempt(session.SessionId)
end

-- Carta de recompensa no centro da tela, depois voa até o botão de Criaturas.
local function rewardCard(payload: any)
	local color = rarityColor(payload.Rarity)
	local card = Build.new("Frame", {
		Name = "Reward",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.45),
		Size = UDim2.fromOffset(280, 340),
		BackgroundColor3 = Color3.new(1, 1, 1),
		ZIndex = 30,
		Parent = gui,
	}, {
		Build.corner(Theme.Corner),
		Build.gradient(Color3.new(color.R * 0.55, color.G * 0.55, color.B * 0.55), Theme.BgDark),
		Build.stroke(color, 4),
	})
	-- Raios girando atrás da carta.
	local rays = Build.text({
		Name = "Rays",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.36),
		Size = UDim2.fromOffset(420, 420),
		Text = "✺",
		TextColor3 = color,
		TextTransparency = 0.55,
		MaxTextSize = 400,
		ZIndex = 29,
		Parent = card,
	})
	local viewport = Build.new("ViewportFrame", {
		Size = UDim2.new(1, -20, 0, 180),
		Position = UDim2.fromOffset(10, 18),
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(210, 210, 220),
		ZIndex = 31,
		Parent = card,
	})
	local model = CreatureVisual.model(payload.Species)
	CreatureVisual.applyVariants(model, payload.Species, payload.Mutation, payload.Size, false)
	local _, size = model:GetBoundingBox()
	model.Parent = viewport
	local cam = Instance.new("Camera")
	cam.FieldOfView = 40
	local r = size.Magnitude / 2
	cam.CFrame = CFrame.lookAt(Vector3.new(0, r * 0.3, -r * 2.8), Vector3.zero)
	cam.Parent = viewport
	viewport.CurrentCamera = cam

	local header = if payload.IsNew then Locale.t("cap.new") else Locale.t("cap.result.Success")
	Build.text({ Size = UDim2.new(1, -20, 0, 34), Position = UDim2.fromOffset(10, -40), Text = header, TextColor3 = Theme.Gold, MaxTextSize = 34, ZIndex = 32, Parent = card })
	Build.text({ Size = UDim2.new(1, -20, 0, 38), Position = UDim2.fromOffset(10, 200), Text = payload.Species, TextColor3 = color, MaxTextSize = 36, ZIndex = 32, Parent = card })
	local bits = { Locale.t(`rarity.{payload.Rarity}`) }
	if payload.Mutation ~= "Normal" then
		table.insert(bits, Locale.t(`mut.{payload.Mutation}`))
	end
	if payload.Size ~= "Normal" then
		table.insert(bits, Locale.t(`size.{payload.Size}`))
	end
	Build.text({ Size = UDim2.new(1, -20, 0, 24), Position = UDim2.fromOffset(10, 240), Text = table.concat(bits, " • "), TextColor3 = Theme.Text, MaxTextSize = 22, ZIndex = 32, Parent = card })
	local power = Formulas.creaturePower({ Species = payload.Species, Mutation = payload.Mutation, Size = payload.Size })
	Build.text({ Size = UDim2.new(1, -20, 0, 28), Position = UDim2.fromOffset(10, 274), Text = `💪 {Locale.t("inv.strength", { n = Format.number(power) })}`, TextColor3 = Color3.fromRGB(255, 170, 120), MaxTextSize = 26, ZIndex = 32, Parent = card })

	local scale = Build.scaleOf(card)
	scale.Scale = 0
	TweenService:Create(scale, TweenInfo.new(0.6, Enum.EasingStyle.Elastic), { Scale = 1 }):Play()

	-- Primeira captura: dica do próximo passo, com a seta apontando pro botão Criaturas.
	if payload.TutorialHint then
		local tip = Build.text({
			Name = "Tip",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 1, 14),
			Size = UDim2.fromOffset(360, 44),
			Text = "⬅ " .. Locale.t("hint.equip"),
			BackgroundColor3 = Theme.Gold,
			BackgroundTransparency = 0,
			TextColor3 = Theme.BgDark,
			TextStrokeTransparency = 1,
			MaxTextSize = 22,
			ZIndex = 33,
			Parent = card,
		})
		Build.corner(UDim.new(0, 22)).Parent = tip
		Build.padding(6).Parent = tip
		local tipScale = Build.scaleOf(tip)
		tipScale.Scale = 0
		task.delay(0.7, function()
			if tip.Parent then
				TweenService:Create(tipScale, TweenInfo.new(0.5, Enum.EasingStyle.Elastic), { Scale = 1 }):Play()
				Audio.play("Sparkle", { pitch = 1.3 })
			end
		end)
	end

	local alive = true
	local spin = RunService.PreRender:Connect(function()
		local t = os.clock()
		rays.Rotation = t * 40
		model:PivotTo(CFrame.new(0, -size.Y / 2 + math.sin(t * 3) * 0.2, 0) * CFrame.Angles(0, t * 1.5, 0))
	end)
	task.delay(if payload.TutorialHint then 4.2 else 2.6, function()
		if not alive then
			return
		end
		alive = false
		spin:Disconnect()
		-- A carta voa até a fileira do time (o estábulo de verdade fica na vila).
		local battleGui = Players.LocalPlayer.PlayerGui:FindFirstChild("Battle")
		local target = battleGui and battleGui:FindFirstChild("Team", true) :: GuiObject?
		if target then
			local dest = (target.AbsolutePosition + target.AbsoluteSize / 2) / uiScale.Scale
			TweenService:Create(card, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.In), {
				Position = UDim2.fromOffset(dest.X, dest.Y),
			}):Play()
			local shrink = TweenService:Create(scale, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Scale = 0.1 })
			shrink.Completed:Once(function()
				card:Destroy()
				Build.pop(target, 0.3)
				Audio.play("Equip", { pitch = 1.3 })
				if not session then
					gui.Enabled = false
				end
			end)
			shrink:Play()
		else
			card:Destroy()
		end
	end)
end

local function onUpdate(update: any)
	if not session or update.SessionId ~= session.SessionId then
		return
	end
	local prevFailures = session.Failures
	session.Hits = update.Hits
	session.Failures = update.Failures
	session.ZoneCenter = update.ZoneCenter
	session.ZoneWidth = update.ZoneWidth
	local pos = creaturePosition()
	local color = rarityColor(session.Rarity)
	if update.Result == "Hit" then
		hitCount += 1
		Audio.play("CaptureHit", { pitch = 1 + hitCount * 0.09 })
		floatText(Locale.t(if update.Perfect then "cap.pop.perfect" else "cap.pop.hit"), if update.Perfect then Theme.Gold else Theme.Good)
		Build.flash(bar, Theme.Good, 0.25)
		Juice.shake(if update.Perfect then 0.3 else 0.18)
		if update.Perfect then
			Audio.play("Sparkle", { volume = 0.7 })
		end
		if pos then
			Juice.burst(pos, color, if update.Perfect then 24 else 12, "star")
			WorldFxController.punch(session.SpawnId, 1)
		end
		placeZone(true)
		rebuildPips()
		local pip = pipsRow:FindFirstChild(`Pip{session.Hits}`) :: GuiObject?
		if pip then
			Build.pop(pip, 0.8)
		end
		hideHint()
		throwFood(true, update.Perfect)
	else
		Audio.play("CaptureMiss")
		floatText(Locale.t("cap.pop.miss"), Theme.Bad)
		Build.flash(bar, Theme.Bad, 0.3)
		Build.shake(root, 12)
		Juice.shake(0.35)
		if pos then
			WorldFxController.taunt(session.SpawnId)
		end
		rebuildPips()
		local heart = livesRow:FindFirstChild(`Life{session.MaxFailures - prevFailures}`) :: GuiObject?
		if heart then
			Build.pop(heart, 0.8)
		end
		throwFood(false)
		if hintLabel.Visible then
			Build.shake(hintLabel, 6)
			Build.flash(hintLabel, Theme.Gold, 0.3)
		end
	end
end

local function onEnded(result: any)
	if pickerState and not session then
		closePicker()
		if result.Result ~= "Cancelled" then
			local NotifyController = require(script.Parent.NotifyController) :: any
			NotifyController.show(Locale.t(`cap.result.{result.Result}`), "info")
		end
		return
	end
	if not session or result.SessionId ~= session.SessionId then
		return
	end
	local spawnId = session.SpawnId
	local rarity = session.Rarity
	local pos = creaturePosition()
	session = nil
	lassoStop(result.Result == "Success")
	close()
	if result.Result == "Success" then
		Audio.play("CaptureSuccess")
		local rarityIndex = Config.Rarities[rarity].Index
		if rarityIndex >= 3 then
			Audio.play("RareReveal")
		end
		if result.IsNew then
			task.delay(0.3, function()
				Audio.play("Fanfare")
			end)
		end
		Juice.flash(Color3.new(1, 1, 1), 0.55)
		Juice.shake(0.5)
		Juice.fovPunch(-8, 0.7)
		if pos then
			Juice.burst(pos, rarityColor(rarity), 40, "star")
			Juice.burst(pos, Color3.new(1, 1, 1), 30, "confetti")
			Juice.shockwave(pos - Vector3.new(0, 2.5, 0), rarityColor(rarity), 14)
		end
		gui.Enabled = true
		result.TutorialHint = tutorialCapture
		rewardCard(result)
	else
		local key = `cap.result.{result.Result}`
		local NotifyController = require(script.Parent.NotifyController) :: any
		NotifyController.show(Locale.t(key), if result.Result == "Fail" then "error" else "info")
		if result.Result == "Fail" then
			Audio.play("CaptureFail")
			if pos then
				Juice.burst(pos, Color3.fromRGB(200, 200, 200), 16, "smoke")
			end
			WorldFxController.taunt(spawnId)
		end
	end
end

function CaptureController.Init()
	gui = Build.new("ScreenGui", {
		Name = "Capture",
		ResetOnSpawn = false,
		DisplayOrder = 20,
		Enabled = false,
		Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
	})
	gui:SetAttribute("NeedsCursor", true)
	uiScale = Build.new("UIScale", { Parent = gui })

	-- Faixas de cinema (abaixo do painel da captura).
	local letter = Build.new("ScreenGui", { Name = "Letterbox", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 19, Parent = Players.LocalPlayer:WaitForChild("PlayerGui") })
	letterTop = Build.new("Frame", { Name = "Top", Size = UDim2.fromScale(1, 0), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, Parent = letter })
	letterBottom = Build.new("Frame", { Name = "Bottom", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.fromScale(1, 0), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, Parent = letter })
	local function rescale()
		local vp = workspace.CurrentCamera.ViewportSize
		uiScale.Scale = math.clamp(math.min(vp.Y / 820, vp.X / 1000), 0.6, 1.1)
	end
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	rescale()

	root = Build.new("Frame", {
		Name = "Root",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -24),
		Size = UDim2.fromOffset(560, 250),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Parent = gui,
	}, {
		Build.corner(Theme.Corner),
		Build.gradient(Theme.BgLight, Theme.BgDark),
		Build.stroke(Theme.Gold, 3),
	})
	titleLabel = Build.text({ Name = "Title", Size = UDim2.new(1, -20, 0, 38), Position = UDim2.fromOffset(10, 8), MaxTextSize = 36, Parent = root })
	subLabel = Build.text({ Name = "Sub", Size = UDim2.new(1, -20, 0, 22), Position = UDim2.fromOffset(10, 44), TextColor3 = Theme.TextDim, MaxTextSize = 20, Parent = root })

	bar = Build.new("Frame", {
		Name = "Bar",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 76),
		Size = UDim2.new(1, -40, 0, 40),
		BackgroundColor3 = Theme.BgDark,
		Parent = root,
	}, { Build.corner(UDim.new(0, 10)), Build.stroke(Theme.StrokeSoft, 2) })
	zone = Build.new("Frame", {
		Name = "Zone",
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Theme.Good,
		BackgroundTransparency = 0.15,
		ZIndex = 2,
		Parent = bar,
	}, { Build.corner(UDim.new(0, 8)), Build.stroke(Color3.fromRGB(200, 255, 200), 2) })
	indicator = Build.new("Frame", {
		Name = "Indicator",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromOffset(50, 50),
		BackgroundColor3 = Color3.new(1, 1, 1),
		ZIndex = 5,
		Parent = bar,
	}, { Build.corner(UDim.new(1, 0)), Build.stroke(Color3.new(0, 0, 0), 2, 0.3) })
	Build.text({ Name = "Icon", Size = UDim2.fromScale(0.86, 0.86), Position = UDim2.fromScale(0.07, 0.07), Text = "🍖", ZIndex = 6, TextStrokeTransparency = 1, MaxTextSize = 40, Parent = indicator })
	readyLabel = Build.text({ Name = "Ready", Size = UDim2.fromScale(1, 1), Text = "", ZIndex = 8, TextColor3 = Theme.Gold, MaxTextSize = 30, Parent = bar })

	hintLabel = Build.text({
		Name = "Hint",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0, -12),
		Size = UDim2.new(1, 0, 0, 48),
		BackgroundColor3 = Theme.Gold,
		BackgroundTransparency = 0,
		TextColor3 = Theme.BgDark,
		TextStrokeTransparency = 1,
		MaxTextSize = 22,
		Visible = false,
		Parent = root,
	})
	Build.corner(UDim.new(0, 24)).Parent = hintLabel
	Build.padding(8).Parent = hintLabel
	Build.stroke(Color3.new(1, 1, 1), 3).Parent = hintLabel

	pipsRow = Build.new("Frame", {
		Name = "Pips",
		Position = UDim2.fromOffset(20, 126),
		Size = UDim2.new(0.6, -20, 0, 26),
		BackgroundTransparency = 1,
		Parent = root,
	}, { Build.list(Enum.FillDirection.Horizontal, 5, Enum.HorizontalAlignment.Left) })
	livesRow = Build.new("Frame", {
		Name = "Lives",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -20, 0, 126),
		Size = UDim2.new(0.4, -20, 0, 26),
		BackgroundTransparency = 1,
		Parent = root,
	}, { Build.list(Enum.FillDirection.Horizontal, 3, Enum.HorizontalAlignment.Right) })

	local timer = Build.new("Frame", {
		Name = "Timer",
		Position = UDim2.fromOffset(20, 158),
		Size = UDim2.new(1, -40, 0, 6),
		BackgroundColor3 = Theme.BgDark,
		Parent = root,
	}, { Build.corner(UDim.new(1, 0)) })
	timerFill = Build.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Theme.Gold, Parent = timer }, { Build.corner(UDim.new(1, 0)) })

	-- Seletor de comida (aparece antes do minigame).
	picker = Build.new("Frame", {
		Name = "Picker",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -24),
		Size = UDim2.fromOffset(680, 250),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Visible = false,
		Parent = gui,
	}, { Build.corner(Theme.Corner), Build.gradient(Theme.BgLight, Theme.BgDark), Build.stroke(Theme.Gold, 3) })
	pickerTitle = Build.text({ Name = "Title", Size = UDim2.new(1, -150, 0, 36), Position = UDim2.fromOffset(16, 8), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Theme.Gold, MaxTextSize = 30, Parent = picker })
	local scroller = Build.new("ScrollingFrame", {
		Name = "Foods",
		Position = UDim2.fromOffset(12, 52),
		Size = UDim2.new(1, -24, 0, 166),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = Theme.Gold,
		ScrollingDirection = Enum.ScrollingDirection.X,
		AutomaticCanvasSize = Enum.AutomaticSize.X,
		CanvasSize = UDim2.new(),
		Parent = picker,
	})
	pickerRow = scroller
	Build.list(Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center).Parent = scroller
	Build.padding(6).Parent = scroller
	Build.button({
		Name = "Cancel",
		Text = Locale.t("cap.flee"),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 10),
		Size = UDim2.fromOffset(120, 36),
		Color = Theme.Locked,
		TextSize = 18,
		Parent = picker,
	}, function()
		if pickerState then
			Commands.cancelCapture("")
		end
	end)
	local pt = Build.new("Frame", { Name = "Timer", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -10), Size = UDim2.new(1, -32, 0, 6), BackgroundColor3 = Theme.BgDark, Parent = picker }, { Build.corner(UDim.new(1, 0)) })
	pickerTimer = Build.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Theme.Gold, Parent = pt }, { Build.corner(UDim.new(1, 0)) })

	hitButton = Build.button({
		Name = "Hit",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -12),
		Size = UDim2.fromOffset(260, 66),
		Color = Theme.Gold,
		TextSize = 34,
		Silent = true,
		Parent = root,
	}, attempt)
	fleeButton = Build.button({
		Name = "Flee",
		Text = Locale.t("cap.flee"),
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -14, 1, -16),
		Size = UDim2.fromOffset(110, 40),
		Color = Theme.Locked,
		TextSize = 18,
		Parent = root,
	}, function()
		if session then
			Commands.cancelCapture(session.SessionId)
		end
	end)

	-- Espaço / botão A do controle: contexto de alta prioridade que "engole" o pulo durante a captura.
	local inputs = ReplicatedStorage:FindFirstChild("Inputs") or Build.new("Folder", { Name = "Inputs", Parent = ReplicatedStorage })
	inputContext = Build.new("InputContext", { Name = "CaptureContext", Priority = 2000, Sink = true, Enabled = false, Parent = inputs })
	local action = Build.new("InputAction", { Name = "CaptureHit", Parent = inputContext })
	Build.new("InputBinding", { Name = "Keyboard", KeyCode = Enum.KeyCode.Space, Parent = action })
	Build.new("InputBinding", { Name = "Gamepad", KeyCode = Enum.KeyCode.ButtonA, Parent = action })
	action.Pressed:Connect(function()
		Build.pop(hitButton, -0.1)
		attempt()
	end)

	RunService.PreRender:Connect(function()
		if pickerState then
			local left = math.clamp((pickerState.Deadline - serverNow()) / Config.Capture.ChooseTimeout, 0, 1)
			pickerTimer.Size = UDim2.fromScale(left, 1)
			pickerTimer.BackgroundColor3 = if left < 0.25 then Theme.Bad else Theme.Gold
		end
		if not session then
			return
		end
		local t = serverNow()
		local pos = Formulas.indicator(t, session.Start, session.Period)
		if t < session.Start then
			pos = 0
			readyLabel.Text = string.rep("•", math.ceil((session.Start - t) / 0.25))
		else
			readyLabel.Text = ""
		end
		indicator.Position = UDim2.fromScale(pos, 0.5)
		local inZone = math.abs(pos - session.ZoneCenter) <= session.ZoneWidth / 2
		indicator.BackgroundColor3 = if inZone then Theme.Gold else Color3.new(1, 1, 1)
		zone.BackgroundTransparency = if inZone then 0 else 0.15
		local remaining = math.clamp((session.Deadline - t) / Config.Capture.SessionTimeout, 0, 1)
		timerFill.Size = UDim2.fromScale(remaining, 1)
		timerFill.BackgroundColor3 = if remaining < 0.25 then Theme.Bad else Theme.Gold
	end)
end

function CaptureController.Start()
	Net.event("CaptureChooseFood").OnClientEvent:Connect(openPicker)
	Net.event("CaptureStarted").OnClientEvent:Connect(function(payload)
		pickerState = nil
		picker.Visible = false
		open(payload)
	end)
	Net.event("CaptureUpdate").OnClientEvent:Connect(onUpdate)
	Net.event("CaptureEnded").OnClientEvent:Connect(onEnded)
end

return CaptureController
