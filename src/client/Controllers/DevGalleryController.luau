--!strict
-- Galeria dos Runans: ferramenta de teste do dono, SÓ no Studio (RunService:IsStudio()). No jogo publicado
-- nada disto é criado. Tudo é local deste cliente (não replica, não toca servidor nem save).
--
-- Um portal na praça da cidade leva a uma plataforma no céu com todos os modelos de
-- ReplicatedStorage.Assets.RiggedCreatures: uma coluna por linha evolutiva (Filhote na frente, Jovem e
-- Adulto atrás), já na escala do estágio. Todos rodam o Lib/CreaturePose no mesmo ciclo, para comparar:
-- anda em círculo -> parado -> golpe -> defesa -> parado. Um portal na plataforma traz de volta.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Locale = require(Shared.Locale)
local Theme = require(script.Parent.Parent.UI.Theme)
local Build = require(script.Parent.Parent.UI.Build)
local Audio = require(script.Parent.Parent.Lib.Audio)
local Pose = require(script.Parent.Parent.Lib.CreaturePose)

local DevGalleryController = {}

local localPlayer = Players.LocalPlayer

-- Portal da cidade: na praça, ao lado do spawn, virado para ele (o chão é medido por raio na hora).
local CITY_SPOT = Vector3.new(-31, 0, -3000)
local CITY_FACE = Vector3.new(0, 0, -2966)
-- Plataforma da galeria: longe de tudo, no céu.
local ORIGIN = Vector3.new(4000, 1500, 4000)
local COLUMN = 22 -- espaço entre linhas evolutivas
local ROW = 24 -- espaço entre estágios
local RADIUS = 3.6 -- raio do passeio em círculo
local CYCLE = 14 -- s: anda 0-5, parado 5-8, golpe 8-10, defesa 10-12, parado 12-14
local ORDER = { "Mossy", "Shroom", "Bark", "Bloomback", "Grumble", "Sylvar", "Void", "Chime", "Dewy", "Wick", "Loom", "Eclipse", "Runebark" }
local STAGE_OF = { Jovem = 2, Adulto = 3 }

local STONE = Color3.fromRGB(74, 70, 86)
local STONE_DARK = Color3.fromRGB(52, 48, 62)
local GLOW = Color3.fromRGB(150, 120, 255)

type Portal = { Model: Model, Veil: BasePart, Light: PointLight, Motes: ParticleEmitter, Center: Vector3, Exit: CFrame }
type Runan = {
	Model: Model, Pose: Pose.State, Pad: Vector3, Speed: number, Angle: number, Yaw: number,
	Phase: number, Boss: boolean, Cast: number, State: string, Label: TextLabel, Pos: Vector3,
}

local portals: { Portal } = {}
local runans: { Runan } = {}
local localized: { [TextLabel]: string } = {}
local curtain: Frame
local busy = false

local function part(props: { [string]: any }): Part
	local p = Build.new("Part", props)
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	return p
end

local function text(parent: Instance, key: string?, raw: string?, props: { [string]: any }): TextLabel
	props.Parent = parent
	props.Text = if key then Locale.t(key) else raw or ""
	local label = Build.text(props)
	if key then
		localized[label] = key
	end
	return label
end

-- Placa flutuante (BillboardGui) com título e subtítulo.
local function sign(adornee: BasePart, offset: number, title: string?, sub: string?, rawTitle: string?): (TextLabel, TextLabel)
	local gui = Build.new("BillboardGui", {
		Size = UDim2.fromOffset(260, 64), StudsOffsetWorldSpace = Vector3.new(0, offset, 0),
		MaxDistance = 140, LightInfluence = 0, AlwaysOnTop = false, Adornee = adornee, Parent = adornee,
	})
	local a = text(gui, title, rawTitle, {
		Size = UDim2.fromScale(1, .58), TextStrokeTransparency = .35, MaxTextSize = 30,
	})
	local b = text(gui, sub, nil, {
		Position = UDim2.fromScale(0, .58), Size = UDim2.fromScale(1, .42), Font = Theme.FontBody,
		TextColor3 = Theme.TextDim, TextStrokeTransparency = .5, MaxTextSize = 18,
	})
	return a, b
end

