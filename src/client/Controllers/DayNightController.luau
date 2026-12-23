--!strict
-- Ciclo de dia e noite no cliente (Config.DayNight). A hora vem do WorldClock, que é a mesma para todos.
-- Camada do HORÁRIO por cima do estilo anime fixo (VisualStyleController): posição do sol/lua, cor da luz,
-- da sombra e do céu, brilho do bloom. Os valores mudam suavemente entre os pontos-chave de KEYS.
-- Lampiões do mapa acendem ao anoitecer, um por um, e apagam ao amanhecer.
-- Na virada (noite caiu / amanheceu) uma faixa curta avisa, porque o spawn muda (Config.DayNight.Species).
-- Só visual: o servidor decide o spawn pelo mesmo relógio.

local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Locale = require(Shared.Locale)
local WorldClock = require(Shared.Util.WorldClock)
local Build = require(script.Parent.Parent.UI.Build)
local Juice = require(script.Parent.Parent.Lib.Juice)
local Audio = require(script.Parent.Parent.Lib.Audio)
local VisualStyleController = require(script.Parent.VisualStyleController)

local DayNightController = {}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

type Key = {
	Brightness: number,
	Ambient: Color3,
	OutdoorAmbient: Color3,
	ColorShift_Top: Color3,
	ColorShift_Bottom: Color3,
	ExposureCompensation: number,
	Tint: Color3,
	BloomIntensity: number,
	BloomThreshold: number,
	AtmDensity: number,
	AtmHaze: number,
	AtmGlare: number,
	AtmColor: Color3,
	AtmDecay: Color3,
}

-- Pontos-chave por hora do jogo. Entre dois, mistura suave. O "dia" é o visual anime aprovado (22/12/2026);
-- o pôr do sol e a noite saíram dos presets testados com o dono.
local DAY: Key = {
	Brightness = 3.1, Ambient = rgb(105, 100, 135), OutdoorAmbient = rgb(150, 150, 175),
	ColorShift_Top = rgb(45, 28, 8), ColorShift_Bottom = rgb(10, 14, 35), ExposureCompensation = 0.05,
	Tint = rgb(255, 250, 245), BloomIntensity = 0.45, BloomThreshold = 1.6,
	AtmDensity = 0.24, AtmHaze = 0.6, AtmGlare = 0.35, AtmColor = rgb(205, 225, 255), AtmDecay = rgb(150, 175, 225),
}
local NIGHT: Key = {
	Brightness = 1.6, Ambient = rgb(80, 75, 135), OutdoorAmbient = rgb(95, 95, 160),
	ColorShift_Top = rgb(20, 10, 40), ColorShift_Bottom = rgb(10, 10, 40), ExposureCompensation = 0.35,
	Tint = rgb(225, 220, 255), BloomIntensity = 0.9, BloomThreshold = 1.05,
	AtmDensity = 0.36, AtmHaze = 1.2, AtmGlare = 0.2, AtmColor = rgb(140, 140, 220), AtmDecay = rgb(80, 60, 150),
}
local DAWN: Key = {
	Brightness = 2.4, Ambient = rgb(120, 105, 140), OutdoorAmbient = rgb(165, 145, 165),
	ColorShift_Top = rgb(70, 40, 30), ColorShift_Bottom = rgb(20, 15, 35), ExposureCompensation = 0.15,
	Tint = rgb(255, 235, 235), BloomIntensity = 0.55, BloomThreshold = 1.4,
	AtmDensity = 0.3, AtmHaze = 1.2, AtmGlare = 0.6, AtmColor = rgb(255, 215, 210), AtmDecay = rgb(200, 150, 180),
}
local GOLDEN: Key = {
	Brightness = 3.2, Ambient = rgb(110, 80, 105), OutdoorAmbient = rgb(165, 120, 120),
	ColorShift_Top = rgb(90, 45, 10), ColorShift_Bottom = rgb(30, 15, 40), ExposureCompensation = 0.1,
	Tint = rgb(255, 228, 200), BloomIntensity = 0.6, BloomThreshold = 1.4,
	AtmDensity = 0.33, AtmHaze = 1.4, AtmGlare = 1.2, AtmColor = rgb(255, 200, 160), AtmDecay = rgb(200, 120, 140),
}
local DUSK: Key = {
	Brightness = 2.0, Ambient = rgb(95, 75, 130), OutdoorAmbient = rgb(130, 100, 150),
	ColorShift_Top = rgb(50, 20, 40), ColorShift_Bottom = rgb(15, 10, 40), ExposureCompensation = 0.3,
	Tint = rgb(240, 215, 235), BloomIntensity = 0.75, BloomThreshold = 1.2,
	AtmDensity = 0.34, AtmHaze = 1.3, AtmGlare = 0.6, AtmColor = rgb(200, 150, 190), AtmDecay = rgb(120, 80, 160),
}

