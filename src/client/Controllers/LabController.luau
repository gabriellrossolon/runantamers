--!strict
-- Laboratório de Fusão (Config/Lab; servidor: LabService). Só visual e pedido.
--   * Console (tag Config.Lab.Tag): ProximityPrompt → painel: 2 cápsulas, lista dos Runans aptos,
--     chances por raridade (transparência de gacha), custo (essência + Núcleo), botão com confirmação.
--   * Máquina parada: aros da câmara giram e sobem/descem, o núcleo pulsa.
--   * Fx "LabFusion": o dono vê a CUTSCENE (pulável): pais nas cápsulas viram luz, energia corre
--     pelos canos, o núcleo cicla as cores das raridades (suspense) e para na do resultado, clarão e
--     revelação com faixa. Os outros veem a máquina estourar de luz no mundo.
-- Visual: retratos 3D nos slots, partículas da máquina, redemoinho/coluna/raios na cutscene,
-- efeito "CoreFound" quando cai um Núcleo (ícone em UI/CoreIcon).

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Net = require(Shared.Net)
local Locale = require(Shared.Locale)
local Format = require(Shared.Util.Format)
local Formulas = require(Shared.Util.Formulas)
local CreatureVisual = require(script.Parent.Parent.Lib.CreatureVisual)
local FormFx = require(script.Parent.Parent.Lib.FormFx)
local UI = script.Parent.Parent.UI
local Theme = require(UI.Theme)
local Build = require(UI.Build)
local Panel = require(UI.Panel)
local Art = require(UI.Art)
local CoreIcon = require(UI.CoreIcon)
local Audio = require(script.Parent.Parent.Lib.Audio)
local Juice = require(script.Parent.Parent.Lib.Juice)
local Commands = require(script.Parent.Parent.Lib.Commands)
local VariantFx = require(script.Parent.Parent.Lib.VariantFx)
local State = require(script.Parent.StateController)
local NotifyController = require(script.Parent.NotifyController)
local MusicController = require(script.Parent.MusicController)

local Lab = Config.Lab
local localPlayer = Players.LocalPlayer
local rgb = Color3.fromRGB
local ARC = rgb(235, 95, 210)
local WHITE = rgb(250, 245, 255)

local LabController = {}
local panel: Panel.Panel
local picks: { string } = {}
local confirmUntil = 0
local machines: { [Model]: { Rings: { Model }, Core: BasePart?, Light: PointLight?, Glows: { BasePart }, Base: { [Model]: CFrame }, Burst: number } } = {}
local spinning: { [Model]: boolean } = {} -- retratos 3D do painel

-- Retrato 3D (girando devagar) dentro de um slot.
local function portrait(parent: GuiObject, rec: any, props: { [string]: any }): ViewportFrame
	local base: { [string]: any } = { Name = "Portrait", BackgroundTransparency = 1, Ambient = rgb(200, 195, 215),
		LightColor = Color3.new(1, 1, 1), LightDirection = Vector3.new(-1, -1.2, 0.8), Parent = parent }
	for k, v in props do base[k] = v end
	local viewport = Build.new("ViewportFrame", base) :: ViewportFrame
	local model = CreatureVisual.model(rec.Species, rec.Stage)
	CreatureVisual.applyVariants(model, rec.Species, rec.Element, rec.Size, false)
	VariantFx.uiAura(viewport, rec.Element)
	local _, size = model:GetBoundingBox()
	local radius = size.Magnitude / 2
	model:PivotTo(CFrame.new(0, -size.Y / 2, 0) * CFrame.Angles(0, math.rad(200), 0))
	model.Parent = viewport
	FormFx.preview(model)
	local cam = Instance.new("Camera")
	cam.FieldOfView = 38
	cam.CFrame = CFrame.lookAt(Vector3.new(0, radius * 0.35, -radius * 2.8), Vector3.zero)
	cam.Parent = viewport
	viewport.CurrentCamera = cam
	spinning[model] = true
	return viewport
end

-- Contorno que respira (botão pronto, slot cheio). Para sozinho quando o GUI sai da tela.
local function breathe(stroke: UIStroke, from: number, to: number, period: number)
	local tw = TweenService:Create(stroke, TweenInfo.new(period, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Thickness = to })
	stroke.Thickness = from
	tw:Play()
	stroke.AncestryChanged:Connect(function()
		if not stroke:IsDescendantOf(game) then tw:Cancel() end
	end)
end

local function rarityColor(tier: string): Color3
	local r = Config.Rarities[tier]
	return if r then r.Color else WHITE
end

local function labModel(): Model?
	local world = workspace:FindFirstChild("World")
	local hub = world and world:FindFirstChild("Hub")
	local lab = hub and hub:FindFirstChild("Lab")
	return if lab and lab:IsA("Model") then lab else nil
end

local function localizeSign()
	local lab = labModel()
	local sign = lab and lab:FindFirstChild("Sign")
	local gui = sign and sign:FindFirstChild("Label")
	local text = gui and gui:FindFirstChild("Text")
	if text and text:IsA("TextLabel") then
		text.Text = Locale.t("lab.title")
	end
end

-- ===== Painel =====

local function eligible(rec: any): string?
	if (rec.Level or 1) < Lab.MinLevel then return Locale.t("lab.need.level", { n = Lab.MinLevel }) end
	if rec.Favorite then return Locale.t("lab.need.fav") end
	if rec.Protected then return Locale.t("lab.need.protected") end
	return nil
end

