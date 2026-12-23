--!strict
-- Classe do Runan e efeitos de equipe na tela (Config/Classes, arte do lote 7 em Config/UiArt).
--   ClassBadge.icon(parent, speciesId, size, props)   brasão da classe (ImageLabel); nil se sem classe.
--   ClassBadge.chip(parent, speciesId, height, props)  etiqueta "brasão + nome da classe".
--   ClassBadge.effectChip(parent, effectId, height, label, props)  etiqueta "triângulo + texto".
local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Locale = require(Shared.Locale)
local Art = require(script.Parent.Art)

local ClassBadge = {}

local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)

local function make(class: string, props: { [string]: any }, parent: Instance?): any
	local inst = Instance.new(class)
	for k, v in props do
		(inst :: any)[k] = v
	end
	inst.Parent = parent
	return inst
end

-- Etiqueta arredondada na cor dada, com ícone à esquerda e texto.
local function pill(parent: Instance, color: Color3, icon: string, height: number, text: string, props: { [string]: any }?): Frame
	local edge = color:Lerp(BLACK, 0.7)
	local chip = make("Frame", {
		Name = "Chip", AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, height),
		BackgroundColor3 = WHITE, BorderSizePixel = 0,
	}, nil)
	for k, v in props or {} do
		(chip :: any)[k] = v
	end
	make("UICorner", { CornerRadius = UDim.new(1, 0) }, chip)
	make("UIGradient", { Rotation = 90, Color = ColorSequence.new(color:Lerp(WHITE, 0.18), color:Lerp(BLACK, 0.38)) }, chip)
	make("UIStroke", { Thickness = math.max(1, height / 14), Color = edge, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, chip)
	make("UIPadding", { PaddingLeft = UDim.new(0, 1), PaddingRight = UDim.new(0, math.floor(height * 0.45)) }, chip)
	make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, math.floor(height * 0.18)), SortOrder = Enum.SortOrder.LayoutOrder,
	}, chip)
	-- O ícone passa um pouco da altura da etiqueta: o brasão/triângulo "salta" da borda.
	local img = Art.icon(icon, {
		Name = "Icon", Size = UDim2.fromOffset(height + 4, height + 4), LayoutOrder = 1, ZIndex = chip.ZIndex + 1,
	})
	img.Parent = chip
	make("TextLabel", {
		Name = "Label", AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, height), LayoutOrder = 2,
		BackgroundTransparency = 1, Font = Enum.Font.FredokaOne, Text = text, TextSize = math.floor(height * 0.64),
		TextColor3 = WHITE, TextStrokeColor3 = edge, TextStrokeTransparency = 0.15, ZIndex = chip.ZIndex + 1,
	}, chip)
	chip.Parent = parent
	return chip
end

function ClassBadge.icon(parent: Instance, speciesId: string, size: number, props: { [string]: any }?): ImageLabel?
	local def = Config.Classes.of(speciesId)
	if not def then
		return nil
	end
	local base: { [string]: any } = { Name = "ClassIcon", Size = UDim2.fromOffset(size, size) }
	for k, v in props or {} do
		base[k] = v
	end
	local img = Art.icon(def.Icon, base)
	img:SetAttribute("Class", def.Id)
	img.Parent = parent
	return img
end

-- Troca o brasão de um ícone já criado (ficha que muda de Runan).
function ClassBadge.set(img: ImageLabel, speciesId: string?)
	local def = speciesId and Config.Classes.of(speciesId)
	img.Visible = def ~= nil
	if def and img:GetAttribute("Class") ~= def.Id then
		img:SetAttribute("Class", def.Id)
		Art.setIcon(img, def.Icon)
	end
end

function ClassBadge.chip(parent: Instance, speciesId: string, height: number, props: { [string]: any }?): Frame?
	local def = Config.Classes.of(speciesId)
	if not def then
		return nil
	end
	local chip = pill(parent, def.Color, def.Icon, height, Locale.t("class." .. def.Id), props)
	chip.Name = "ClassChip"
	return chip
end

function ClassBadge.effectChip(parent: Instance, effectId: string, height: number, label: string, props: { [string]: any }?): Frame?
	local def = Config.Classes.Effects[effectId]
	if not def then
		return nil
	end
	local chip = pill(parent, def.Color:Lerp(BLACK, 0.15), "Fx_" .. effectId, height, label, props)
	chip.Name = "EffectChip"
	return chip
end

return ClassBadge