local KEYS: { { h: number, k: Key } } = {
	{ h = 0, k = NIGHT },
	{ h = 5, k = NIGHT },
	{ h = 6.5, k = DAWN },
	{ h = 9, k = DAY },
	{ h = 15.5, k = DAY },
	{ h = 16.9, k = GOLDEN },
	{ h = 18.3, k = DUSK },
	{ h = 19.5, k = NIGHT },
	{ h = 24, k = NIGHT },
}

-- Lampiões acendem antes da noite do spawn e apagam depois do amanhecer.
local LAMPS_ON = 18
local LAMPS_OFF = 6.3
local LAMP_COLOR = rgb(255, 190, 120)
local LAMP_CORE = rgb(255, 235, 190)
local LAMP_RANGE = 16
local LAMP_BRIGHTNESS = 1.8
local UPDATE = 0.1

local function smooth(t: number): number
	return t * t * (3 - 2 * t)
end

local function mix(a: Key, b: Key, t: number): Key
	local out = {} :: any
	for name, va in a :: any do
		local vb = (b :: any)[name]
		out[name] = if typeof(va) == "Color3" then (va :: Color3):Lerp(vb, t) else va + (vb - va) * t
	end
	return out
end

local function sample(hours: number): Key
	for i = 1, #KEYS - 1 do
		local a, b = KEYS[i], KEYS[i + 1]
		if hours >= a.h and hours <= b.h then
			local span = b.h - a.h
			return mix(a.k, b.k, if span > 0 then smooth((hours - a.h) / span) else 0)
		end
	end
	return NIGHT
end

local grade: ColorCorrectionEffect
local bloom: BloomEffect
local atmosphere: Atmosphere

-- O sol anda em passos (22/12/2026, dono: "as sombras demoram ~10 s para carregar"): o Roblox guarda a
-- sombra do cenário parado e a refaz aos poucos; com o sol mudando a cada 0,1 s esse refazer nunca
-- terminava depois de um salto de câmera (portal). Passo de 0,1 h = ~6 s reais de dia, 1,5° de sol.
-- Cores e céu seguem suaves (abaixo).
local SUN_STEP = 0.1

local function applyTime(hours: number)
	local k = sample(hours)
	local sun = math.floor(hours / SUN_STEP) * SUN_STEP
	if Lighting.ClockTime ~= sun then
		Lighting.ClockTime = sun
	end
	Lighting.Brightness = k.Brightness
	Lighting.Ambient = k.Ambient
	Lighting.OutdoorAmbient = k.OutdoorAmbient
	Lighting.ColorShift_Top = k.ColorShift_Top
	Lighting.ColorShift_Bottom = k.ColorShift_Bottom
	Lighting.ExposureCompensation = k.ExposureCompensation
	grade.TintColor = k.Tint
	bloom.Intensity = k.BloomIntensity
	bloom.Threshold = k.BloomThreshold
	atmosphere.Density = k.AtmDensity
	atmosphere.Haze = k.AtmHaze
	atmosphere.Glare = k.AtmGlare
	atmosphere.Color = k.AtmColor
	atmosphere.Decay = k.AtmDecay
end

---------------------------------------------------------------------------------------------------
-- Lampiões: modelos do mapa "Lamp", "ArenaLamp", "Lamp1L"... (uma MeshPart "Mesh" cada). A luz fica
-- pendurada na própria peça: com o streaming, sai e volta junto com ela.

type Lamp = { light: PointLight, glow: ImageLabel, core: ImageLabel }
local lamps: { [BasePart]: Lamp } = {}
local lampsOn = false

local function isLampModel(model: Instance?): boolean
	if not model or not model:IsA("Model") then
		return false
	end
	local name = model.Name
	return name == "Lamp" or name == "ArenaLamp" or string.match(name, "^Lamp%d[LR]$") ~= nil
end