local function draw()
	if not panel or not panel.IsOpen or not State.data then return end
	local data = State.data
	local t = Locale.t
	local body = panel.Body
	local old = body:FindFirstChild("Page")
	if old then old:Destroy() end
	local page = Build.new("Frame", { Name = "Page", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = body })
	-- Tira escolhas que sumiram.
	for i = #picks, 1, -1 do
		if not data.Creatures[picks[i]] then table.remove(picks, i) end
	end
	local function text(parent: Instance, str: string, x: number, y: number, w: number, h: number, size: number, col: Color3, align: Enum.TextXAlignment?)
		return Build.text({ Text = str, Position = UDim2.fromScale(x, y), Size = UDim2.fromScale(w, h), MaxTextSize = size,
			TextColor3 = col, TextWrapped = true, TextXAlignment = align or Enum.TextXAlignment.Center, Parent = parent })
	end
	text(page, t("lab.hint"), 0.01, 0, 0.66, 0.07, 17, Theme.Gold, Enum.TextXAlignment.Left)
	local coresHave = data.Materials and data.Materials[Lab.Core] or 0
	local chip = Build.new("Frame", { Name = "Cores", AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(0.985, 0.005), Size = UDim2.fromScale(0.3, 0.065),
		BackgroundColor3 = rgb(40, 22, 52), Parent = page }, { Build.corner(UDim.new(1, 0)), Build.stroke(ARC, 1.4, 0.2) })
	CoreIcon.new({ AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 8, 0.5, 0), Size = UDim2.fromScale(0.8, 0.8), ZIndex = 2, Parent = chip })
	text(chip, t("lab.cores", { n = coresHave }), 0.2, 0.08, 0.76, 0.84, 16, if coresHave > 0 then WHITE else Theme.Bad, Enum.TextXAlignment.Left)

	-- Cápsulas A e B
	local slotColors = { rgb(90, 220, 255), rgb(255, 200, 90) }
	for i = 1, 2 do
		local id = picks[i]
		local rec = id and data.Creatures[id]
		local slot = Build.new("TextButton", { Name = "Slot" .. i, Text = "", AutoButtonColor = false,
			Position = UDim2.fromScale(0.015 + (i - 1) * 0.215, 0.09), Size = UDim2.fromScale(0.2, 0.36),
			BackgroundColor3 = Theme.BgDark, Parent = page }, { Build.corner(), Build.stroke(slotColors[i], if rec then 2.4 else 1.2, if rec then 0 else 0.4),
			Build.gradient(slotColors[i]:Lerp(Theme.BgDark, if rec then 0.72 else 0.9), Theme.BgDark) })
		text(slot, t("lab.slot", { n = if i == 1 then "A" else "B" }), 0, 0.03, 1, 0.12, 14, slotColors[i])
		if rec then
			local tier = Formulas.rarityOf(rec)
			-- Pedestal brilhante + retrato 3D.
			Build.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.56), Size = UDim2.fromScale(0.7, 0.06),
				BackgroundColor3 = slotColors[i], BackgroundTransparency = 0.45, Parent = slot }, { Build.corner(UDim.new(1, 0)) })
			portrait(slot, rec, { Position = UDim2.fromScale(0.08, 0.13), Size = UDim2.fromScale(0.84, 0.45) })
			text(slot, VariantFx.name(rec.Species, rec.Element), 0.04, 0.6, 0.92, 0.13, 16, Theme.Text)
			text(slot, t("rarity." .. tier) .. "  •  " .. t("lvl.short", { n = rec.Level or 1 }), 0.04, 0.73, 0.92, 0.11, 13, rarityColor(tier))
			text(slot, t("lab.remove"), 0.04, 0.86, 0.92, 0.1, 11, Theme.TextDim)
			breathe(slot:FindFirstChildOfClass("UIStroke") :: UIStroke, 1.8, 3.2, 0.9)
			slot.Activated:Connect(function()
				table.remove(picks, i)
				Audio.play("Unequip")
				draw()
			end)
		else
			text(slot, "+", 0, 0.3, 1, 0.3, 48, slotColors[i])
			text(slot, t("lab.pick"), 0.05, 0.68, 0.9, 0.2, 13, Theme.TextDim)
		end
	end

	-- Chances (raridade mais alta das escolhidas; sem escolha = Comum)
	local tierA = picks[1] and data.Creatures[picks[1]] and Formulas.rarityOf(data.Creatures[picks[1]]) or "Common"
	local tierB = picks[2] and data.Creatures[picks[2]] and Formulas.rarityOf(data.Creatures[picks[2]]) or tierA
	local parentTier = Lab.highest(tierA, tierB)
	local odds = Lab.odds(Config.Species.List, parentTier)
	local oddsBox = Build.new("Frame", { Name = "Odds", Position = UDim2.fromScale(0.015, 0.47), Size = UDim2.fromScale(0.415, 0.3),
		BackgroundColor3 = Theme.BgDark, BackgroundTransparency = 0.2, Parent = page }, { Build.corner(), Build.stroke(ARC, 1.2, 0.45) })
	text(oddsBox, t("lab.odds"), 0.04, 0.03, 0.92, 0.18, 15, ARC)
	local row = 0
	for _, tier in Lab.Tiers do
		local chance = odds[tier]
		if chance then
			local y = 0.24 + row * 0.15
			text(oddsBox, t("rarity." .. tier), 0.05, y, 0.4, 0.13, 13, rarityColor(tier), Enum.TextXAlignment.Left)
			local back = Build.new("Frame", { Position = UDim2.fromScale(0.45, y + 0.025), Size = UDim2.fromScale(0.33, 0.08),
				BackgroundColor3 = rgb(20, 18, 34), Parent = oddsBox }, { Build.corner(UDim.new(1, 0)) })
			local fill = Build.new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.new(1, 1, 1), Parent = back },
				{ Build.corner(UDim.new(1, 0)), Build.gradient(rarityColor(tier):Lerp(WHITE, 0.35), rarityColor(tier)) })
			TweenService:Create(fill, TweenInfo.new(0.45 + row * 0.08, Enum.EasingStyle.Quart), { Size = UDim2.fromScale(math.clamp(chance / 100, 0.02, 1), 1) }):Play()
			text(oddsBox, `{chance}%`, 0.8, y, 0.17, 0.13, 13, Theme.Text, Enum.TextXAlignment.Right)
			row += 1
		end
	end

	-- Custo + botão
	local cores = data.Materials and data.Materials[Lab.Core] or 0
	local cost = Lab.Cost[parentTier] or 0
	local ready = #picks == 2
	local canPay = cores >= 1 and (data.Gold or 0) >= cost
	local costLine = Build.new("Frame", { Position = UDim2.fromScale(0.015, 0.79), Size = UDim2.fromScale(0.415, 0.07), BackgroundTransparency = 1, Parent = page })
	Build.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder, Parent = costLine })
	local function costText(str: string, order: number, ok: boolean)
		Build.text({ Text = str, Size = UDim2.fromScale(0, 0.9), AutomaticSize = Enum.AutomaticSize.X, TextScaled = false, TextSize = 17,
			TextColor3 = if ok then Theme.Text else Theme.Bad, LayoutOrder = order, Parent = costLine })
	end
	costText(t("lab.costLbl") .. ":", 1, true)
	Art.icon("Essence", { Size = UDim2.fromOffset(22, 22), LayoutOrder = 2, Parent = costLine })
	costText(Format.number(cost), 3, (data.Gold or 0) >= cost)
	costText("+", 4, true)
	CoreIcon.new({ Size = UDim2.fromOffset(20, 20), LayoutOrder = 5, Parent = costLine })
	costText("1", 6, cores >= 1)
	local confirming = os.clock() < confirmUntil
	local button = Build.button({ Name = "Fuse", Text = t(if confirming then "lab.confirm" else "lab.fuse"),
		Position = UDim2.fromScale(0.015, 0.87), Size = UDim2.fromScale(0.415, 0.12),
		Color = if ready and canPay then (if confirming then Theme.Bad else ARC) else rgb(80, 80, 100), Parent = page }, function()
		if not ready then
			Audio.play("Error")
			Build.shake(page:FindFirstChild("Slot" .. (#picks + 1)) :: GuiObject, 6)
			return
		end
		if not canPay then
			Audio.play("Error")
			NotifyController.show(t(if cores < 1 then "lab.err.core" else "lab.err.gold"), "error")
			return
		end
		if os.clock() < confirmUntil then
			confirmUntil = 0
			Commands.labFuse(picks[1], picks[2])
			Audio.play("EggRise", { volume = 0.6, pitch = 1.3 })
			return
		end
		confirmUntil = os.clock() + 3
		draw()
		task.delay(3.05, function()
			if os.clock() >= confirmUntil then draw() end
		end)
	end)
	if confirming then Build.pop(button, 0.15) end
	if ready and canPay then
		local glow = button:FindFirstChildOfClass("UIStroke") or Build.new("UIStroke", { Parent = button }) :: UIStroke
		glow.Color, glow.Transparency, glow.ApplyStrokeMode = if confirming then Theme.Bad else rgb(255, 190, 245), 0.15, Enum.ApplyStrokeMode.Border
		breathe(glow, 1, 4, 0.6)
	end

	-- Lista dos Runans (aptos primeiro, por nível)
	local list = Build.new("ScrollingFrame", { Name = "List", Position = UDim2.fromScale(0.445, 0.09), Size = UDim2.fromScale(0.54, 0.9),
		BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 5, ScrollBarImageColor3 = ARC, CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y, Parent = page }, {
		Build.new("UIGridLayout", { CellSize = UDim2.new(0.48, 0, 0, 58), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
		Build.new("UIPadding", { PaddingTop = UDim.new(0, 2), PaddingLeft = UDim.new(0, 2), PaddingRight = UDim.new(0, 8) }) })
	local ids = {}
	for id in data.Creatures do table.insert(ids, id) end
	table.sort(ids, function(a, b)
		local ra, rb = data.Creatures[a], data.Creatures[b]
		local ea, eb = eligible(ra) == nil, eligible(rb) == nil
		if ea ~= eb then return ea end
		if (ra.Level or 1) ~= (rb.Level or 1) then return (ra.Level or 1) > (rb.Level or 1) end
		return a < b
	end)
	local any = false
	for i, id in ids do
		local rec = data.Creatures[id]
		local why = eligible(rec)
		local picked = table.find(picks, id)
		local tier = Formulas.rarityOf(rec)
		local card = Build.new("TextButton", { Name = id, Text = "", AutoButtonColor = false, LayoutOrder = i,
			BackgroundColor3 = if picked then rarityColor(tier):Lerp(Theme.BgDark, 0.6) else Theme.BgDark,
			BackgroundTransparency = if why then 0.5 else 0, Parent = list },
			{ Build.corner(), Build.stroke(rarityColor(tier), if picked then 2.4 else 1, if why then 0.7 else 0.3) })
		Build.new("Frame", { Position = UDim2.new(0, 0, 0.12, 0), Size = UDim2.new(0, 4, 0.76, 0), BorderSizePixel = 0,
			BackgroundColor3 = rarityColor(tier), BackgroundTransparency = if why then 0.6 else 0, Parent = card }, { Build.corner(UDim.new(1, 0)) })
		text(card, VariantFx.name(rec.Species, rec.Element), 0.05, 0.06, 0.62, 0.45, 16, if why then Theme.TextDim else Theme.Text, Enum.TextXAlignment.Left)
		text(card, t("lvl.short", { n = rec.Level or 1 }), 0.66, 0.06, 0.3, 0.45, 14, Theme.Gold, Enum.TextXAlignment.Right)
		text(card, why or (if picked then t("lab.inSlot", { n = if picked == 1 then "A" else "B" }) else t("rarity." .. tier)), 0.05, 0.55, 0.9, 0.38, 13,
			if why then Theme.Bad else rarityColor(tier), Enum.TextXAlignment.Left)
		any = any or why == nil
		card.Activated:Connect(function()
			if why then
				Audio.play("Error")
				Build.shake(card, 5)
				return
			end
			if picked then
				table.remove(picks, picked)
				Audio.play("Unequip")
			elseif #picks < 2 then
				table.insert(picks, id)
				Audio.play("Equip")
			else
				picks[2] = id
				Audio.play("Equip")
			end
			confirmUntil = 0
			draw()
			local fresh = body:FindFirstChild("Page")
			local slot = fresh and fresh:FindFirstChild("Slot" .. (table.find(picks, id) or 1))
			if slot and slot:IsA("GuiObject") then Build.pop(slot, 0.2) end
		end)
	end
	if not any then
		text(page, t("lab.empty", { n = Lab.MinLevel }), 0.45, 0.4, 0.53, 0.2, 16, Theme.TextDim)
	end
end

function LabController.open()
	if localPlayer:GetAttribute("Cinema") then return end
	confirmUntil = 0
	panel:open()
	draw()
end

-- ===== Máquina (mundo) =====

-- Emissor de partículas (texturas brancas do Juice.PFX, a cor vem daqui).
local function emitter(parent: Instance, tex: string, color: Color3, props: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Texture = Juice.PFX[tex]
	e.Color = ColorSequence.new(color)
	e.LightEmission, e.LightInfluence = 1, 0
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.2), NumberSequenceKeypoint.new(1, 1) })
	for k, v in props do (e :: any)[k] = v end
	e.Parent = parent
	return e
end

local function register(model: Instance)
	if not model:IsA("Model") or machines[model :: Model] then return end
	local console = model :: Model
	task.spawn(function()
		local desk: BasePart? = nil
		for _ = 1, 40 do
			desk = console.PrimaryPart or console:FindFirstChild("Desk") :: BasePart?
			if desk then break end
			task.wait(0.25)
		end
		if not desk or machines[console] then return end
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "LabPrompt"
		prompt.ActionText = Locale.t("lab.prompt")
		prompt.ObjectText = Locale.t("lab.title")
		prompt.HoldDuration = 0.25
		prompt.MaxActivationDistance = 10
		prompt.RequiresLineOfSight = false
		prompt.Style = Enum.ProximityPromptStyle.Custom
		prompt:SetAttribute("Kind", "Fusion")
		prompt.Parent = desk
		prompt.Triggered:Connect(function()
			Audio.play("UiClick", { pitch = 1.1 })
			LabController.open()
		end)
		Locale.Changed:Connect(function()
			prompt.ActionText = Locale.t("lab.prompt")
			prompt.ObjectText = Locale.t("lab.title")
		end)
		local lab = console.Parent
		local chamber = lab and lab:FindFirstChild("Chamber")
		local rings, base = {}, {}
		if chamber then
			for _, r in chamber:GetChildren() do
				if r:IsA("Model") and r.Name == "Ring" then
					table.insert(rings, r)
					base[r] = r:GetPivot()
				end
			end
		end
		local core = chamber and chamber:FindFirstChild("Core") :: BasePart?
		local glows: { BasePart } = {}
		for _, capName in { "CapsuleA", "CapsuleB" } do
			local cap = lab and lab:FindFirstChild(capName)
			local glow = cap and cap:FindFirstChild("CapGlow")
			local pad = cap and (cap :: Model).PrimaryPart
			if glow and glow:IsA("BasePart") then table.insert(glows, glow) end
			-- Faíscas subindo das cápsulas.
			if pad then
				local a = Instance.new("Attachment")
				a.Name = "LabMotes"
				a.Parent = pad
				a.WorldCFrame = CFrame.new(pad.Position + Vector3.yAxis * (pad.Size.X*.5 + .2))
				emitter(a, "sparkle", if capName == "CapsuleA" then rgb(90, 220, 255) else rgb(255, 200, 90), {
					Rate = 4, Lifetime = NumberRange.new(1.4, 2.2), Speed = NumberRange.new(1.2, 2.4), SpreadAngle = Vector2.new(25, 25),
					Size = NumberSequence.new(0.35, 0), Shape = Enum.ParticleEmitterShape.Disc, ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
					EmissionDirection = Enum.NormalId.Top })
			end
		end
		if core then
			-- Brilho em volta do núcleo + motes subindo pelo tubo.
			emitter(core, "glow", ARC, { Rate = 3, Lifetime = NumberRange.new(0.8, 1.2), Speed = NumberRange.new(0), LockedToPart = true,
				Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 3), NumberSequenceKeypoint.new(1, 4.5) }) })
			emitter(core, "sparkle", rgb(255, 170, 240), { Rate = 10, Lifetime = NumberRange.new(0.6, 1.1), Speed = NumberRange.new(2, 4),
				SpreadAngle = Vector2.new(180, 180), Size = NumberSequence.new(0.3, 0), Drag = 3 })
			local basePart = chamber and (chamber :: Model).PrimaryPart
			if basePart then
				local a = Instance.new("Attachment")
				a.Name = "LabRise"
				a.Parent = basePart
				a.WorldCFrame = CFrame.new(basePart.Position + Vector3.yAxis * (basePart.Size.X*.5 + .3))
				emitter(a, "sparkle", rgb(235, 140, 255), { Rate = 6, Lifetime = NumberRange.new(1.8, 2.4), Speed = NumberRange.new(2, 3),
					Size = NumberSequence.new(0.25, 0.05), Shape = Enum.ParticleEmitterShape.Disc, ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
					EmissionDirection = Enum.NormalId.Top })
			end
		end
		machines[console] = { Rings = rings, Core = core, Light = core and core:FindFirstChildOfClass("PointLight"), Glows = glows, Base = base, Burst = 0 }
		localizeSign()
	end)
