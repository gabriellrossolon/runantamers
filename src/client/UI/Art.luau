--!strict
-- Imagens da UI (Config.UiArt): ícones das folhas e molduras 9-slice.
--  Art.icon(name, props)     ImageLabel com o ícone (folha + recorte).
--  Art.setIcon(label, name)  troca o ícone de um ImageLabel/ImageButton.
--  Art.frame(name, props, scale)  ImageLabel com a moldura em 9-slice. scale = tamanho dos cantos
--      (1 = como na imagem; ~0.25 para botões de 48 px).
--  Art.skin(gui, name, scale)  veste um GuiObject existente: some o fundo/gradiente/contorno e entra
--      a moldura atrás do conteúdo (filho "Skin", ZIndex 0).
--  Art.buttonFrame(color)    nome da moldura de botão mais próxima de uma cor.

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)

-- Sem Build aqui: o Build usa este módulo (botões).
local function new(className: string, props: { [string]: any }): any
	local inst = Instance.new(className)
	local parent = props.Parent
	for k, v in props do
		if k ~= "Parent" then
			(inst :: any)[k] = v
		end
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

local UiArt = Config.UiArt

local Art = {}

function Art.has(name: string): boolean
	return UiArt.Icons[name] ~= nil
end

function Art.setIcon(label: ImageLabel | ImageButton, name: string?)
	local def = name and UiArt.Icons[name]
	if not def then
		label.Image = ""
		return
	end
	if def.Image then -- ícone avulso (imagem própria, sem folha)
		label.Image = def.Image
		label.ImageRectOffset, label.ImageRectSize = Vector2.zero, Vector2.zero
		return
	end
	label.Image = UiArt.Sheets[def.Sheet :: number]
	label.ImageRectOffset = def.Offset :: Vector2
	label.ImageRectSize = UiArt.Cell
end

function Art.icon(name: string?, props: { [string]: any }?): ImageLabel
	local base: { [string]: any } = { BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit }
	for k, v in props or {} do
		base[k] = v
	end
	local label = new("ImageLabel", base) :: ImageLabel
	Art.setIcon(label, name)
	return label
end

local function applyFrame(image: ImageLabel | ImageButton, name: string, scale: number?)
	local def = UiArt.Frames[name]
	if not def then
		return
	end
	image.Image = def.Image
	if name == "Ribbon" or name == "Slot" then
		image.ScaleType = Enum.ScaleType.Fit
	else
		image.ScaleType = Enum.ScaleType.Slice
		image.SliceCenter = def.Slice
		image.SliceScale = scale or 0.3
	end
end

function Art.setFrame(image: ImageLabel | ImageButton, name: string, scale: number?)
	applyFrame(image, name, scale)
end

function Art.frame(name: string, props: { [string]: any }?, scale: number?): ImageLabel
	local base: { [string]: any } = { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }
	for k, v in props or {} do
		base[k] = v
	end
	local image = new("ImageLabel", base) :: ImageLabel
	applyFrame(image, name, scale)
	return image
end

-- Barra com moldura dourada: a moldura (miolo escuro opaco) fica atrás e o preenchimento na frente,
-- recortado por dentro da borda. Devolve o preenchimento (Size.X.Scale = fração).
function Art.bar(parent: GuiObject, color: Color3, scale: number?): ImageLabel
	local s = scale or 0.2
	new("ImageLabel", {
		Name = "BarBack",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = parent.ZIndex,
		Image = UiArt.Frames.BarFrame.Image,
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = UiArt.Frames.BarFrame.Slice,
		SliceScale = s,
		Parent = parent,
	})
	local inset = math.max(3, math.floor(22 * s + 0.5))
	local inner = new("Frame", {
		Name = "BarInner",
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Position = UDim2.fromOffset(inset, inset - 1),
		Size = UDim2.new(1, -inset * 2, 1, -(inset - 1) * 2),
		ZIndex = parent.ZIndex + 1,
		Parent = parent,
	})
	local fill = Art.frame("BarFill", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		ImageColor3 = color,
		ZIndex = parent.ZIndex + 1,
		Parent = inner,
	}, s * 0.8)
	return fill
end

function Art.skin(gui: GuiObject, name: string, scale: number?): ImageLabel
	gui.BackgroundTransparency = 1
	for _, child in gui:GetChildren() do
		if child:IsA("UIGradient") or child:IsA("UIStroke") then
			child:Destroy()
		end
	end
	local old = gui:FindFirstChild("Skin")
	if old then
		old:Destroy()
	end
	return Art.frame(name, { Name = "Skin", ZIndex = 0, Parent = gui }, scale)
end

-- Botões: verde, vermelho, dourado, azul, roxo, cinza (molduras do lote 1).
local BUTTONS = {
	{ "ButtonGreen", Color3.fromRGB(90, 210, 110) },
	{ "ButtonRed", Color3.fromRGB(240, 80, 90) },
	{ "ButtonGold", Color3.fromRGB(255, 200, 70) },
	{ "ButtonBlue", Color3.fromRGB(80, 150, 255) },
	{ "ButtonPurple", Color3.fromRGB(170, 100, 255) },
	{ "ButtonGray", Color3.fromRGB(125, 130, 150) },
}

function Art.buttonFrame(color: Color3): string
	local h, s, v = color:ToHSV()
	if s < 0.25 or v < 0.35 then
		return "ButtonGray"
	end
	local best, bestD = "ButtonBlue", math.huge
	for _, entry in BUTTONS do
		local bh, bs = entry[2]:ToHSV()
		if bs >= 0.25 then
			local d = math.min(math.abs(h - bh), 1 - math.abs(h - bh))
			if d < bestD then
				best, bestD = entry[1], d
			end
		end
	end
	return best
end

return Art