local function setLamp(lamp: Lamp, on: boolean, delay: number)
	local info = TweenInfo.new(if on then 1.2 else 0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, delay)
	TweenService:Create(lamp.light, info, { Brightness = if on then LAMP_BRIGHTNESS else 0 }):Play()
	TweenService:Create(lamp.glow, info, { ImageTransparency = if on then 0.25 else 1 }):Play()
	TweenService:Create(lamp.core, info, { ImageTransparency = if on then 0 else 1 }):Play()
end

local function addLamp(part: BasePart)
	if lamps[part] or not part:IsA("MeshPart") or part.Name ~= "Mesh" or not isLampModel(part.Parent) then
		return
	end
	-- A peça pode sair e voltar com o streaming: não duplica a luz.
	local old = part:FindFirstChild("NightLamp")
	if old then
		old:Destroy()
	end
	-- A lanterna fica pendurada no braço do poste, à direita (+X da peça), um quarto acima do centro.
	-- Proporção medida no modelo (vale para todos os tamanhos do mesmo poste).
	local anchor = Instance.new("Attachment")
	anchor.Name = "NightLamp"
	anchor.Position = Vector3.new(part.Size.X * 0.29, part.Size.Y * 0.25, 0)
	local light = Instance.new("PointLight")
	light.Color = LAMP_COLOR
	light.Range = LAMP_RANGE
	light.Brightness = if lampsOn then LAMP_BRIGHTNESS else 0
	light.Shadows = false
	light.Parent = anchor
	local board = Instance.new("BillboardGui")
	board.Size = UDim2.fromScale(3.6, 3.6)
	board.StudsOffset = Vector3.new(0, 0, 1) -- um pouco à frente do vidro, para o vidro não esconder
	board.LightInfluence = 0
	board.MaxDistance = 220
	board.Adornee = anchor
	board.Parent = anchor
	local glow = Instance.new("ImageLabel")
	glow.BackgroundTransparency = 1
	glow.Size = UDim2.fromScale(1, 1)
	glow.Image = Juice.PFX.glow
	glow.ImageColor3 = LAMP_COLOR
	glow.ImageTransparency = if lampsOn then 0.25 else 1
	glow.Parent = board
	-- Miolo mais claro (a chama).
	local core = glow:Clone()
	core.Size = UDim2.fromScale(0.45, 0.45)
	core.Position = UDim2.fromScale(0.275, 0.275)
	core.ImageColor3 = LAMP_CORE
	core.ImageTransparency = if lampsOn then 0 else 1
	core.Parent = board
	anchor.Parent = part
	local lamp = { light = light, glow = glow, core = core }
	lamps[part] = lamp
	part.AncestryChanged:Connect(function()
		if not part:IsDescendantOf(workspace) then
			lamps[part] = nil
		end
	end)
end

local function setLamps(on: boolean, instant: boolean)
	if lampsOn == on then
		return
	end
	lampsOn = on
	for _, lamp in lamps do
		-- Um por um: cada poste acende num instante diferente.
		setLamp(lamp, on, if instant then 0 else math.random() * 3.5)
	end
end

---------------------------------------------------------------------------------------------------
-- Faixa da virada: título grande e suave no alto da tela.