-- Arco de pedra com véu de luz. `at` = centro da base no chão, olhando para onde o jogador sai.
local function portal(at: CFrame, title: string, sub: string, exit: CFrame): Portal
	local model = Instance.new("Model")
	model.Name = "DevGalleryPortal"
	local function piece(name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material): Part
		return part({ Name = name, Size = size, CFrame = at * offset, Color = color, Material = material,
			CanCollide = name ~= "Veil", CanQuery = false, CastShadow = name ~= "Veil", Parent = model })
	end
	piece("Base", Vector3.new(.6, 10, 10), CFrame.new(0, .3, 0) * CFrame.Angles(0, 0, math.rad(90)), STONE_DARK, Enum.Material.Slate).Shape = Enum.PartType.Cylinder
	piece("PillarL", Vector3.new(1.4, 8.6, 1.4), CFrame.new(-3.6, 4.9, 0), STONE, Enum.Material.Slate)
	piece("PillarR", Vector3.new(1.4, 8.6, 1.4), CFrame.new(3.6, 4.9, 0), STONE, Enum.Material.Slate)
	piece("Lintel", Vector3.new(9.4, 1.3, 1.8), CFrame.new(0, 9.6, 0), STONE_DARK, Enum.Material.Slate)
	local cap = piece("Gem", Vector3.new(1.1, 1.1, 1.1), CFrame.new(0, 10.8, 0) * CFrame.Angles(0, math.rad(45), math.rad(45)), GLOW, Enum.Material.Neon)
	cap.CanCollide = false
	local veil = piece("Veil", Vector3.new(5.8, 8, .15), CFrame.new(0, 4.9, 0), GLOW, Enum.Material.Neon)
	veil.Transparency = .45
	local light = Build.new("PointLight", { Color = GLOW, Range = 16, Brightness = 1.4, Shadows = false, Parent = veil })
	local motes = Build.new("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/sparkles_main.dds", Color = ColorSequence.new(GLOW, Color3.new(1, 1, 1)),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, .35), NumberSequenceKeypoint.new(1, 0) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, .2), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(1, 1.8), Rate = 10, Speed = NumberRange.new(.6, 1.6),
		SpreadAngle = Vector2.new(180, 180), LightEmission = 1, Parent = veil,
	})
	sign(cap, 2.2, title, sub)
	model.Parent = workspace
	local p = { Model = model, Veil = veil, Light = light, Motes = motes, Center = (at * CFrame.new(0, 4.9, 0)).Position, Exit = exit }
	table.insert(portals, p)
	return p
end

local function ground(at: Vector3): Vector3?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { localPlayer.Character :: Instance }
	local hit = workspace:Raycast(at + Vector3.new(0, 200, 0), Vector3.new(0, -400, 0), params)
	return hit and hit.Position
end

