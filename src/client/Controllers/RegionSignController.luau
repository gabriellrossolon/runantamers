--!strict
-- Placas de direção da Floresta (22/12/2026, dono: "não dá pra saber que direção tem que ir").
-- O mapa só tem a madeira: cada tábua é uma peça com a tag "RegionSign" e o atributo Zone (id de
-- Config.ForestZones). O cliente escreve nas duas faces o nome da região e a faixa de nível, no
-- idioma do jogador. A ponta da seta (tag "RegionSignPaint", mesmo Zone) leva a tinta do perigo.
--
-- Texto ENTALHADO, não de interface (dono: "parece texto de UI em cima da placa"): letra escura da
-- cor do sulco, sem contorno, com um filete claro logo abaixo (a borda iluminada do corte) e luz da
-- cena por cima (LightInfluence 1), igual à madeira. Fonte de letreiro antigo (Fondamento).
-- Com StreamingEnabled a tábua pode chegar depois: escuta as tags.

local CollectionService = game:GetService("CollectionService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Forest = require(Shared.Config.ForestZones)
local Levels = require(Shared.Config.Levels)
local Locale = require(Shared.Locale)

local RegionSignController = {}

local TAG = "RegionSign"
local PAINT_TAG = "RegionSignPaint"

local FONT = "rbxasset://fonts/families/Fondamento.json"
local GROOVE = Color3.fromRGB(36, 19, 9) -- fundo do sulco
local EDGE = Color3.fromRGB(226, 186, 138) -- borda do corte pegando luz
local WOOD = Color3.fromRGB(178, 130, 86) -- mesma cor da tábua (mapa)

-- Cor do perigo (a mesma do letreiro de entrada, Lib/ForestGuide): perigo alto puxa para o vermelho.
local function dangerColor(zone: string, danger: number?): Color3
	local region = Forest.Zones[zone]
	local accent = Forest.Colors[zone] or (region and region.Color) or Color3.new(1, 1, 1)
	if danger and danger >= 4 then
		return accent:Lerp(Color3.fromRGB(255, 95, 80), .55)
	elseif danger == 3 then
		return accent:Lerp(Color3.fromRGB(255, 150, 90), .3)
	end
	return accent
end

local signs: { [BasePart]: { SurfaceGui } } = {}

local function texts(zone: string): (string, string)
	if zone == "Crown" then
		return Locale.t("zone.Crown"), Locale.t("sign.crown")
	end
	local lo, hi = Levels.range("Forest", zone)
	local danger = Forest.Danger[zone] or 1
	return Locale.t("zone." .. zone), Locale.t("sign.rank", { a = lo, b = hi, danger = Locale.t("sign.danger." .. danger) })
end

local function paint(board: BasePart)
	local guis = signs[board]
	local zone = board:GetAttribute("Zone")
	if not guis or typeof(zone) ~= "string" then
		return
	end
	local name, rank = texts(zone)
	for _, gui in guis do
		for _, label in gui:GetDescendants() do
			if label:IsA("TextLabel") then
				label.Text = if label:GetAttribute("Line") == "Name" then name else rank
			end
		end
	end
end

-- Uma linha entalhada: o filete claro (deslocado para baixo) e o sulco por cima.
local function carve(parent: Instance, line: string, y: number, height: number, weight: Enum.FontWeight, maxSize: number)
	for _, layer in { "Edge", "Groove" } do
		local label = Instance.new("TextLabel")
		label.Name = line .. layer
		label:SetAttribute("Line", line)
		label.BackgroundTransparency = 1
		label.AnchorPoint = Vector2.new(0.5, 0)
		label.Position = UDim2.new(0.5, 0, y, if layer == "Edge" then 3 else 0)
		label.Size = UDim2.fromScale(1, height)
		label.FontFace = Font.new(FONT, weight)
		label.TextScaled = true
		label.TextColor3 = if layer == "Edge" then EDGE else GROOVE
		label.TextTransparency = if layer == "Edge" then 0.4 else 0
		label.Parent = parent
		local limit = Instance.new("UITextSizeConstraint")
		limit.MaxTextSize = maxSize
		limit.Parent = label
	end
end

local function face(board: BasePart, side: Enum.NormalId): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Name = "RegionSign_" .. side.Name
	gui.Face = side
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 64
	gui.LightInfluence = 1 -- sombra e luz do dia/noite iguais às da madeira
	gui.Brightness = 1
	gui.MaxDistance = 140
	gui.ClipsDescendants = true
	gui.Adornee = board

	local pad = Instance.new("Frame")
	pad.Name = "Pad"
	pad.BackgroundTransparency = 1
	pad.Size = UDim2.fromScale(1, 1)
	pad.Parent = gui
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0.06, 0)
	padding.PaddingRight = UDim.new(0.06, 0)
	padding.PaddingTop = UDim.new(0.07, 0)
	padding.PaddingBottom = UDim.new(0.1, 0)
	padding.Parent = pad

	carve(pad, "Name", 0, 0.58, Enum.FontWeight.Regular, 72)
	carve(pad, "Rank", 0.6, 0.38, Enum.FontWeight.Regular, 44)

	gui.Parent = board
	return gui
end

local function add(instance: Instance)
	if not instance:IsA("BasePart") or signs[instance] then
		return
	end
	signs[instance] = { face(instance, Enum.NormalId.Front), face(instance, Enum.NormalId.Back) }
	paint(instance)
end

local function remove(instance: Instance)
	local guis = instance:IsA("BasePart") and signs[instance]
	if guis then
		for _, gui in guis do
			gui:Destroy()
		end
		signs[instance :: BasePart] = nil
	end
end

-- Tinta gasta na ponta da seta: cor do perigo misturada à madeira, para parecer pintada à mão.
local function tint(instance: Instance)
	local zone = instance:GetAttribute("Zone")
	if instance:IsA("BasePart") and typeof(zone) == "string" then
		instance.Color = dangerColor(zone, Forest.Danger[zone]):Lerp(WOOD, 0.28)
		instance.Material = Enum.Material.Wood
	end
end

function RegionSignController.Start()
	for _, board in CollectionService:GetTagged(TAG) do
		add(board)
	end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(add)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(remove)
	for _, tip in CollectionService:GetTagged(PAINT_TAG) do
		tint(tip)
	end
	CollectionService:GetInstanceAddedSignal(PAINT_TAG):Connect(tint)
	Locale.Changed:Connect(function()
		for board in signs do
			paint(board)
		end
	end)
end

return RegionSignController
