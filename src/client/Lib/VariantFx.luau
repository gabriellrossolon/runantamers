--!strict
-- Visual das variantes elementais (Config/Variants), só no cliente. O servidor já tinge a textura
-- (CreatureVisual.applyVariants) e marca o modelo com o atributo "Variant"; aqui entram:
--  • contorno + brilho na cor do elemento (Highlight), pulsando devagar;
--  • luz do elemento;
--  • aura por elemento e efeitos animados nos ossos de cada espécie;
--  • "Variante por perto!": sininhos + brilho na primeira vez que uma aparece na tela.
--  VariantFx.attach(model)          liga o visual (wild ou seguidor); desliga sozinho ao sumir
--  VariantFx.name(species, variant) "Mossy Abissal" / "Abyssal Mossy"
--  VariantFx.color(variant)         cor do elemento
-- Highlight tem limite por cliente (31): só os mais perto da câmera ganham contorno.

local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Locale = require(Shared.Locale)
local Juice = require(script.Parent.Juice)
local Audio = require(script.Parent.Audio)

local VariantFx = {}

local rgb = Color3.fromRGB
local key = NumberSequenceKeypoint.new
local seq = NumberSequence.new
local range = NumberRange.new
local white = Color3.new(1, 1, 1)

local HIGHLIGHT_BUDGET = 20
local NEAR = 160 -- além disso a aura desliga (economia)

local TEX = {
	spark = "rbxassetid://8037777212",
	star = "rbxassetid://4963436775",
	specs = "rbxassetid://9997556038",
	glow = "rbxassetid://12082081459",
	rocks = "rbxassetid://12111686783", -- 2x2
	dust = "rbxassetid://12118180335",
	fumes = "rbxasset://textures/particles/fire_main.dds",
	leaf = "rbxassetid://91438805053805",
	bubble = "rbxassetid://101498647335548",
	ritual = "rbxassetid://126941874734351",
	hexagon = "rbxassetid://116108475646494",
	sparkle = "rbxassetid://108852916609535",
	vortex = "rbxassetid://135612297166754",
}

type Entry = {
	Model: Model,
	Anchors: { Attachment },
	Links: { Beam },
	NextBeat: number,
	LinkUntil: number,
	Element: string,
	Highlight: Highlight,
	Light: PointLight,
	Brightness: number,
	Phase: number,
	On: boolean,
	Fill: number,
}