end

local function animateMachines(dt: number)
	local t = os.clock()
	for console, m in machines do
		if not console.Parent then
			machines[console] = nil
			continue
		end
		local speed = 0.6 + m.Burst * 6
		for i, ring in m.Rings do
			local b = m.Base[ring]
			if b and ring.Parent then
				ring:PivotTo(CFrame.new(b.Position + Vector3.yAxis * math.sin(t * 1.4 + i * 1.7) * 0.35) * CFrame.Angles(0, t * speed * (if i % 2 == 0 then -1 else 1), 0))
			end
		end
		if m.Core then
			local s = 2.2 * (1 + 0.08 * math.sin(t * 3) + m.Burst * 0.6)
			m.Core.Size = Vector3.one * s
			m.Core.CFrame = CFrame.new(m.Core.Position) * CFrame.Angles(0,t*.75,0) * CFrame.Angles(math.pi/4,0,.615)
		end
		if m.Light then
			m.Light.Brightness = 2 + math.sin(t * 3) * 0.6 + m.Burst * 4
			m.Light.Range = 14 + m.Burst * 10
		end
		for i, g in m.Glows do
			g.Transparency = 0.15 + 0.25 * (0.5 + 0.5 * math.sin(t * 2.2 + i * math.pi))
		end
		m.Burst = math.max(0, m.Burst - dt * 0.4)
	end
	for model in spinning do
		if model.Parent and model:IsDescendantOf(game) then
			model:PivotTo(model:GetPivot() * CFrame.Angles(0, dt * 0.6, 0))
		else
			spinning[model] = nil
		end
	end
