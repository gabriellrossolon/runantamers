--!strict
-- Ícone de elemento (Config/Elements), desenhado em camadas:
--   sombra -> esfera com degradê da cor do elemento -> brilho de vidro -> símbolo claro com contorno escuro.
-- Elementos raros (Arcano, Vazio, Astral) ganham aro dourado girando e uma faísca piscando.
-- Também desenha a seta de vantagem (▲ verde, flutuando) e desvantagem (▼ vermelha).
local RunService = game:GetService("RunService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Glyph = require(script.Parent.SkillGlyph)

local Badge = {}

local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)
local GOLD = Color3.fromRGB(255, 214, 92)
local GOOD = Color3.fromRGB(85, 215, 95)
local BAD = Color3.fromRGB(235, 75, 70)

-- Tons derivados da cor do elemento: claro (topo da esfera), escuro (base) e contorno.
function Badge.tones(color: Color3): (Color3, Color3, Color3)
	return color:Lerp(WHITE, 0.32), color:Lerp(BLACK, 0.5), color:Lerp(BLACK, 0.72)
end

-- Animações contínuas (aro girando, faísca, seta flutuando) num único Heartbeat.
local spinning: { [UIGradient]: boolean } = {}
local twinkles: { [UIScale]: number } = {}
local floats: { [Frame]: number } = {}
local loop: RBXScriptConnection? = nil
local function animate()
	if loop then
		return
	end
	loop = RunService.Heartbeat:Connect(function()
		local t = os.clock()
		local r = (t * 110) % 360
		for g in spinning do
			if g.Parent then
				g.Rotation = r
			else
				spinning[g] = nil
			end
		end
		for s, phase in twinkles do
			if s.Parent then
				local k = math.max(0, math.sin(t * 2.6 + phase))
				s.Scale = k * k
			else
				twinkles[s] = nil
			end
		end
		for f, amp in floats do
			if f.Parent then
				f.Position = UDim2.fromOffset(0, -math.abs(math.sin(t * 4.2)) * amp)
			else
				floats[f] = nil
			end
		end
	end)
end

local function make(class: string, props: { [string]: any }, parent: Instance): any
	local inst = Instance.new(class)
	for k, v in props do
		(inst :: any)[k] = v
	end
	inst.Parent = parent
	return inst
end

local function round(parent: Instance)
	make("UICorner", { CornerRadius = UDim.new(1, 0) }, parent)
end

-- Esfera (sombra + corpo + brilho + camada do símbolo). Devolve corpo e camada do símbolo.
local function sphere(parent: Frame, size: number, z: number): (Frame, Frame)
	local shadow = make("Frame", {
		Name = "Shadow", Size = UDim2.fromScale(1, 1), Position = UDim2.fromOffset(0, math.max(1, size * 0.08)),
		BackgroundColor3 = BLACK, BackgroundTransparency = 0.55, BorderSizePixel = 0, ZIndex = z,
	}, parent)
	round(shadow)
	local body = make("Frame", {
		Name = "Body", Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = z + 1,
	}, parent)
	round(body)
	make("UIGradient", { Name = "Fill", Rotation = 90 }, body)
	make("UIStroke", { Name = "Ring", Thickness = if size < 30 then 1.2 else size / 13, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, body)
	local gloss = make("Frame", {
		Name = "Gloss", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.06),
		Size = UDim2.fromScale(0.72, 0.44), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = z + 2,
	}, body)
	round(gloss)
	make("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1) }),
	}, gloss)
	local icon = make("Frame", {
		Name = "Icon", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(40, 40), BackgroundTransparency = 1, ZIndex = z + 3,
	}, body)
	-- Pequeno (cartas, nomes): símbolo maior e contorno fino, senão o contorno engole o desenho.
	make("UIScale", { Scale = size / 40 * (if size < 30 then 0.9 else 0.74) }, icon)
	body:SetAttribute("Small", size < 30)
	return body, icon
end

local function paint(body: Frame, color: Color3)
	local light, dark, edge = Badge.tones(color)
	local fill = body:FindFirstChild("Fill") :: UIGradient
	fill.Color = ColorSequence.new(light, dark)
	local ring = body:FindFirstChild("Ring") :: UIStroke
	ring.Color = edge
end