local function announce(night: boolean)
	local player = Players.LocalPlayer
	if player:GetAttribute("Cinema") then
		return
	end
	local playerGui = player:WaitForChild("PlayerGui")
	local previous = playerGui:FindFirstChild("DayNightBanner")
	if previous then
		previous:Destroy() -- um aviso por vez
	end
	local gui = Build.new("ScreenGui", {
		Name = "DayNightBanner",
		ResetOnSpawn = false,
		DisplayOrder = 25,
		IgnoreGuiInset = true,
		Parent = playerGui,
	})
	local holder = Build.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.25),
		Size = UDim2.fromOffset(620, 130),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	local tone = if night then rgb(150, 140, 255) else rgb(255, 200, 110)
	local glow = Build.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.new(1.2, 0, 0, 80),
		BackgroundColor3 = tone,
		BackgroundTransparency = 1,
		Parent = holder,
	}, {
		Build.new("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.3, 0.6),
				NumberSequenceKeypoint.new(0.5, 0.4),
				NumberSequenceKeypoint.new(0.7, 0.6),
				NumberSequenceKeypoint.new(1, 1),
			}),
		}),
	})
	local title = Build.text({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.4),
		Size = UDim2.new(1, 0, 0, 70),
		Text = Locale.t(if night then "time.nightFell" else "time.dayBroke"),
		TextColor3 = Color3.new(1, 1, 1),
		TextStrokeColor3 = if night then rgb(30, 20, 70) else rgb(110, 60, 10),
		TextStrokeTransparency = 1,
		TextTransparency = 1,
		MaxTextSize = 60,
		Parent = holder,
	})
	Build.new("UIGradient", {
		Color = if night then ColorSequence.new(rgb(235, 235, 255), rgb(160, 150, 255)) else ColorSequence.new(rgb(255, 250, 210), rgb(255, 185, 70)),
		Rotation = 90,
		Parent = title,
	})
	local sub = Build.text({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.4, 38),
		Size = UDim2.new(1, 0, 0, 30),
		Text = Locale.t(if night then "time.nightFellSub" else "time.dayBrokeSub"),
		TextStrokeTransparency = 1,
		TextTransparency = 1,
		MaxTextSize = 24,
		Parent = holder,
	})
	Audio.play("EggShimmer", { pitch = if night then 0.8 else 1.15 })
	local inInfo = TweenInfo.new(0.9, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
	holder.Position = UDim2.fromScale(0.5, 0.28)
	TweenService:Create(holder, inInfo, { Position = UDim2.fromScale(0.5, 0.25) }):Play()
	TweenService:Create(title, inInfo, { TextTransparency = 0, TextStrokeTransparency = 0 }):Play()
	TweenService:Create(sub, TweenInfo.new(0.9, Enum.EasingStyle.Quart, Enum.EasingDirection.Out, 0, false, 0.25), { TextTransparency = 0, TextStrokeTransparency = 0.3 }):Play()
	TweenService:Create(glow, inInfo, { BackgroundTransparency = 0.35 }):Play()
	glow.Size = UDim2.new(0, 0, 0, 80)
	TweenService:Create(glow, TweenInfo.new(0.7, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), { Size = UDim2.new(1.2, 0, 0, 80) }):Play()
	task.delay(3.2, function()
		local outInfo = TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		TweenService:Create(holder, outInfo, { Position = UDim2.fromScale(0.5, 0.22) }):Play()
		for _, label in { title, sub } do
			TweenService:Create(label, outInfo, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
		TweenService:Create(glow, outInfo, { BackgroundTransparency = 1 }):Play()
		task.delay(0.85, function()
			gui:Destroy()
		end)
	end)
end

---------------------------------------------------------------------------------------------------

function DayNightController.Init()
	grade = VisualStyleController.effect("ColorCorrectionEffect", "Grade") :: ColorCorrectionEffect
	bloom = VisualStyleController.effect("BloomEffect", "Bloom") :: BloomEffect
	atmosphere = VisualStyleController.effect("Atmosphere", "Atmosphere") :: Atmosphere
	local hours = WorldClock.hours()
	applyTime(hours)
	lampsOn = hours >= LAMPS_ON or hours < LAMPS_OFF
end

function DayNightController.Start()
	for _, inst in workspace:GetDescendants() do
		if inst:IsA("MeshPart") then
			addLamp(inst)
		end
	end
	workspace.DescendantAdded:Connect(function(inst)
		if inst:IsA("MeshPart") and inst.Name == "Mesh" then
			addLamp(inst)
		end
	end)

	local night = WorldClock.isNight()
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < UPDATE then
			return
		end
		elapsed = 0
		local hours = WorldClock.hours()
		applyTime(hours)
		setLamps(hours >= LAMPS_ON or hours < LAMPS_OFF, false)
		local nowNight = Config.DayNight.isNightHour(hours)
		if nowNight ~= night then
			night = nowNight
			-- Só avisa na virada de verdade (a hora pulou para perto do começo do período). Um salto de
			-- hora (teste no Studio) para o meio da tarde não vira "Amanheceu".
			local dn = Config.DayNight
			local since = (hours - (if night then dn.NightStart else dn.NightEnd)) % 24
			if since < 1 then
				announce(night)
			end
		end
	end)
end

-- Nome do período para mostrar (Ajustes no Studio).
function DayNightController.periodKey(hours: number): string
	if Config.DayNight.isNightHour(hours) then
		return "time.night"
	elseif hours < 9 then
		return "time.dawn"
	elseif hours >= 16.5 then
		return "time.dusk"
	end
	return "time.day"
end

return DayNightController