end

-- ===== Cutscene do dono (pulável) =====

local function cinemaModel(species: string, stage: number?, size: string?): Model
	local m = CreatureVisual.model(species, stage or 1)
	CreatureVisual.applyVariants(m, species, nil, size or "Normal", true)
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored, d.CanCollide, d.CanQuery, d.CanTouch = true, false, false, false
		end
	end
	return m
end

local function fitHeight(m: Model, height: number)
	local _, size = m:GetBoundingBox()
	if size.Y > 0 then m:ScaleTo(m:GetScale() * height / size.Y) end
end

local function standOn(m: Model, ground: Vector3, facing: Vector3)
	local cf, size = m:GetBoundingBox()
	local offset = m:GetPivot().Position.Y - (cf.Position.Y - size.Y / 2)
	m:PivotTo(CFrame.lookAt(ground + Vector3.yAxis * offset, ground + Vector3.yAxis * offset + facing))
end

local function playCinema(payload: any)
	local lab = labModel()
	local chamber = lab and lab:FindFirstChild("Chamber")
	local capA = lab and lab:FindFirstChild("CapsuleA")
	local capB = lab and lab:FindFirstChild("CapsuleB")
	local name = VariantFx.name(payload.Species, nil)
	local tier = payload.Rarity or "Common"
	if not (lab and chamber and capA and capB) then
		NotifyController.show(Locale.t("lab.cin.result", { name = name }), "reward")
		return
	end
	local camera = workspace.CurrentCamera
	local cleanup: { () -> () } = {}
	local skipped, done = false, false

	-- HUD some, boneco trava, música abaixa.
	local gui = localPlayer:WaitForChild("PlayerGui")
	for _, screen in gui:GetChildren() do
		if screen:IsA("ScreenGui") and screen.Enabled and screen.Name ~= "JuiceOverlay" then
			screen.Enabled = false
			table.insert(cleanup, function() screen.Enabled = true end)
		end
	end
	local coreGui: { [Enum.CoreGuiType]: boolean } = {}
	for _, kind in Enum.CoreGuiType:GetEnumItems() do
		if kind ~= Enum.CoreGuiType.All then coreGui[kind] = StarterGui:GetCoreGuiEnabled(kind) end
	end
	pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.All, false)
	table.insert(cleanup, function()
		for kind, on in coreGui do pcall(StarterGui.SetCoreGuiEnabled, StarterGui, kind, on) end
	end)
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.AssemblyLinearVelocity = Vector3.zero
		root.Anchored = true
		table.insert(cleanup, function() if root.Parent then root.Anchored = false end end)
	end
	MusicController.duck(true)
	localPlayer:SetAttribute("Cinema", true)
	table.insert(cleanup, function()
		MusicController.duck(false)
		localPlayer:SetAttribute("Cinema", nil)
	end)

	-- Pasta própria da cena (a do Juice é compartilhada: nunca destruir).
	local fx = Instance.new("Folder")
	fx.Name = "LabCinema"
	fx.Parent = workspace
	-- Seguidores do dono somem durante a cena (não tampam a câmara).
	local hidden: { BasePart } = {}
	for _, f in CollectionService:GetTagged("FollowerCreature") do
		if f:GetAttribute("OwnerUserId") == localPlayer.UserId then
			for _, d in f:GetDescendants() do
				if d:IsA("BasePart") and d.LocalTransparencyModifier < 1 then
					d.LocalTransparencyModifier = 1
					table.insert(hidden, d)
				end
			end
		end
	end
	table.insert(cleanup, function()
		for _, d in hidden do d.LocalTransparencyModifier = 0 end
	end)
	local core = chamber:FindFirstChild("Core") :: BasePart?
	local corePos = if core then core.Position else (chamber :: Model):GetPivot().Position + Vector3.yAxis * 6
	local chamberFloor = Vector3.new(corePos.X, ((chamber :: Model).PrimaryPart :: BasePart).Position.Y + 0.8, corePos.Z)
	local facing = Vector3.new(-1, 0, 0) -- a câmara olha para a entrada (oeste)
	local coreColor0 = if core then core.Color else ARC

	-- Pais nas cápsulas.
	local parents: { Model } = {}
	for i, cap in { capA, capB } do
		local info = payload.Parents and payload.Parents[i]
		local pad = (cap :: Model).PrimaryPart
		if info and pad then
			local m = cinemaModel(info.Species, info.Stage, "Normal")
			fitHeight(m, 3.6)
			standOn(m, pad.Position + Vector3.yAxis * 0.4, facing)
			m.Parent = fx
			local h = Instance.new("Highlight")
			h.FillColor, h.OutlineColor = WHITE, if i == 1 then rgb(90, 220, 255) else rgb(255, 200, 90)
			h.FillTransparency, h.OutlineTransparency = 1, 0.3
			h.Parent = m
			table.insert(parents, m)
		end
	end
	-- Resultado (escondido até revelar).
	local result = cinemaModel(payload.Species, payload.Stage, payload.Size)
	fitHeight(result, 4.6)
	standOn(result, chamberFloor + Vector3.yAxis * 0.6, facing)
	local resultHl = Instance.new("Highlight")
	resultHl.FillColor, resultHl.OutlineColor = WHITE, rarityColor(tier)
	resultHl.FillTransparency, resultHl.OutlineTransparency = 0, 0
	resultHl.Parent = result
	table.insert(cleanup, function()
		fx:Destroy()
		result:Destroy()
		if core then core.Color = coreColor0 end
	end)

	-- Cor do mundo + tela (tarjas, legenda, pular).
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "LabGrade"
	grade.Parent = Lighting
	table.insert(cleanup, function() grade:Destroy() end)
	local function gradeTo(t: number, props: { [string]: any })
		TweenService:Create(grade, TweenInfo.new(t, Enum.EasingStyle.Sine), props):Play()
	end
	local screen = Build.new("ScreenGui", { Name = "LabCinema", ResetOnSpawn = false, DisplayOrder = 40, IgnoreGuiInset = true, Parent = gui })
	table.insert(cleanup, function() screen:Destroy() end)
	for _, y in { 0, 1 } do
		local bar = Build.new("Frame", { AnchorPoint = Vector2.new(0, y), Position = UDim2.fromScale(0, y), Size = UDim2.new(1, 0, 0, 0),
			BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, Parent = screen })
		TweenService:Create(bar, TweenInfo.new(0.6, Enum.EasingStyle.Quart), { Size = UDim2.new(1, 0, 0.12, 0) }):Play()
	end
	local caption = Build.text({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.94), Size = UDim2.new(0.8, 0, 0, 42),
		Text = "", TextStrokeTransparency = 0.4, MaxTextSize = 34, ZIndex = 3, Parent = screen })
	local skip = Build.button({ Name = "Skip", Text = Locale.t("evo.skip"), Color = Theme.Info, Size = UDim2.fromOffset(130, 44),
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -28, 0.94, 0), TextSize = 22, Parent = screen }, function()
		skipped = true
	end)
	skip.ZIndex = 4

	-- Câmera: começa entre as cápsulas e se aproxima da câmara.
	local prevType, prevFov = camera.CameraType, camera.FieldOfView
	camera.CameraType = Enum.CameraType.Scriptable
	table.insert(cleanup, function()
		camera.CameraType = if prevType == Enum.CameraType.Scriptable then Enum.CameraType.Custom else prevType
		camera.FieldOfView = prevFov
	end)
	local t0 = os.clock()
	local push, shake, fov, orbit = 0, 0, 68, 0
	local camConn = RunService.RenderStepped:Connect(function(dt)
		orbit += dt * (0.08 + push * 0.3)
		local dir = (CFrame.Angles(0, orbit * 0.35 - 0.25, 0) * CFrame.new(Vector3.zero, -facing)).LookVector
		local d = 25 - 12 * push
		local pos = corePos - dir * d + Vector3.yAxis * (5 - 3.5 * push)
		local jitter = if shake > 0 then Vector3.new(math.random() - 0.5, math.random() - 0.5, 0) * shake else Vector3.zero
		camera.CFrame = CFrame.lookAt(pos, corePos - Vector3.yAxis * 1.2) * CFrame.new(jitter)
		camera.FieldOfView += (fov - camera.FieldOfView) * math.min(1, dt * 5)
	end)
	table.insert(cleanup, function() camConn:Disconnect() end)
	local m = machines[(lab :: Model):FindFirstChild("Console") :: Model]

	local function hold(seconds: number): boolean
		local untilT = os.clock() + seconds
		while os.clock() < untilT do
			if skipped then return false end
			RunService.RenderStepped:Wait()
		end
		return true
	end
	local function say(text: string)
		caption.Text = text
		Build.pop(caption, 0.15)
	end

	-- Energia correndo dos pais até o núcleo.
	local function stream(from: Vector3, color: Color3)
		local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.Transparency, p.Size = true, false, false, 1, Vector3.one
		p.Position = from
		p.Parent = fx
		a0.Parent = p
		a1.WorldPosition = corePos
		a1.Parent = workspace.Terrain
		table.insert(cleanup, function() a1:Destroy() end)
		local beam = Instance.new("Beam")
		beam.Attachment0, beam.Attachment1 = a0, a1
		beam.Color = ColorSequence.new(color, WHITE)
		beam.LightEmission, beam.Width0, beam.Width1, beam.FaceCamera = 1, 0.8, 0.3, true
		beam.CurveSize0 = 3
		beam.Parent = p
	end

	-- Redemoinho: partículas nascem numa esfera em volta do núcleo e são sugadas para dentro.
	local shell = Instance.new("Part")
	shell.Shape, shell.Size, shell.Transparency = Enum.PartType.Ball, Vector3.one * 14, 1
	shell.Anchored, shell.CanCollide, shell.CanQuery, shell.CanTouch = true, false, false, false
	shell.Position = corePos
	shell.Parent = fx
	local vortex = emitter(shell, "sparkle", ARC, { Rate = 0, Lifetime = NumberRange.new(0.55, 0.8), Speed = NumberRange.new(9, 13),
		Shape = Enum.ParticleEmitterShape.Sphere, ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward, ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface,
		Size = NumberSequence.new(0.45, 0.1), Drag = 0 })
	local swirl = emitter(core or shell, "vortex", ARC, { Rate = 0, Lifetime = NumberRange.new(0.5, 0.7), Speed = NumberRange.new(0), LockedToPart = true,
		Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(260, 360), Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2), NumberSequenceKeypoint.new(1, 6) }) })
	table.insert(cleanup, function() swirl:Destroy() end)

	local function reveal()
		vortex.Enabled, swirl.Enabled = false, false
		for _, p in parents do p.Parent = nil end
		result.Parent = fx
		TweenService:Create(resultHl, TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { FillTransparency = 1, OutlineTransparency = 0.4 }):Play()
		if core then core.Color = rarityColor(tier) end
		shake, push, fov = 0, 0.55, 60
		grade.Brightness, grade.Saturation, grade.TintColor = 0.55, 0.25, Color3.new(1, 1, 1)
		gradeTo(1.4, { Brightness = 0, Saturation = 0, Contrast = 0 })
		Juice.flash(WHITE, 1)
		Juice.shake(0.5)
		Juice.shockwave(chamberFloor + Vector3.yAxis * 0.2, rarityColor(tier), 16)
		Juice.burst(corePos, rarityColor(tier), 40, "star", 1.6)
		Juice.burst(corePos, Theme.Gold, 24, "confetti", 1.3)
		Juice.column(chamberFloor, 6, rarityColor(tier), 5)
		local rank = table.find(Lab.Tiers, tier) or 1
		if rank >= 4 then -- Épico ou melhor: segunda onda e mais tremor.
			task.delay(0.25, function()
				Juice.shockwave(chamberFloor + Vector3.yAxis * 0.2, WHITE, 22)
				Juice.burst(corePos, rarityColor(tier), 50, "spark", 2)
				Juice.shake(0.7)
			end)
		end
		Audio.play("Fanfare", { volume = 0.9 })
		Audio.play("RareReveal", { volume = 1 })
		Audio.play("EggReveal", { volume = 0.9 })
		-- Faixa: nome, raridade e NOVO!
		local banner = Build.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.2), Size = UDim2.fromOffset(520, 108),
			BackgroundColor3 = Theme.BgDark, BackgroundTransparency = 0.12, ZIndex = 5, Parent = screen },
			{ Build.corner(), Build.stroke(rarityColor(tier), 3), Build.gradient(rarityColor(tier):Lerp(Theme.BgDark, 0.55), Theme.BgDark) })
		Build.text({ Position = UDim2.fromScale(0.04, 0.06), Size = UDim2.fromScale(0.92, 0.5), Text = name, MaxTextSize = 44, ZIndex = 6, Parent = banner })
		Build.text({ Position = UDim2.fromScale(0.04, 0.58), Size = UDim2.fromScale(0.92, 0.34), MaxTextSize = 24, ZIndex = 6, Parent = banner,
			Text = Locale.t("rarity." .. tier), TextColor3 = rarityColor(tier) })
		if payload.IsNew then
			local chipNew = Build.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -18, 0, 4), Size = UDim2.fromOffset(110, 36),
				Rotation = 8, BackgroundColor3 = Theme.Gold, ZIndex = 7, Parent = banner }, { Build.corner(UDim.new(1, 0)), Build.stroke(WHITE, 2) })
			Build.text({ Size = UDim2.fromScale(1, 1), Text = Locale.t("lab.cin.new"), MaxTextSize = 22, TextColor3 = rgb(90, 40, 10),
				TextStrokeTransparency = 1, ZIndex = 8, Parent = chipNew })
			task.delay(0.35, function()
				if chipNew.Parent then Build.pop(chipNew, 0.4) Audio.play("Sparkle", { volume = 0.8, pitch = 1.5 }) end
			end)
		end
		-- Raios girando atrás da faixa.
		local rays: { Frame } = {}
		for i = 1, 12 do
			table.insert(rays, Build.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = banner.Position, Size = UDim2.fromOffset(26, 0),
				BackgroundColor3 = rarityColor(tier), BorderSizePixel = 0, ZIndex = 4, Rotation = i * 15, Parent = screen }, {
				Build.new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.5, 0.35), NumberSequenceKeypoint.new(1, 1) }) }) }))
		end
		for _, r in rays do
			TweenService:Create(r, TweenInfo.new(0.6, Enum.EasingStyle.Back), { Size = UDim2.fromOffset(26, 760) }):Play()
		end
		local rayConn = RunService.RenderStepped:Connect(function(dt)
			for _, r in rays do r.Rotation += dt * 14 end
		end)
		table.insert(cleanup, function() rayConn:Disconnect() end)
		Build.pop(banner, 0.5)
		say(Locale.t("lab.cin.result", { name = name }))
		skip.Visible = false
	end

	local ok = pcall(function()
		-- 1) Os pais entram nas cápsulas; o mundo escurece.
		gradeTo(1.2, { Brightness = -0.2, Saturation = -0.6, Contrast = 0.15, TintColor = rgb(225, 205, 255) })
		say(Locale.t("lab.cin.start"))
		Audio.play("EggShimmer", { volume = 0.8 })
		for i, p in parents do
			Juice.burst(p:GetPivot().Position, if i == 1 then rgb(90, 220, 255) else rgb(255, 200, 90), 14, "star", 0.9)
		end
		if not hold(1.4) then return end
		-- 2) Viram luz e a energia corre para o núcleo.
		for i, p in parents do
			local h = p:FindFirstChildOfClass("Highlight")
			if h then TweenService:Create(h, TweenInfo.new(1, Enum.EasingStyle.Quad), { FillTransparency = 0 }):Play() end
			stream(p:GetPivot().Position + Vector3.yAxis * 2, if i == 1 then rgb(90, 220, 255) else rgb(255, 200, 90))
		end
		Audio.play("EggRise", { volume = 0.9 })
		push, shake, fov = 0.25, 0.05, 64
		if m then m.Burst = 0.6 end
		if not hold(1.2) then return end
		for _, p in parents do
			local s0 = p:GetScale()
			task.spawn(function()
				local born = os.clock()
				while p.Parent and os.clock() - born < 0.9 do
					p:ScaleTo(s0 * math.max(0.05, 1 - (os.clock() - born) / 0.9))
					RunService.RenderStepped:Wait()
				end
				p.Parent = nil
			end)
		end
		Juice.burst(corePos, ARC, 18, "spark", 1.1)
		Juice.shockwave(chamberFloor + Vector3.yAxis * 0.2, ARC, 9)
		-- 3) Suspense: o núcleo cicla as cores das raridades, cada vez mais rápido, e para no resultado.
		local order = {}
		for _, tr in Lab.Tiers do if Config.Rarities[tr] then table.insert(order, tr) end end
		local gap, pitch, idx = 0.32, 0.8, 0
		while gap > 0.05 do
			idx = idx % #order + 1
			if core then core.Color = rarityColor(order[idx]) end
			Audio.play("Sparkle", { volume = 0.45, pitch = pitch })
			pitch = math.min(2.2, pitch + 0.06)
			local k = 1 - gap / 0.32
			push, fov, shake = 0.25 + 0.65 * k, 64 - 8 * k, 0.05 + 0.3 * k
			if m then m.Burst = 0.6 + k end
			vortex.Rate, swirl.Rate = 40 + 160 * k, 2 + 8 * k
			vortex.Color = ColorSequence.new(rarityColor(order[idx]))
			if not hold(gap) then return end
			gap *= 0.88
		end
		if core then core.Color = rarityColor(tier) end
		gradeTo(0.45, { Brightness = 0.35 })
		Audio.play("EggRise", { volume = 1, pitch = 1.4 })
		shake = 0.4
		if not hold(0.55) then return end
		-- 4) Revelação.
		reveal()
		done = true
		hold(4)
	end)
	if not ok or (skipped and not done) then
		if not done then
			reveal()
			done = true
			task.wait(1.6)
		end
	end
	for i = #cleanup, 1, -1 do
		pcall(cleanup[i])
	end