-- Cria o ícone (ainda sem elemento). size em pixels.
function Badge.new(parent: Instance, size: number, props: { [string]: any }?): Frame
	local frame = Instance.new("Frame")
	frame.Name = "ElementBadge"
	frame.Size = UDim2.fromOffset(size, size)
	frame.BackgroundTransparency = 1
	frame.Visible = false
	for k, v in props or {} do
		(frame :: any)[k] = v
	end
	local z = frame.ZIndex
	sphere(frame, size, z)
	-- Arte pronta (Config.Elements.Icons.Sheet): o emblema desenhado substitui a esfera; a esfera fica
	-- só de reserva, caso a folha não exista.
	if Config.Elements.Icons.Sheet then
		local body = frame:FindFirstChild("Body") :: Frame
		body.Visible = false
		local shadow = frame:FindFirstChild("Shadow") :: Frame
		shadow.BackgroundTransparency = 0.7
		shadow.Size = UDim2.fromScale(0.9, 0.9)
		shadow.Position = UDim2.new(0.05, 0, 0.05, math.max(1, size * 0.06))
		make("ImageLabel", {
			Name = "Emblem", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit,
			Image = Config.Elements.Icons.Sheet, ImageRectSize = Vector2.new(Config.Elements.Icons.Cell, Config.Elements.Icons.Cell),
			ZIndex = z + 1,
		}, frame)
	end
	-- Aro dourado e faísca dos raros (escondidos até `set` pedir).
	local halo = make("Frame", {
		Name = "Halo", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, 2, 1, 2), BackgroundTransparency = 1, ZIndex = z + 4, Visible = false,
	}, frame)
	round(halo)
	local haloStroke = make("UIStroke", { Thickness = math.max(2, size / 10), Color = WHITE }, halo)
	make("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, GOLD), ColorSequenceKeypoint.new(0.35, WHITE),
			ColorSequenceKeypoint.new(0.5, GOLD), ColorSequenceKeypoint.new(1, Color3.fromRGB(200, 140, 40)),
		}),
	}, haloStroke)
	local spark = make("Frame", {
		Name = "Spark", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.1, 0.12),
		Size = UDim2.fromOffset(math.max(9, size * 0.45), math.max(9, size * 0.45)), BackgroundTransparency = 1, ZIndex = z + 6, Visible = false,
	}, frame)
	local sparkScale = make("UIScale", { Scale = 0 }, spark)
	for _, rot in { 0, 90 } do
		local ray = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 0, 0, math.max(2, size / 11)),
			Rotation = rot, BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = z + 6,
		}, spark)
		round(ray)
	end
	twinkles[sparkScale] = math.random() * 6
	frame.Parent = parent
	return frame
end

