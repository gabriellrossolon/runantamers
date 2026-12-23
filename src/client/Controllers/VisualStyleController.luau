--!strict
-- Visual "anime" do jogo inteiro (dono, 22/12/2026): o Roblox não tem shader próprio, então o estilo vem de
-- iluminação + pós-processamento (Lighting). Só no cliente; não toca servidor.
-- Esta é a camada FIXA (igual a qualquer hora):
--  • Cores vivas (saturação e contraste), sombra recortada, quase sem brilho plástico.
--  • Desfoque só no fundo distante (o perto e a praça ficam nítidos).
-- A camada do HORÁRIO (cor da luz, céu, sombra, brilho) fica no DayNightController, por cima desta.
-- Sem contorno escuro nos personagens (testado e recusado pelo dono, 22/12/2026).
--
-- Voltar ao visual original: tirar "VisualStyleController" e "DayNightController" do ORDER em Main.client.luau.
-- O Lighting salvo no place não foi alterado; os valores dele estão em ORIGINAL abaixo, caso alguém mexa no place.

local Lighting = game:GetService("Lighting")

local VisualStyleController = {}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local STYLE = {
	Lighting = {
		EnvironmentDiffuseScale = 0.35,
		EnvironmentSpecularScale = 0.15,
		ShadowSoftness = 0.08,
	},
	ColorCorrectionEffect = { Saturation = 0.28, Contrast = 0.12, Brightness = 0.02 },
	BloomEffect = { Size = 28 },
	-- Nítido até ~125 studs (70 + 55); só o fundo amacia. Nada perto da câmera desfoca.
	DepthOfFieldEffect = { Enabled = true, FarIntensity = 0.6, FocusDistance = 70, InFocusRadius = 55, NearIntensity = 0 },
}

-- Visual original do place (lido em 22/12/2026), só para referência/restauração manual.
local ORIGINAL = {
	Lighting = {
		ClockTime = 15.85,
		Brightness = 2.85,
		Ambient = rgb(68, 72, 96),
		OutdoorAmbient = rgb(112, 124, 152),
		ColorShift_Top = rgb(31, 16, 4),
		ColorShift_Bottom = rgb(4, 5, 10),
		EnvironmentDiffuseScale = 0.72,
		EnvironmentSpecularScale = 0.85,
		ShadowSoftness = 0.39,
		ExposureCompensation = -0.09,
	},
	ColorCorrectionEffect = { Saturation = 0.035, Contrast = 0.025, Brightness = 0.01, TintColor = rgb(255, 251, 246) },
	BloomEffect = { Intensity = 0.29, Size = 22, Threshold = 1.75 },
	Atmosphere = { Density = 0.31, Haze = 1.55, Glare = 0.48, Color = rgb(218, 232, 250), Decay = rgb(162, 173, 202) },
	DepthOfFieldEffect = { Enabled = false, FarIntensity = 0.1, FocusDistance = 0.05, InFocusRadius = 30, NearIntensity = 0.75 },
}
VisualStyleController.ORIGINAL = ORIGINAL

-- Efeito do Lighting com o nome do place (Grade, Bloom...); se não existir, cria um.
function VisualStyleController.effect(className: string, name: string): Instance
	local found = Lighting:FindFirstChild(name)
	if found and found.ClassName == className then
		return found
	end
	local made = Instance.new(className)
	made.Name = name
	made.Parent = Lighting
	return made
end

local NAMES = {
	ColorCorrectionEffect = "Grade",
	BloomEffect = "Bloom",
	Atmosphere = "Atmosphere",
	DepthOfFieldEffect = "DepthOfField",
}

local function apply(style: any)
	for prop, value in style.Lighting do
		(Lighting :: any)[prop] = value
	end
	for className, name in NAMES do
		local inst = VisualStyleController.effect(className, name)
		for prop, value in style[className] or {} do
			(inst :: any)[prop] = value
		end
	end
end

function VisualStyleController.Init()
	apply(STYLE)
end

return VisualStyleController