-- Tela cobre, o jogador troca de lugar, tela abre.
local function warp(to: CFrame)
	if busy then
		return
	end
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not character or not root then
		return
	end
	busy = true
	Audio.play("Sparkle")
	local cover = TweenService:Create(curtain, TweenInfo.new(.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 0 })
	curtain.Visible = true
	cover:Play()
	cover.Completed:Wait()
	character:PivotTo(to)
	root.AssemblyLinearVelocity = Vector3.zero
	task.wait(.18)
	Audio.play("EggShimmer")
	TweenService:Create(curtain, TweenInfo.new(.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { BackgroundTransparency = 1 }):Play()
	task.delay(.5, function()
		curtain.Visible = false
		busy = false
	end)
end

local function stageScale(stage: number): number
	local def = Config.Evolution.Stages[stage]
	return if def then def.Scale else 1
end

local function build()
	local folder = ReplicatedStorage:WaitForChild("Assets"):WaitForChild("RiggedCreatures")
	-- Linhas evolutivas presentes (ordem fixa, extras no fim).
	local lines: { [string]: { [number]: Model } } = {}
	local order = table.clone(ORDER)
	for _, model in folder:GetChildren() do
		if not model:IsA("Model") then
			continue
		end
		local base, suffix = model.Name:match("^(.-)_(%a+)$")
		local line = base or model.Name
		local stage = if suffix then STAGE_OF[suffix] or 1 else 1
		if not lines[line] then
			lines[line] = {}
			if not table.find(order, line) then
				table.insert(order, line)
			end
		end
		lines[line][stage] = model
	end
	local columns = {}
	for _, line in order do
		if lines[line] then
			table.insert(columns, line)
		end
	end

	local zone = Instance.new("Folder")
	zone.Name = "DevGallery"
	local width = #columns * COLUMN + 24
	local center = ORIGIN + Vector3.new((#columns - 1) * COLUMN / 2, 0, -ROW)
	part({ Name = "Floor", Size = Vector3.new(width, 4, ROW * 2 + 76), CFrame = CFrame.new(center + Vector3.new(0, -2, 12)),
		Color = Color3.fromRGB(58, 62, 80), Material = Enum.Material.Slate, Parent = zone })
	part({ Name = "Trim", Size = Vector3.new(width + 2, 1, ROW * 2 + 78), CFrame = CFrame.new(center + Vector3.new(0, -3.6, 12)),
		Color = GLOW, Material = Enum.Material.Neon, CanCollide = false, Parent = zone })

	for c, line in columns do
		local x = ORIGIN.X + (c - 1) * COLUMN
		-- Placa da linha, no chão à frente da coluna.
		local head = part({ Name = "Head_" .. line, Size = Vector3.new(4, .4, 1.6), CFrame = CFrame.new(x, ORIGIN.Y + .2, ORIGIN.Z + 9),
			Color = STONE_DARK, Material = Enum.Material.Slate, Parent = zone })
		local display = if line == "Runebark" then "Thorg" else line
		sign(head, 2.4, nil, if line == "Runebark" then "gallery.boss" else nil, display)
		for stage = 1, 3 do
			local source = lines[line][stage]
			if not source then
				continue
			end
			local pad = Vector3.new(x, ORIGIN.Y, ORIGIN.Z - (stage - 1) * ROW)
			local disc = part({ Name = "Pad", Size = Vector3.new(.3, RADIUS * 2 + 6, RADIUS * 2 + 6),
				CFrame = CFrame.new(pad + Vector3.new(0, .05, 0)) * CFrame.Angles(0, 0, math.rad(90)),
				Color = Color3.fromRGB(84, 88, 112), Material = Enum.Material.Slate, Shape = Enum.PartType.Cylinder, Parent = zone })
			disc.CanCollide = false
			local model = source:Clone()
			model:SetAttribute("Species", line)
			model:SetAttribute("PoseKey", source.Name)
			model:SetAttribute("Stage", stage)
			if line ~= "Runebark" then
				model:ScaleTo(stageScale(stage))
			end
			local height = model:GetExtentsSize().Y
			model:PivotTo(CFrame.new(pad) * CFrame.Angles(0, math.pi, 0))
			model.Parent = zone
			local body = model.PrimaryPart :: BasePart
			local gui = Build.new("BillboardGui", {
				Size = UDim2.fromOffset(200, 46), StudsOffsetWorldSpace = Vector3.new(0, height * .5 + 1.6, 0),
				MaxDistance = 40, LightInfluence = 0, Adornee = body, Parent = body,
			})
			local stageKey = "gallery.stage." .. stage
			text(gui, nil, `{Locale.t(stageKey)} · {source.Name}`, { Size = UDim2.fromScale(1, .58), MaxTextSize = 20, TextStrokeTransparency = .35 })
			local state = text(gui, nil, "", {
				Position = UDim2.fromScale(0, .58), Size = UDim2.fromScale(1, .42), Font = Theme.FontBody,
				TextColor3 = Theme.TextDim, MaxTextSize = 15,
			})
			table.insert(runans, {
				Model = model, Pose = Pose.new(model), Pad = pad, Speed = math.clamp(height * 1.5, 4, 9),
				Angle = 0, Yaw = math.pi, Phase = c * .37 + stage, Boss = line == "Runebark", Cast = 0,
				State = "", Label = state, Pos = pad,
			})
		end
	end

	-- Título e dica sobre a chegada.
	local board = part({ Name = "Board", Size = Vector3.new(1, 1, 1), CFrame = CFrame.new(center.X, ORIGIN.Y + 22, ORIGIN.Z - ROW * 2 - 14),
		Transparency = 1, CanCollide = false, CanQuery = false, Parent = zone })
	local boardGui = Build.new("BillboardGui", {
		Size = UDim2.fromOffset(520, 90), LightInfluence = 0, MaxDistance = 400, Adornee = board, Parent = board,
	})
	text(boardGui, "gallery.title", nil, { Size = UDim2.fromScale(1, .62), MaxTextSize = 48, TextStrokeTransparency = .3 })
	text(boardGui, "gallery.hint", nil, {
		Position = UDim2.fromScale(0, .62), Size = UDim2.fromScale(1, .38), Font = Theme.FontBody, TextColor3 = Theme.TextDim, MaxTextSize = 20,
	})
	zone.Parent = workspace

	-- Portais: cidade <-> galeria. Sai-se de frente para o lado de cá do arco.
	local arrival = CFrame.lookAt(Vector3.new(center.X, ORIGIN.Y + 3, ORIGIN.Z + 16), Vector3.new(center.X, ORIGIN.Y + 3, ORIGIN.Z))
	local cityGround = ground(CITY_SPOT) or CITY_SPOT
	local cityAt = CFrame.lookAt(cityGround, Vector3.new(CITY_FACE.X, cityGround.Y, CITY_FACE.Z))
	local cityExit = cityAt * CFrame.new(0, 3, -6)
	portal(cityAt, "gallery.portal", "gallery.portalSub", arrival)
	local backAt = CFrame.lookAt(Vector3.new(center.X, ORIGIN.Y, ORIGIN.Z + 40), Vector3.new(center.X, ORIGIN.Y, ORIGIN.Z))
	portal(backAt, "gallery.back", "gallery.portalSub", cityExit)
end

-- Ciclo comum: (estado, golpe 0..1, defesa 0..1).
local function cycle(t: number): (string, number, number)
	local c = t % CYCLE
	if c < 5 then
		return "walk", 0, 0
	elseif c < 8 or c >= 12 then
		return "idle", 0, 0
	elseif c < 10 then
		local hit = math.max(0, 1 - math.abs(c - 8.6) * 3.2) + math.max(0, 1 - math.abs(c - 9.5) * 3.2)
		return "attack", math.min(1, hit), 0
	end
	return "brace", 0, 1
end

local function step(dt: number)
	local t = os.clock()
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	-- Portais: véu respira, brilha mais perto; entrar no véu viaja.
	for _, p in portals do
		local near = if root then (root.Position - p.Center).Magnitude else 999
		local close = math.clamp(1 - (near - 4) / 20, 0, 1)
		local pulse = .5 + .5 * math.sin(t * 2.4)
		p.Veil.Transparency = .55 - .2 * close - .08 * pulse
		p.Light.Brightness = 1 + 1.6 * close + .4 * pulse
		p.Motes.Rate = 8 + 30 * close
		if root and not busy then
			local flat = p.Veil.CFrame:PointToObjectSpace(root.Position)
			if math.abs(flat.X) < 2.6 and math.abs(flat.Y) < 5 and math.abs(flat.Z) < 1.6 then
				task.spawn(warp, p.Exit)
			end
		end
	end
	-- Bichos: só anima com o jogador por perto da galeria.
	if not root or (root.Position - ORIGIN).Magnitude > 450 then
		return
	end
	local state, attack, brace = cycle(t)
	for _, r in runans do
		local s = r.Pose
		local before = r.Pos
		local target = math.pi -- de frente para quem chega
		if state == "walk" then
			r.Angle += r.Speed / RADIUS * dt
			local dir = Vector3.new(-math.sin(r.Angle), 0, math.cos(r.Angle))
			r.Pos = r.Pad + Vector3.new(math.cos(r.Angle), 0, math.sin(r.Angle)) * RADIUS
			target = math.atan2(-dir.X, -dir.Z)
		end
		local diff = (target - r.Yaw + math.pi) % (2 * math.pi) - math.pi
		r.Yaw += diff * (1 - math.exp(-dt * 7))
		local guard = brace
		if r.Boss then
			-- Chefe: golpes de verdade (Crush e Quake) em vez do soco genérico.
			if state == "attack" and r.Cast == 0 then
				r.Cast = 1
				s.Cast, s.Contact, s.Duration = "Crush", t + .9, .9
			elseif state == "brace" and r.Cast == 1 then
				r.Cast = 2
				s.Cast, s.Contact, s.Duration = "Quake", t + 1.1, 1.1
			elseif state == "idle" or state == "walk" then
				r.Cast = 0
				s.Cast = ""
			end
			guard = if s.Cast ~= "" and s.Contact > t then 1 else 0
		end
		Pose.advance(s, ((r.Pos - before) * Vector3.new(1, 0, 1)).Magnitude, dt)
		local dy, pitch, bank, turn = Pose.sample(s, t, if r.Boss then 0 else attack, guard, r.Phase)
		r.Model:PivotTo(CFrame.new(r.Pos) * CFrame.Angles(0, r.Yaw, 0) * CFrame.new(0, dy, 0) * CFrame.Angles(pitch, turn, bank))
		if r.State ~= state then
			r.State = state
			r.Label.Text = Locale.t("gallery.state." .. state)
		end
	end
end

function DevGalleryController.Init()
	if not RunService:IsStudio() then
		return
	end
	local gui = Build.new("ScreenGui", {
		Name = "DevGalleryWarp", ResetOnSpawn = false, DisplayOrder = 9999, IgnoreGuiInset = true,
		Parent = localPlayer:WaitForChild("PlayerGui"),
	})
	curtain = Build.new("Frame", {
		Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(28, 18, 52), BackgroundTransparency = 1,
		BorderSizePixel = 0, Visible = false, Parent = gui,
	})
end

function DevGalleryController.Start()
	if not RunService:IsStudio() then
		return
	end
	task.spawn(function()
		local ok, err = pcall(build)
		if not ok then
			warn("[DevGallery] falhou ao montar:", err)
			return
		end
		RunService.PreRender:Connect(step)
		Locale.Changed:Connect(function()
			for label, key in localized do
				if label.Parent then
					label.Text = Locale.t(key)
				end
			end
			for _, r in runans do
				r.State = ""
			end
		end)
	end)
end

return DevGalleryController