end

-- Núcleo Rúnico caiu: ícone grande nasce no meio da tela, gira, brilha e encolhe para cima.
local function coreFound(payload: any)
	NotifyController.show(Locale.t("lab.n.core", { n = payload.N or 0 }), "reward")
	Audio.play("RareReveal", { volume = 0.7, pitch = 1.2 })
	Audio.play("Sparkle", { volume = 0.8, pitch = 1.3 })
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		Juice.burst(root.Position + Vector3.yAxis * 2, ARC, 22, "star", 1.2)
		Juice.column(root.Position - Vector3.yAxis * 3, 5, ARC, 3)
	end
	local gui = localPlayer:FindFirstChild("PlayerGui")
	if not gui or localPlayer:GetAttribute("Cinema") then return end
	local screen = Build.new("ScreenGui", { Name = "CoreFound", ResetOnSpawn = false, DisplayOrder = 30, IgnoreGuiInset = true, Parent = gui })
	local icon = CoreIcon.new({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.42), Size = UDim2.fromOffset(0, 0), ZIndex = 2, Parent = screen })
	local label = Build.text({ AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.42, 70), Size = UDim2.fromOffset(360, 40),
		Text = "+" .. tostring(payload.Got or 1) .. "  " .. Locale.t("lab.cores", { n = payload.N or 0 }), TextColor3 = rgb(255, 190, 245),
		MaxTextSize = 30, TextTransparency = 1, Parent = screen })
	TweenService:Create(icon, TweenInfo.new(0.45, Enum.EasingStyle.Back), { Size = UDim2.fromOffset(110, 110) }):Play()
	TweenService:Create(label, TweenInfo.new(0.3), { TextTransparency = 0 }):Play()
	local gem = icon:FindFirstChild("Gem") :: Frame?
	if gem then TweenService:Create(gem, TweenInfo.new(1.4, Enum.EasingStyle.Quart), { Rotation = 45 + 360 }):Play() end
	task.delay(1.5, function()
		TweenService:Create(icon, TweenInfo.new(0.5, Enum.EasingStyle.Quart, Enum.EasingDirection.In),
			{ Size = UDim2.fromOffset(20, 20), Position = UDim2.fromScale(0.5, 0.05) }):Play()
		TweenService:Create(label, TweenInfo.new(0.35), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		task.wait(0.55)
		screen:Destroy()
	end)
end

-- Outros jogadores: a máquina estoura de luz no mundo.
local function playWorld(payload: any)
	local at = payload.Machine
	if typeof(at) ~= "Vector3" then return end
	local lab = labModel()
	local chamber = lab and lab:FindFirstChild("Chamber")
	local core = chamber and chamber:FindFirstChild("Core") :: BasePart?
	local pos = if core then core.Position else at
	if (workspace.CurrentCamera.CFrame.Position - pos).Magnitude > 200 then return end
	local console = lab and lab:FindFirstChild("Console")
	local m = console and machines[console :: Model]
	if m then m.Burst = 1.6 end
	local color = rarityColor(payload.Rarity or "Common")
	Juice.burst(pos, color, 24, "star", 1.3)
	Juice.shockwave(pos - Vector3.yAxis * 5, color, 14)
	Juice.worldText(pos + Vector3.yAxis * 6, VariantFx.name(payload.Species, nil), color, 36)
	Audio.playAt("RareReveal", pos, { volume = 0.6 })
end

function LabController.Init()
	panel = Panel.new("Lab", "lab.title", Vector2.new(820, 540))
end

function LabController.Start()
	for _, tagged in CollectionService:GetTagged(Lab.Tag) do register(tagged) end
	CollectionService:GetInstanceAddedSignal(Lab.Tag):Connect(register)
	RunService.Heartbeat:Connect(animateMachines)
	State.Changed:Connect(draw)
	Locale.Changed:Connect(function()
		draw()
		localizeSign()
	end)
	task.delay(5, localizeSign)
	Net.event("Fx").OnClientEvent:Connect(function(name, payload)
		if type(payload) ~= "table" then return end
		if name == "CoreFound" then
			coreFound(payload)
			return
		end
		if name ~= "LabFusion" then return end
		if payload.UserId == localPlayer.UserId then
			picks = {}
			if panel.IsOpen then panel:close() end
			task.spawn(function()
				local ok, err = pcall(playCinema, payload)
				if not ok then
					warn("[RunanTamers:Lab]", err)
					localPlayer:SetAttribute("Cinema", nil)
				end
			end)
		else
			playWorld(payload)
		end
	end)
end

return LabController