-- Define o elemento (nil esconde).
function Badge.set(frame: Frame, elementId: string?)
	local def = elementId and Config.Elements.ById[elementId]
	frame.Visible = def ~= nil
	if not def or frame:GetAttribute("Element") == def.Id then
		return
	end
	frame:SetAttribute("Element", def.Id)
	local emblem = frame:FindFirstChild("Emblem") :: ImageLabel?
	if emblem then
		local icons = Config.Elements.Icons
		local index = (table.find(icons.Order, def.Id) or #icons.Order) - 1
		emblem.ImageRectOffset = Vector2.new(index % icons.Columns, index // icons.Columns) * icons.Cell
		-- O emblema já tem aro dourado nos raros: fica só a faísca piscando.
		local spark = frame:FindFirstChild("Spark") :: Frame
		spark.Visible = def.Rare
		return
	end
	local body = frame:FindFirstChild("Body") :: Frame
	paint(body, def.Color)
	local _, _, edge = Badge.tones(def.Color)
	local icon = body:FindFirstChild("Icon") :: Frame
	icon:SetAttribute("Symbol", nil)
	Glyph.set(icon, "El" .. def.Id, {
		Color = Color3.fromRGB(255, 252, 238), Thickness = if body:GetAttribute("Small") then 4 else 3.4,
		Outline = edge, OutlineWidth = if body:GetAttribute("Small") then 1.6 else 2.6, Round = true, ZIndex = icon.ZIndex,
	})
	local halo = frame:FindFirstChild("Halo") :: Frame
	local spark = frame:FindFirstChild("Spark") :: Frame
	halo.Visible = def.Rare
	spark.Visible = def.Rare
	local grad = (halo:FindFirstChildOfClass("UIStroke") :: UIStroke):FindFirstChildOfClass("UIGradient") :: UIGradient
	if def.Rare then
		spinning[grad] = true
		animate()
	else
		spinning[grad] = nil
	end
end

-- Emblema neutro (cinza, sem símbolo): "sem elemento".
function Badge.setNeutral(frame: Frame)
	frame.Visible = true
	if frame:GetAttribute("Element") == "Neutral" then
		return
	end
	frame:SetAttribute("Element", "Neutral")
	local spark = frame:FindFirstChild("Spark") :: Frame
	spark.Visible = false
	local halo = frame:FindFirstChild("Halo") :: Frame
	halo.Visible = false
	local emblem = frame:FindFirstChild("Emblem") :: ImageLabel?
	if emblem then
		local icons = Config.Elements.Icons
		local index = (table.find(icons.Order, "Neutral") or #icons.Order) - 1
		emblem.ImageRectOffset = Vector2.new(index % icons.Columns, index // icons.Columns) * icons.Cell
		return
	end
	local body = frame:FindFirstChild("Body") :: Frame
	paint(body, Color3.fromRGB(138, 147, 168))
	local icon = body:FindFirstChild("Icon") :: Frame
	icon:SetAttribute("Symbol", nil)
	for _, child in icon:GetChildren() do
		if child.Name == "Stroke" then
			child:Destroy()
		end
	end
end

-- Seta de vantagem/desvantagem: bolinha verde com ▲▲ (flutua) ou vermelha com ▼▼.
function Badge.arrow(parent: Instance, size: number, props: { [string]: any }?): Frame
	local frame = Instance.new("Frame")
	frame.Name = "ElementEdge"
	frame.Size = UDim2.fromOffset(size, size)
	frame.BackgroundTransparency = 1
	frame.Visible = false
	for k, v in props or {} do
		(frame :: any)[k] = v
	end
	local float = make("Frame", { Name = "Float", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = frame.ZIndex }, frame)
	sphere(float, size, frame.ZIndex)
	frame.Parent = parent
	return frame
end

function Badge.setArrow(frame: Frame, relation: string?)
	local up = relation == "Strong"
	local down = relation == "Weak"
	frame.Visible = up or down
	local float = frame:FindFirstChild("Float") :: Frame
	if not (up or down) then
		floats[float] = nil
		return
	end
	local body = float:FindFirstChild("Body") :: Frame
	local color = if up then GOOD else BAD
	paint(body, color)
	local _, _, edge = Badge.tones(color)
	local icon = body:FindFirstChild("Icon") :: Frame
	icon:SetAttribute("Symbol", nil)
	Glyph.set(icon, if up then "Up" else "Down", {
		Color = WHITE, Thickness = if body:GetAttribute("Small") then 4.8 else 4.2,
		Outline = edge, OutlineWidth = if body:GetAttribute("Small") then 1.6 else 2.6, Round = true, ZIndex = icon.ZIndex,
	})
	if up then
		floats[float] = math.max(1.5, frame.AbsoluteSize.Y * 0.12)
		animate()
	else
		floats[float] = nil
		float.Position = UDim2.new()
	end
end

-- Etiqueta "ícone + nome do elemento" (cartas de Criaturas, revelação de captura).
function Badge.chip(parent: Instance, elementId: string, height: number, label: string, props: { [string]: any }?): Frame?
	local def = Config.Elements.ById[elementId]
	if not def then
		return nil
	end
	local light, dark, edge = Badge.tones(def.Color)
	local chip = make("Frame", {
		Name = "ElementChip", AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, height),
		BackgroundColor3 = WHITE, BorderSizePixel = 0,
	}, parent)
	for k, v in props or {} do
		(chip :: any)[k] = v
	end
	round(chip)
	make("UIGradient", { Rotation = 90, Color = ColorSequence.new(light:Lerp(def.Color, 0.4), dark:Lerp(def.Color, 0.35)) }, chip)
	make("UIStroke", {
		Thickness = math.max(1, height / 14), Color = if def.Rare then GOLD else edge, ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, chip)
	make("UIPadding", { PaddingLeft = UDim.new(0, 2), PaddingRight = UDim.new(0, math.floor(height * 0.45)) }, chip)
	make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, math.floor(height * 0.2)), SortOrder = Enum.SortOrder.LayoutOrder,
	}, chip)
	local badge = Badge.new(chip, height - 4, { LayoutOrder = 1, ZIndex = chip.ZIndex + 1 })
	Badge.set(badge, elementId)
	-- O raro mostra a faísca, mas sem a sombra cortando a borda da etiqueta.
	local shadow = badge:FindFirstChild("Shadow") :: Frame
	shadow.Visible = false
	make("TextLabel", {
		Name = "Label", AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, height), LayoutOrder = 2,
		BackgroundTransparency = 1, Font = Enum.Font.FredokaOne, Text = label, TextSize = math.floor(height * 0.66),
		TextColor3 = WHITE, TextStrokeColor3 = edge, TextStrokeTransparency = 0.2, ZIndex = chip.ZIndex + 1,
	}, chip)
	return chip
end

return Badge