local entries: { [Model]: Entry } = {}
local seenAnnounce: { [Model]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local dist: { [Entry]: number } = {}

function VariantFx.color(variant: string?): Color3
	local el = variant and Config.Elements.ById[variant]
	return if el then el.Color else white
end

function VariantFx.name(species: string, variant: string?): string
	if not variant then
		return species
	end
	return Locale.t("var.name", { name = species, el = Locale.t(`var.adj.{variant}`) })
end

local function emitter(parent: Instance, props: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = "VariantAura"
	e.LightInfluence = 0
	e.LightEmission = 0.6
	e.Rotation = range(-180, 180)
	for k, v in props do
		(e :: any)[k] = v
	end
	e.Parent = parent
	return e
end

local function fade(a: number, b: number?): NumberSequence
	return seq({ key(0, 1), key(0.15, a), key(0.7, b or a), key(1, 1) })
end

-- Pontos em espaço do modelo, convertidos para o osso na pose de repouso.
-- Cada assinatura usa dois ou três pontos. Só os próximos recebem pulsos.
local function signature(model: Model, body: BasePart, element: string, size: Vector3)
	local species = model:GetAttribute("Species")
	local anchors: { Attachment } = {}
	local links: { Beam } = {}
	local s = math.clamp(size.Y / 5, 0.45, 2) * 0.72
	local function point(boneName: string, x: number, y: number, z: number, texture: string,
		color: Color3, width: number, lift: number, locked: boolean?): Attachment
		local bone = body:FindFirstChild(boneName, true)
		local parent = if bone and bone:IsA("Bone") then bone else body
		local a = Instance.new("Attachment")
		a.Name = "VariantFocus"
		a.Parent = parent
		a.WorldCFrame = model:GetPivot() * CFrame.new(Vector3.new(x,y,z) * size)
		table.insert(anchors, a)
		local p = emitter(a, {
			Texture = texture, Color = ColorSequence.new(color:Lerp(white, 0.32), color),
			LightEmission = if texture == TEX.leaf then 0.18 else 0.88,
			Rate = 0, Lifetime = range(0.85, 1.15), LockedToPart = locked == true,
			SpreadAngle = Vector2.new(24,24), Speed = range(0.7 * math.abs(lift)*s, math.abs(lift)*s),
			EmissionDirection = if lift < 0 then Enum.NormalId.Bottom else Enum.NormalId.Top,
			Size = seq({key(0,0),key(0.24,width*s),key(0.65,width*s*0.72),key(1,0)}),
			RotSpeed = range(-80,80), Transparency = fade(0.22,0.46),
		})
		p.Name = "Signature"
		return a
	end
	local function link(a: Attachment, b: Attachment, color: Color3)
		local beam = Instance.new("Beam")
		beam.Attachment0, beam.Attachment1 = a,b
		beam.Color = ColorSequence.new(color,white)
		beam.Width0, beam.Width1 = 0.035*s, 0.018*s
		beam.Transparency = seq(0.56)
		beam.FaceCamera, beam.LightEmission, beam.Enabled = true,1,false
		beam.Parent = a
		table.insert(links,beam)
	end
	local amber, mint = rgb(255,158,38), rgb(74,255,231)
	for _, side in {-1,1} do
		if species == "Mossy" then
			if element == "Abyssal" then
				point("Crown",side*0.32,0.65,0,TEX.bubble,mint,0.55,1.6)
			else
				point("Crown",side*0.24,0.76,0,TEX.spark,amber,0.32,1.95)
			end
		elseif species == "Bloomback" then
			if element == "Astral" then
				point("Quills",side*.29,.77,.08,TEX.star,rgb(255,228,122),.86,.55,true)
			else
				point("Quills",side*.37,.6,.16,TEX.vortex,rgb(214,117,255),.95,1.15)
			end
		elseif species == "Shroom" then
			if element == "Abyssal" then
				point("Crown",side*0.38,0.51,-0.13,TEX.glow,mint,0.64,-1.2)
			else
				point("Crown",side*0.32,0.79,-0.18,TEX.star,rgb(255,195,82),0.89,0.74,true)
			end
		elseif species == "Bark" then
			if element == "Igneous" then
				point("Crown",side*0.21,0.72,0,TEX.fumes,amber,1.18,1.8)
			end
		elseif species == "Grumble" then
			local arm = if side < 0 then "ArmL" else "ArmR"
			if element == "Igneous" then
				point(arm,side*0.405,0.27,-0.2,TEX.fumes,rgb(255,92,18),1.34,1.45,true)
			else
				point(arm,side*0.37,0.68,0,TEX.leaf,rgb(175,255,70),0.65,-1.7)
			end
		elseif species == "Sylvar" then
			if element == "Astral" then
				point("Crown",side*0.39,0.96,0,TEX.star,rgb(255,222,116),0.93,0,true)
			else
				point("Tail",side*0.16,0.38,0.41,TEX.vortex,rgb(142,52,255),1.35,0.7)
			end
		end
	end
	if species == "Sylvar" and element == "Astral" then
		local apex = point("Crown",0,1.12,0,TEX.star,amber,1.16,0,true)
		link(anchors[1],apex,amber)
		link(anchors[2],apex,amber)
	end
	return anchors, links
end

-- Um detalhe ocasional por vez. A constelação só aparece ao conjurar.
local function beat(e: Entry, t: number, casting: boolean)
	e.NextBeat = t + (if e.Element == "Igneous" then 2 else 3.5) + math.random() * 2
	if #e.Anchors == 0 then return end
	local chosen = math.random(#e.Anchors)
	for i, a in e.Anchors do
		if casting or i == chosen then
			local p = a:FindFirstChild("Signature")
			if p and p:IsA("ParticleEmitter") then p:Emit(1) end
		end
	end
	if casting then
		for _, link in e.Links do link.Enabled = true end
		e.LinkUntil = t + 0.78
	end
end

local function detach(model: Model)
	local e = entries[model]
	if not e then
		return
	end
	entries[model] = nil
	dist[e] = nil
	e.Highlight:Destroy()
	e.Light:Destroy()
	for _, a in e.Anchors do a:Destroy() end
end

-- Liga o visual da variante num modelo (atributo "Variant"). Sem variante, não faz nada.
function VariantFx.attach(model: Model)
	local variant = model:GetAttribute("Variant") :: string?
	local body = model.PrimaryPart
	if entries[model] or not variant or not body or not Config.Variants.Looks[variant] then
		return
	end
	local look = Config.Variants.Looks[variant]
	local ext = model:GetExtentsSize()
	local s = math.clamp(math.max(ext.X, ext.Z) / 2, 0.8, 6)

	local hl = Instance.new("Highlight")
	hl.Name = "VariantGlow"
	hl.Adornee = model
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.FillColor = look.Fill
	-- Com skin recolorida a cor já está na textura: o brilho por cima fica bem leve.
	local fillAlpha = if model:GetAttribute("VariantSkin") then look.FillAlpha * 0.06 else look.FillAlpha
	hl.FillTransparency = 1 - fillAlpha
	hl.OutlineColor = look.Outline
	hl.OutlineTransparency = 0.78
	hl.Enabled = false
	hl.Parent = model

	local light = Instance.new("PointLight")
	light.Name = "VariantLight"
	light.Color = look.Light
	light.Range = math.clamp(s * 2.5, 4, 9)
	light.Brightness = 0.9
	light.Shadows = false
	light.Enabled = false
	light.Parent = body

	local anchors, links = signature(model, body, variant, ext)
	entries[model] = {
		Anchors = anchors, Links = links, LinkUntil = 0, NextBeat = os.clock() + math.random() * 3 + 1,
		Model = model,
		Element = variant,
		Highlight = hl,
		Light = light,
		Brightness = if variant == "Igneous" then 0.32 elseif variant == "Astral" then 0.24
			elseif variant == "Abyssal" and model:GetAttribute("Species") == "Shroom" then 0.15 else 0,
		Phase = math.random() * 6,
		On = false,
		Fill = fillAlpha,
	}
	model.AncestryChanged:Connect(function()
		if not model:IsDescendantOf(workspace) then
			detach(model)
		end
	end)
	model.Destroying:Connect(function()
		detach(model)
	end)
end

-- Aviso de "variante por perto" (uma vez por bicho, só selvagem, só se estiver na tela e perto).
local function announce(e: Entry, pos: Vector3)
	seenAnnounce[e.Model] = true
	local c = VariantFx.color(e.Element)
	local h = e.Model:GetExtentsSize().Y
	Audio.playAt("EggShimmer", pos, { volume = 0.7 })
	local species = (e.Model:GetAttribute("Species") :: string?) or ""
	Juice.worldText(pos + Vector3.yAxis * (h + 2.5), `{VariantFx.name(species, e.Element)}!`, c, 34)
end

local budgetList: { Entry } = {}
RunService.Heartbeat:Connect(function()
	local cam = workspace.CurrentCamera
	if not cam or next(entries) == nil then
		return
	end
	local camPos = cam.CFrame.Position
	local t = os.clock()
	table.clear(budgetList)
	for model, e in entries do
		local pos = model:GetPivot().Position
		local d = (pos - camPos).Magnitude
		dist[e] = d
		local on = d < NEAR
		local close = d < 58
		for _, link in e.Links do
			if link.Enabled and (not close or t >= e.LinkUntil) then link.Enabled = false end
		end
		if close and t >= e.NextBeat and #e.Anchors > 0 then beat(e, t, false) end
		if on ~= e.On then
			e.On = on
			e.Light.Enabled = on and e.Brightness > 0
			if not on then e.Highlight.Enabled = false end
		end
		if on then
			table.insert(budgetList, e)
			-- Pulso suave do brilho e da luz.
			local wave = 0.5 + 0.5 * math.sin(t * 2.2 + e.Phase)
			if e.Element == "Igneous" then
				wave = wave * 0.65 + 0.35 * math.noise(t * 7, e.Phase) + 0.2
			elseif e.Element == "Void" then
				wave = wave ^ 3
			end
			e.Highlight.FillTransparency = 1 - e.Fill * (0.7 + 0.3 * wave)
			e.Light.Brightness = e.Brightness * (0.65 + 0.35 * wave)
			if not seenAnnounce[model] and d < 70 and model:GetAttribute("SpawnId") then
				local _, visible = cam:WorldToViewportPoint(pos)
				if visible then
					announce(e, pos)
				end
			end
		end
	end
	table.sort(budgetList, function(a, b)
		return dist[a] < dist[b]
	end)
	for rank, e in budgetList do
		-- O brilho dourado de "pode domar" (StunGlow) tem prioridade sobre o da variante.
		e.Highlight.Enabled = rank <= HIGHLIGHT_BUDGET and not e.Model:FindFirstChild("StunGlow")
	end
end)

-- Poderes de variante ------------------------------------------------------------------------------
-- Mesmas habilidades da espécie (GDD §10), com a assinatura do elemento: cor dos golpes (no
-- WorldFxController) e um floreio próprio ao conjurar e ao acertar.
local Debris = game:GetService("Debris")

local function oneShot(pos: Vector3, life: number): Attachment
	local a = Instance.new("Attachment")
	a.Name = "VariantBurst"
	a.WorldPosition = pos
	a.Parent = workspace.Terrain
	Debris:AddItem(a, life)
	return a
end

local function emit(a: Attachment, n: number, props: { [string]: any })
	local e = emitter(a, props)
	e.Enabled = false
	e.Rate = 0
	e:Emit(math.max(1, math.round(n * 0.3)))
end

local function near(pos: Vector3): boolean
	local cam = workspace.CurrentCamera
	return cam ~= nil and (cam.CFrame.Position - pos).Magnitude < 140
end

-- Floreio do elemento num ponto. k = escala (≈ 1).
local function flourish(element: string, pos: Vector3, k: number)
	local a = oneShot(pos, 2.5)
	if element == "Igneous" then
		emit(a, math.round(16 * k), {
			Texture = TEX.spark, Color = ColorSequence.new(rgb(255, 235, 140), rgb(255, 60, 20)),
			Lifetime = range(0.5, 0.9), Speed = range(10 * k, 18 * k), SpreadAngle = Vector2.new(180, 180),
			Acceleration = Vector3.new(0, 6, 0), Drag = 3, Size = seq({ key(0, 0.35), key(1, 0) }),
			Transparency = seq({ key(0, 0), key(1, 1) }), LightEmission = 1,
		})
		emit(a, math.round(4 * k), {
			Texture = TEX.fumes, Color = ColorSequence.new(rgb(255, 180, 70), rgb(255, 50, 20)),
			Lifetime = range(0.4, 0.6), Speed = range(3, 6), SpreadAngle = Vector2.new(60, 60),
			EmissionDirection = Enum.NormalId.Top, Size = seq({ key(0, 1.4 * k), key(1, 0.4) }),
			Transparency = fade(0.4, 0.58), LightEmission = 0.78,
		})
	elseif element == "Abyssal" then
		emit(a, math.round(14 * k), {
			Texture = TEX.specs, Color = ColorSequence.new(rgb(170, 230, 255), rgb(40, 130, 255)),
			Lifetime = range(0.5, 0.8), Speed = range(10 * k, 16 * k), SpreadAngle = Vector2.new(70, 70),
			EmissionDirection = Enum.NormalId.Top, Acceleration = Vector3.new(0, -40, 0),
			Size = seq({ key(0, 0.4), key(1, 0.15) }), Transparency = seq({ key(0, 0), key(1, 0.8) }), LightEmission = 0.8,
		})
		emit(a, math.round(8 * k), {
			Texture = TEX.bubble, Color = ColorSequence.new(rgb(190, 240, 255)),
			Lifetime = range(0.8, 1.3), Speed = range(2, 5), SpreadAngle = Vector2.new(180, 180), Drag = 2,
			Acceleration = Vector3.new(0, 3, 0), Size = seq({ key(0, 0.3 * k), key(1, 0.7 * k) }),
			Transparency = seq({ key(0, 0.1), key(0.8, 0.2), key(1, 1) }), LightEmission = 0.4,
		})
	elseif element == "Sylvan" then
		emit(a, math.round(14 * k), {
			Texture = TEX.leaf, Color = ColorSequence.new(rgb(170, 245, 100), rgb(70, 170, 50)),
			Lifetime = range(0.9, 1.4), Speed = range(8 * k, 14 * k), SpreadAngle = Vector2.new(180, 180), Drag = 4,
			Acceleration = Vector3.new(0, -3, 0), RotSpeed = range(-300, 300),
			Size = seq({ key(0, 0.7 * k), key(1, 0.5 * k) }), Transparency = seq({ key(0, 0), key(0.8, 0), key(1, 1) }),
			LightEmission = 0.2,
		})
	elseif element == "Titanic" then
		emit(a, math.round(10 * k), {
			Texture = TEX.rocks, FlipbookLayout = Enum.ParticleFlipbookLayout.Grid2x2,
			FlipbookMode = Enum.ParticleFlipbookMode.Random, Color = ColorSequence.new(rgb(205, 175, 135)),
			Lifetime = range(0.6, 0.9), Speed = range(12 * k, 20 * k), SpreadAngle = Vector2.new(50, 50),
			EmissionDirection = Enum.NormalId.Top, Acceleration = Vector3.new(0, -60, 0), RotSpeed = range(-300, 300),
			Size = seq({ key(0, 0.7 * k), key(1, 0.5 * k) }), Transparency = seq({ key(0, 0), key(0.85, 0), key(1, 1) }),
			LightEmission = 0,
		})
		emit(a, math.round(5 * k), {
			Texture = TEX.dust, Color = ColorSequence.new(rgb(215, 185, 140)), Lifetime = range(0.8, 1.2),
			Speed = range(4, 8), SpreadAngle = Vector2.new(180, 20), Drag = 3,
			Size = seq({ key(0, 1.5 * k), key(1, 3.5 * k) }), Transparency = fade(0.4), LightEmission = 0,
		})
	elseif element == "Arcane" then
		emit(a, 1, {
			Texture = TEX.ritual, Color = ColorSequence.new(rgb(255, 130, 245)), Lifetime = range(0.6),
			Speed = range(0), RotSpeed = range(220), Size = seq({ key(0, 1.5 * k), key(1, 4.5 * k) }),
			Transparency = seq({ key(0, 0.1), key(1, 1) }), LightEmission = 1,
		})
		emit(a, math.round(8 * k), {
			Texture = TEX.hexagon, Color = ColorSequence.new(rgb(255, 170, 250), rgb(170, 80, 255)),
			Lifetime = range(0.5, 0.8), Speed = range(6, 12), SpreadAngle = Vector2.new(180, 180), Drag = 4,
			RotSpeed = range(-200, 200), Size = seq({ key(0, 0.6 * k), key(1, 0) }),
			Transparency = seq({ key(0, 0), key(1, 1) }), LightEmission = 1,
		})
	elseif element == "Void" then
		emit(a, math.round(18 * k), {
			Texture = TEX.sparkle, Color = ColorSequence.new(rgb(210, 160, 255), rgb(80, 20, 160)),
			Shape = Enum.ParticleEmitterShape.Sphere,
			ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward,
			ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface,
			Lifetime = range(0.35, 0.5), Speed = range(8 * k, 12 * k), Size = seq({ key(0, 0.4), key(1, 0.05) }),
			Transparency = seq({ key(0, 0.1), key(1, 0.5) }), LightEmission = 1,
		})
		emit(a, 1, {
			Texture = TEX.vortex, Color = ColorSequence.new(rgb(60, 15, 110)), Lifetime = range(0.7),
			Speed = range(0), RotSpeed = range(-400), Size = seq({ key(0, 4 * k), key(1, 0.5) }),
			Transparency = seq({ key(0, 0.2), key(1, 1) }), LightEmission = 0.2,
		})
	elseif element == "Astral" then
		emit(a, math.round(12 * k), {
			Texture = TEX.star, Color = ColorSequence.new(rgb(255, 250, 210), rgb(255, 200, 90)),
			Lifetime = range(0.6, 1), Speed = range(8 * k, 14 * k), SpreadAngle = Vector2.new(180, 180), Drag = 4,
			RotSpeed = range(-180, 180), Size = seq({ key(0, 0.9 * k), key(1, 0) }),
			Transparency = seq({ key(0, 0), key(1, 0.3) }), LightEmission = 1,
		})
		emit(a, math.round(20 * k), {
			Texture = TEX.specs, Color = ColorSequence.new(rgb(255, 235, 160)), Lifetime = range(0.8, 1.2),
			Speed = range(2, 6), SpreadAngle = Vector2.new(180, 180), Acceleration = Vector3.new(0, -4, 0),
			Size = seq({ key(0, 0.2), key(1, 0) }), Transparency = seq({ key(0, 0), key(1, 1) }), LightEmission = 1,
		})
	end
end

-- Ao conjurar (criatura variante): o elemento junta em volta dela.
function VariantFx.cast(model: Model?, height: number)
	local variant = model and model:GetAttribute("Variant") :: string?
	if not (model and variant) then
		return
	end
	local pos = model:GetPivot().Position + Vector3.yAxis * (height * 0.5)
	if near(pos) then
		local e = entries[model]
		if e then beat(e, os.clock(), true) end
	end
end

-- Ao acertar: a assinatura do elemento no alvo.
function VariantFx.impact(model: Model?, at: Vector3, scale: number)
	local variant = model and model:GetAttribute("Variant") :: string?
	if variant and near(at) then
		flourish(variant, at, math.clamp(scale, 0.4, 1.1))
	end
end

-- UI ---------------------------------------------------------------------------------------------
-- Retratos em ViewportFrame não mostram partículas nem Highlight: atrás do retrato entra um brilho
-- na cor do elemento, pulsando, com um brilho em estrela girando e faíscas piscando.
type UiAura = { Glow: ImageLabel, Star: ImageLabel, Sparks: { ImageLabel }, Phase: number }
local uiAuras: { [GuiObject]: UiAura } = {}

-- target = o ViewportFrame do retrato. O brilho entra como irmão atrás dele; as faíscas, na frente.
function VariantFx.uiAura(target: GuiObject, variant: string?)
	local host = target.Parent
	if not variant or uiAuras[target] or not host then
		return
	end
	local c = VariantFx.color(variant)
	local function layer(name: string, z: number): Frame
		local f = Instance.new("Frame")
		f.Name = name
		f.BackgroundTransparency = 1
		f.AnchorPoint = target.AnchorPoint
		f.Position = target.Position
		f.Size = target.Size
		f.ZIndex = z
		f.Parent = host
		target.Destroying:Connect(function()
			f:Destroy()
		end)
		return f
	end
	local back = layer("VariantAuraBack", math.max(target.ZIndex - 1, 0))
	local front = layer("VariantAuraFront", target.ZIndex + 1)
	local function image(parent: Frame, name: string, tex: string, size: number, alpha: number): ImageLabel
		local img = Instance.new("ImageLabel")
		img.Name = name
		img.BackgroundTransparency = 1
		img.AnchorPoint = Vector2.new(0.5, 0.5)
		img.Position = UDim2.fromScale(0.5, 0.5)
		img.Size = UDim2.fromScale(size, size)
		img.SizeConstraint = Enum.SizeConstraint.RelativeYY
		img.Image = tex
		img.ImageColor3 = c
		img.ImageTransparency = alpha
		img.ZIndex = parent.ZIndex
		img.Parent = parent
		return img
	end
	local glow = image(back, "Glow", TEX.glow, 1.1, 0.25)
	local star = image(back, "Star", TEX.sparkle, 1.2, 0.45)
	local sparks = {}
	for i = 1, 5 do
		local sp = image(front, "Spark", TEX.star, 0.1, 1)
		sp.ImageColor3 = c:Lerp(white, 0.5)
		sparks[i] = sp
	end
	uiAuras[target] = { Glow = glow, Star = star, Sparks = sparks, Phase = math.random() * 6 }
	target.Destroying:Connect(function()
		uiAuras[target] = nil
	end)
end

RunService.RenderStepped:Connect(function()
	if next(uiAuras) == nil then
		return
	end
	local t = os.clock()
	for parent, a in uiAuras do
		if not parent.Parent then
			uiAuras[parent] = nil
			continue
		end
		if not parent.Visible then
			continue
		end
		local w = 0.5 + 0.5 * math.sin(t * 2 + a.Phase)
		a.Glow.ImageTransparency = 0.15 + 0.3 * w
		a.Glow.Size = UDim2.fromScale(1 + 0.12 * w, 1 + 0.12 * w)
		a.Star.Rotation = (t * 18) % 360
		for i, sp in a.Sparks do
			-- Cada faísca pisca num ponto que muda a cada ciclo.
			local cycle = t * 0.7 + i * 0.37 + a.Phase
			local k = cycle % 1
			local n = math.floor(cycle)
			local ang = (n * 2.4 + i * 1.3) % (math.pi * 2)
			local rad = 0.28 + ((n * 7 + i * 3) % 5) * 0.04
			sp.Position = UDim2.fromScale(0.5 + math.cos(ang) * rad, 0.5 + math.sin(ang) * rad)
			local pop = math.sin(k * math.pi)
			sp.ImageTransparency = 1 - pop
			sp.Size = UDim2.fromScale(0.04 + 0.1 * pop, 0.04 + 0.1 * pop)
			sp.Rotation = k * 90
		end
	end
end)

-- Borda de carta de variante: um brilho branco dá a volta devagar (UIGradient no UIStroke).
local shimmers: { [UIGradient]: number } = {}
function VariantFx.uiShimmer(stroke: UIStroke)
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, white:Lerp(stroke.Color, 1)),
		ColorSequenceKeypoint.new(0.42, stroke.Color),
		ColorSequenceKeypoint.new(0.5, white),
		ColorSequenceKeypoint.new(0.58, stroke.Color),
		ColorSequenceKeypoint.new(1, stroke.Color),
	})
	g.Parent = stroke
	shimmers[g] = math.random() * 360
end

RunService.RenderStepped:Connect(function(dt)
	for g, rot in shimmers do
		if not g.Parent then
			shimmers[g] = nil
			continue
		end
		rot = (rot + dt * 120) % 360
		shimmers[g] = rot
		g.Rotation = rot
	end
end)

return VariantFx
