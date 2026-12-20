--!strict
-- Ovo inicial (GDD §3 e §17), só visual: o servidor (EggService) sorteia e concede.
--  * Quem ainda não chocou vê o SEU ovo reservado no altar do Jardim dos Ovos, com círculo mágico,
--    brilho e o prompt "Chocar".
--  * Ao chocar, roda a cena: câmera de cinema, faixas pretas, o ovo treme cada vez mais, racha,
--    vaza luz da cor da raridade (a aura revela a raridade antes da criatura), sobe e explode;
--    a criatura aparece com a aura da raridade e o cartão com nome, raridade e estrela.
--  * Outros jogadores veem só a explosão e a luz no altar.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Locale = require(Shared.Locale)
local Net = require(Shared.Net)
local Trove = require(Shared.Util.Trove)
local CreatureVisual = require(Shared.CreatureVisual)
local Theme = require(script.Parent.Parent.UI.Theme)
local Build = require(script.Parent.Parent.UI.Build)
local Audio = require(script.Parent.Parent.Lib.Audio)
local Juice = require(script.Parent.Parent.Lib.Juice)
local Commands = require(script.Parent.Parent.Lib.Commands)
local StateController = require(script.Parent.StateController)
local MusicController = require(script.Parent.MusicController)
local HudController = require(script.Parent.HudController)

local EggController = {}

local localPlayer = Players.LocalPlayer
local camera = workspace.CurrentCamera
local rng = Random.new()

local SHELL_COLORS = { Color3.fromRGB(250, 244, 236), Color3.fromRGB(250, 244, 236), Color3.fromRGB(110, 215, 205), Color3.fromRGB(165, 110, 230) }
-- Quantos raios de luz vazam das rachaduras, por raridade (mais raro = mais luz).
local RAYS = { Common = 4, Uncommon = 5, Rare = 7, Epic = 9, Legendary = 12, Secret = 12 }

type Idle = { Trove: any, Egg: Model, Shell: BasePart, Prompt: ProximityPrompt, Base: CFrame, Circle: BasePart }
local idle: Idle? = nil
local playing = false
local waitingSince = 0

local function rarityColor(rarity: string): Color3
	local def = Config.Rarities[rarity]
	return if def then def.Color else Color3.new(1, 1, 1)
end

-- Altar e topo dele (onde o ovo apoia). Mede pelo raio no próprio altar: nada enterrado nem flutuando.
local function altarTop(): (Model?, Vector3?)
	local world = workspace:FindFirstChild("World")
	local hub = world and world:FindFirstChild("Hub")
	local shrine = hub and hub:FindFirstChild("Shrine")
	local altar = shrine and shrine:FindFirstChild("Altar")
	if not altar or not altar:IsA("Model") then
		return nil, nil
	end
	local pivot = altar:GetPivot().Position
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { altar }
	local hit = workspace:Raycast(pivot + Vector3.new(0, 30, 0), Vector3.new(0, -40, 0), params)
	return altar, if hit then hit.Position else nil
end

local function groundBelow(position: Vector3, ignore: { Instance }): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(position + Vector3.new(0, 4, 0), Vector3.new(0, -30, 0), params)
	return if hit then hit.Position else position
end

-- Disco fino com decal POLYGON virado para cima (círculo mágico, anéis).
local function flatDecal(texture: string, center: Vector3, size: number, color: Color3, transparency: number): BasePart
	local disc = Instance.new("Part")
	disc.Name = "EggCircle"
	disc.Anchored = true
	disc.CanCollide = false
	disc.CanQuery = false
	disc.CanTouch = false
	disc.CastShadow = false
	disc.Transparency = 1
	disc.Size = Vector3.new(size, 0.05, size)
	disc.CFrame = CFrame.new(center + Vector3.new(0, 0.04, 0))
	local decal = Instance.new("Decal")
	decal.Texture = texture
	decal.Face = Enum.NormalId.Top
	decal.Color3 = color
	decal.Transparency = transparency
	decal.Parent = disc
	disc.Parent = Juice.folder()
	return disc
end

local function decalOf(part: BasePart): Decal
	return part:FindFirstChildOfClass("Decal") :: Decal
end

local function setPromptVisible(on: boolean)
	if idle then
		idle.Prompt.Enabled = on
	end
end

local place: any = nil -- pedestal esperando o ovo da bolsa (Trove)

local function clearPlace()
	if place then
		place:clean()
		place = nil
	end
end

local function clearIdle()
	clearPlace()
	if idle then
		idle.Trove:clean()
		idle = nil
	end
end

-- Ovo reservado no altar (só o dono vê o dele).
local function showIdle()
	if idle or playing then
		return
	end
	local template = ReplicatedStorage:FindFirstChild("Assets") and ReplicatedStorage.Assets:FindFirstChild("StarterEgg")
	local altar, top = altarTop()
	if not template or not altar or not top then
		return
	end
	local trove = Trove.new()
	local egg = (template :: Model):Clone()
	local shellPart = egg.PrimaryPart :: BasePart
	-- Pivô na base do ovo: assim ele apoia no altar e as balançadas giram em torno do pé.
	shellPart.PivotOffset = CFrame.new(0, -shellPart.Size.Y / 2, 0)
	local base = CFrame.new(top) * CFrame.Angles(0, math.rad(20), 0)
	egg:PivotTo(base)
	-- Confere pela caixa real: a base do ovo encosta no topo do altar (nada enterrado nem flutuando).
	local box, size = egg:GetBoundingBox()
	base += Vector3.new(0, top.Y - (box.Position.Y - size.Y / 2), 0)
	egg:PivotTo(base)
	egg.Parent = workspace
	trove:add(egg)
	local shell = egg.PrimaryPart :: BasePart

	-- Brilho suave e faíscas: chama a atenção de longe.
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(170, 230, 255)
	light.Range = 12
	light.Brightness = 1.2
	light.Parent = shell
	local glint = Instance.new("ParticleEmitter")
	glint.Texture = Juice.PFX.sparkle
	glint.Color = ColorSequence.new(Color3.fromRGB(190, 240, 255))
	glint.LightEmission = 1
	glint.Rate = 3
	glint.Lifetime = NumberRange.new(0.8, 1.3)
	glint.Speed = NumberRange.new(0.5, 1.5)
	glint.SpreadAngle = Vector2.new(180, 180)
	glint.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.4, 0.5), NumberSequenceKeypoint.new(1, 0) })
	glint.Parent = shell

	-- Círculo mágico no chão do jardim, girando devagar.
	-- Altura do piso: o disco de runas do santuário (sem CanQuery, o raio não o vê) ou o piso do jardim.
	local ground = groundBelow((altar :: Model):GetPivot().Position + Vector3.new(6.5, 0, 0), { altar, egg, localPlayer.Character :: Instance })
	local floorY = ground.Y
	for _, part in ((altar :: Model).Parent :: Instance):GetChildren() do
		if part:IsA("BasePart") and part.Name:match("^Rune") then
			local cf, size = part.CFrame, part.Size
			local halfY = (math.abs(cf.RightVector.Y) * size.X + math.abs(cf.UpVector.Y) * size.Y + math.abs(cf.LookVector.Y) * size.Z) / 2
			floorY = math.max(floorY, part.Position.Y + halfY)
		end
	end
	local circle = flatDecal(Juice.PFX.ritual, Vector3.new(top.X, floorY, top.Z), 13.5, Color3.fromRGB(150, 225, 255), 0.35)
	trove:add(circle)

	-- Etiqueta "SEU OVO" acima do ovo.
	local tag = Instance.new("BillboardGui")
	tag.Size = UDim2.fromOffset(160, 40)
	tag.StudsOffsetWorldSpace = Vector3.new(0, shell.Size.Y * 0.5 + 1.6, 0)
	tag.LightInfluence = 0
	tag.MaxDistance = 90
	tag.Adornee = shell
	local label = Build.text({
		Size = UDim2.fromScale(1, 1),
		Text = Locale.t("egg.yours"),
		TextColor3 = Theme.Gold,
		TextStrokeTransparency = 0.2,
		MaxTextSize = 30,
		Parent = tag,
	})
	label.TextStrokeColor3 = Color3.fromRGB(60, 40, 10)
	tag.Parent = shell

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = Locale.t("egg.prompt")
	prompt.ObjectText = Locale.t("egg.object")
	prompt.HoldDuration = Config.Eggs.HoldTime
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt:SetAttribute("Kind", "Egg")
	prompt.Parent = shell

	-- Carga (segurar E): o ovo treme cada vez mais, brilha, sobe um pouco e estala; soltar antes
	-- o acalma e mostra a dica. charge vai de 0 a 1 e é lido pela animação do ovo lá embaixo.
	local charge = 0
	local holding = false
	local holdStart = 0
	local nextTick = 0
	local lastHint = 0
	local function hint()
		if os.clock() - lastHint < 1.2 then
			return
		end
		lastHint = os.clock()
		Juice.worldText(shell.Position + Vector3.new(0, shell.Size.Y * 0.5 + 0.6, 0), Locale.t("egg.hold"), Theme.Gold, 34)
	end
	trove:add(prompt.PromptButtonHoldBegan:Connect(function()
		if playing then
			return
		end
		holding = true
		holdStart = os.clock()
		nextTick = 0
		Audio.play("EggShimmer", { volume = 0.35, pitch = 1.2 })
		Juice.burst(shell.Position, Color3.fromRGB(170, 230, 255), 8, "spark", 0.7)
	end))
	trove:add(prompt.PromptButtonHoldEnded:Connect(function()
		if not holding then
			return
		end
		holding = false
		if playing or prompt.Enabled == false then
			return -- completou: o Triggered cuida
		end
		-- Soltou antes: o ovo assenta, com um "puf" e a dica.
		Audio.play("UiHover", { pitch = 0.8, volume = 0.5 })
		Juice.burst(shell.Position - Vector3.new(0, shell.Size.Y * 0.3, 0), Color3.fromRGB(200, 220, 240), 6, "dust", 0.6)
		hint()
	end))
	trove:add(prompt.Triggered:Connect(function()
		holding = false
		if playing then
			return
		end
		-- Completou: estouro de luz na hora, antes da resposta do servidor abrir a cena.
		charge = 1
		Juice.burst(shell.Position, Color3.fromRGB(190, 240, 255), 26, "star", 1.2)
		Juice.shockwave(Vector3.new(shell.Position.X, circle.Position.Y + 0.1, shell.Position.Z), Color3.fromRGB(150, 225, 255), 9)
		Juice.flash(Color3.fromRGB(200, 240, 255), 0.18)
		Audio.play("EggCrack", { volume = 1, pitch = 1.1 })
		prompt.Enabled = false
		waitingSince = os.clock()
		Audio.play("UiClick")
		Commands.hatchEgg()
		-- Sem resposta (longe demais, por exemplo): o prompt volta.
		task.delay(3, function()
			if not playing and idle and os.clock() - waitingSince >= 2.9 then
				setPromptVisible(true)
			end
		end)
	end))

	-- Respira e dá uma balançadinha de vez em quando ("tem alguém aí dentro").
	local t0 = os.clock()
	trove:add(RunService.RenderStepped:Connect(function()
		if playing then
			return
		end
		local t = os.clock() - t0
		-- Carga: sobe enquanto segura; cai rápido ao soltar.
		local target = if holding then math.clamp((os.clock() - holdStart) / Config.Eggs.HoldTime, 0, 1) else 0
		charge = if holding then target else math.max(0, charge - 0.08)
		if holding and os.clock() >= nextTick then
			-- Estalos cada vez mais rápidos e agudos.
			nextTick = os.clock() + 0.42 - charge * 0.3
			Audio.playAt("EggCrack", shell.Position, { volume = 0.25 + charge * 0.5, pitch = 0.9 + charge * 0.6 })
			Juice.burst(shell.Position + Vector3.new(0, shell.Size.Y * 0.2, 0), Color3.fromRGB(170, 230, 255):Lerp(Color3.new(1, 1, 1), charge), 3 + math.floor(charge * 6), "spark", 0.5 + charge * 0.5)
		end
		local cycle = t % 4.5
		local wobble = if cycle < 0.6 then math.sin(cycle / 0.6 * math.pi * 3) * (1 - cycle / 0.6) * 0.12 else 0
		local shake = charge * charge
		wobble += math.sin(t * (18 + charge * 22)) * 0.16 * shake
		local tilt = math.cos(t * (15 + charge * 20)) * 0.1 * shake
		egg:PivotTo(base * CFrame.new(0, charge * 0.35, 0) * CFrame.Angles(0, t * 0.25, 0) * CFrame.Angles(tilt, 0, wobble))
		light.Brightness = 1.1 + math.sin(t * 2) * 0.3 + charge * 2.5
		light.Range = 12 + charge * 8
		glint.Rate = 3 + charge * 40
		circle.CFrame = CFrame.new(circle.Position) * CFrame.Angles(0, t * 0.15, 0)
		label.Rotation = math.sin(t * 2.2) * 3
	end))

	idle = { Trove = trove, Egg = egg, Shell = shell, Prompt = prompt, Base = base, Circle = circle }
end

-- Ovo na bolsa: o pedestal brilha e pede "Colocar ovo". Ao colocar, o ovo sai da bolsa, voa em arco
-- até o altar e aí vira o ovo de chocar (showIdle). Só cliente: o servidor só vê o pedido de chocar.
local function showPlace()
	if place or idle or playing then
		return
	end
	local altar, top = altarTop()
	if not altar or not top then
		return
	end
	local trove = Trove.new()
	place = trove
	local anchor = Instance.new("Part")
	anchor.Name = "EggPedestal"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(2, 2, 2)
	anchor.CFrame = CFrame.new(top + Vector3.new(0, 1, 0))
	anchor.Parent = Juice.folder()
	trove:add(anchor)
	-- Coluna de luz convidando: anel no topo do altar + brilhos subindo.
	local ring = flatDecal(Juice.PFX.ritual, top, 4.2, Color3.fromRGB(150, 225, 255), 0.25)
	trove:add(ring)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(170, 230, 255)
	light.Range = 10
	light.Brightness = 1.5
	light.Parent = anchor
	local motes = Instance.new("ParticleEmitter")
	motes.Texture = Juice.PFX.sparkle
	motes.Color = ColorSequence.new(Color3.fromRGB(190, 240, 255))
	motes.LightEmission = 1
	motes.Rate = 8
	motes.Lifetime = NumberRange.new(1, 1.6)
	motes.Speed = NumberRange.new(1.5, 3)
	motes.EmissionDirection = Enum.NormalId.Top
	motes.SpreadAngle = Vector2.new(15, 15)
	motes.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 0) })
	motes.Parent = anchor
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = Locale.t("egg.place")
	prompt.ObjectText = Locale.t("egg.pedestal")
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt:SetAttribute("Kind", "Egg")
	prompt.Parent = anchor
	local t0 = os.clock()
	trove:add(RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		ring.CFrame = CFrame.new(ring.Position) * CFrame.Angles(0, t * 0.6, 0)
		light.Brightness = 1.3 + math.sin(t * 3) * 0.4
	end))
	trove:add(prompt.Triggered:Connect(function()
		prompt.Enabled = false
		local template = ReplicatedStorage:FindFirstChild("Assets") and ReplicatedStorage.Assets:FindFirstChild("StarterEgg")
		local character = localPlayer.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		HudController.eggPlaced = true
		HudController.refreshEggBag()
		Audio.play("EggShimmer", { volume = 0.5, pitch = 1.3 })
		if not template or not root then
			clearPlace()
			showIdle()
			return
		end
		-- Voo: da mão do jogador até o topo do altar, em arco, girando; pousa com poeira e anel.
		local flier = (template :: Model):Clone()
		flier.Parent = Juice.folder()
		local from = root.Position + Vector3.new(0, 1.5, 0)
		local _, size = flier:GetBoundingBox()
		local to = top + Vector3.new(0, size.Y / 2, 0)
		local start = os.clock()
		local duration = 0.75
		local conn: RBXScriptConnection
		conn = RunService.RenderStepped:Connect(function()
			local a = math.clamp((os.clock() - start) / duration, 0, 1)
			local e = 1 - (1 - a) ^ 2
			local p = from:Lerp(to, e) + Vector3.new(0, math.sin(math.pi * a) * 5, 0)
			flier:PivotTo(CFrame.new(p) * CFrame.Angles(0, a * math.pi * 3, math.sin(a * math.pi) * 0.4))
			if a >= 1 then
				conn:Disconnect()
				flier:Destroy()
				Juice.burst(top, Color3.fromRGB(190, 240, 255), 16, "star", 1)
				Juice.shockwave(top, Color3.fromRGB(150, 225, 255), 6)
				Audio.play("EggCrack", { volume = 0.5, pitch = 1.4 })
				clearPlace()
				showIdle()
			end
		end)
		trove:add(conn)
	end))
end

-- Esconde HUD e controles; devolve uma função que restaura tudo.
local function enterCinema(): () -> ()
	local hidden: { ScreenGui } = {}
	local gui = localPlayer:WaitForChild("PlayerGui")
	for _, screen in gui:GetChildren() do
		if screen:IsA("ScreenGui") and screen.Enabled and screen.Name ~= "EggCinema" and screen.Name ~= "JuiceOverlay" then
			screen.Enabled = false
			table.insert(hidden, screen)
		end
	end
	-- Guarda o estado de cada parte da CoreGui para devolver igual.
	local core: { [Enum.CoreGuiType]: boolean } = {}
	for _, kind in Enum.CoreGuiType:GetEnumItems() do
		if kind ~= Enum.CoreGuiType.All then
			core[kind] = StarterGui:GetCoreGuiEnabled(kind)
		end
	end
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, false)
	end)
	-- Personagem parado durante a cena (o cliente é dono do próprio boneco, então ancorar basta).
	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if humanoid then
		humanoid:Move(Vector3.zero)
	end
	if root then
		root.AssemblyLinearVelocity = Vector3.zero
		root.Anchored = true
	end
	MusicController.duck(true)
	localPlayer:SetAttribute("Cinema", true) -- só local: tutorial e outros escondem marcadores 3D
	return function()
		localPlayer:SetAttribute("Cinema", nil)
		for _, screen in hidden do
			screen.Enabled = true
		end
		for kind, on in core do
			pcall(function()
				StarterGui:SetCoreGuiEnabled(kind, on)
			end)
		end
		if root and root.Parent then
			root.Anchored = false
		end
		MusicController.duck(false)
	end
end

-- Tela da cena: faixas pretas de cinema, legenda e o cartão da revelação.
type Cinema = {
	Gui: ScreenGui,
	Top: Frame,
	Bottom: Frame,
	Caption: TextLabel,
	Card: Frame,
	Title: TextLabel,
	Name: TextLabel,
	Rarity: TextLabel,
	RarityPill: Frame,
	Stars: TextLabel,
	Subtitle: TextLabel,
	Go: TextButton,
}

local function buildCinema(): Cinema
	local gui = Build.new("ScreenGui", {
		Name = "EggCinema",
		IgnoreGuiInset = true,
		ResetOnSpawn = false,
		DisplayOrder = 40,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = localPlayer:WaitForChild("PlayerGui"),
	})
	gui:SetAttribute("NeedsCursor", true)
	local top = Build.new("Frame", { Size = UDim2.new(1, 0, 0.11, 0), Position = UDim2.fromScale(0, -0.11), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, Parent = gui })
	local bottom = Build.new("Frame", { Size = UDim2.new(1, 0, 0.11, 0), Position = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, Parent = gui })
	local caption = Build.text({
		Size = UDim2.new(0.8, 0, 0.45, 0),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Text = "",
		TextColor3 = Theme.TextDim,
		TextTransparency = 1,
		MaxTextSize = 26,
		Parent = bottom,
	})

	-- Cartão da revelação (parte de baixo da tela, sem tampar a criatura).
	local card = Build.new("Frame", {
		Name = "Card",
		Size = UDim2.fromOffset(440, 210),
		Position = UDim2.new(0.5, 0, 0.86, 0),
		AnchorPoint = Vector2.new(0.5, 1),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = gui,
	})
	Build.new("UISizeConstraint", { MaxSize = Vector2.new(440, 210), Parent = card })
	local title = Build.text({ Size = UDim2.new(1, 0, 0, 34), Text = Locale.t("egg.title"), TextColor3 = Theme.Gold, MaxTextSize = 32, Parent = card })
	title.TextStrokeTransparency = 0.2
	title.TextStrokeColor3 = Color3.fromRGB(80, 50, 10)
	local name = Build.text({ Size = UDim2.new(1, 0, 0, 74), Position = UDim2.fromOffset(0, 30), Text = "", MaxTextSize = 72, Parent = card })
	name.TextStrokeTransparency = 0
	local pill = Build.new("Frame", {
		Size = UDim2.fromOffset(170, 34),
		Position = UDim2.new(0.5, 0, 0, 108),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = Theme.BgDark,
		BackgroundTransparency = 0.1,
		Parent = card,
	})
	Build.corner(UDim.new(1, 0)).Parent = pill
	local pillStroke = Build.stroke(Color3.new(1, 1, 1), 2.5)
	pillStroke.Parent = pill
	local rarity = Build.text({ Size = UDim2.new(1, -46, 1, -8), Position = UDim2.fromOffset(12, 4), Text = "", MaxTextSize = 24, TextXAlignment = Enum.TextXAlignment.Left, Parent = pill })
	local stars = Build.text({ Size = UDim2.new(0, 34, 1, -6), Position = UDim2.new(1, -40, 0, 3), Text = "★", TextColor3 = Theme.Gold, MaxTextSize = 26, Parent = pill })
	local subtitle = Build.text({ Size = UDim2.new(1, 0, 0, 26), Position = UDim2.fromOffset(0, 148), Text = Locale.t("egg.first"), TextColor3 = Theme.Text, MaxTextSize = 22, Parent = card })
	local go = Build.button({
		Name = "Go",
		Text = Locale.t("egg.go"),
		Color = Theme.Good,
		Size = UDim2.fromOffset(170, 50),
		-- No meio da faixa preta de baixo, por cima dela (nunca atrás).
		Position = UDim2.new(0.5, 0, 0.945, 0),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = gui,
	})
	go.ZIndex = 10
	go.Visible = false
	return {
		Gui = gui,
		Top = top,
		Bottom = bottom,
		Caption = caption,
		Card = card,
		Title = title,
		Name = name,
		Rarity = rarity,
		RarityPill = pill,
		Stars = stars,
		Subtitle = subtitle,
		Go = go,
	}
end

local function caption(c: Cinema, text: string)
	c.Caption.Text = text
	c.Caption.TextTransparency = 1
	TweenService:Create(c.Caption, TweenInfo.new(0.6), { TextTransparency = 0 }):Play()
end

-- Raio de luz saindo de uma rachadura (peça neon fina que cresce para fora).
local function lightRay(center: Vector3, color: Color3, parent: Instance): BasePart
	local dir = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-0.25, 1), rng:NextNumber(-1, 1))
	dir = if dir.Magnitude > 0.05 then dir.Unit else Vector3.yAxis
	local ray = Instance.new("Part")
	ray.Name = "EggRay"
	ray.Anchored = true
	ray.CanCollide = false
	ray.CanQuery = false
	ray.CanTouch = false
	ray.CastShadow = false
	ray.Material = Enum.Material.Neon
	ray.Color = color
	ray.Transparency = 0.15
	ray.Size = Vector3.new(0.12, 0.12, 0.1)
	ray:SetAttribute("Dir", dir)
	ray.CFrame = CFrame.lookAt(center, center + dir)
	ray.Parent = parent
	return ray
end

-- Pedaços da casca: voam, quicam no chão e somem.
local function shellBurst(center: Vector3, color: Color3)
	for i = 1, 16 do
		local piece = Instance.new(if i % 3 == 0 then "WedgePart" else "Part")
		piece.Name = "EggShard"
		piece.Size = Vector3.new(rng:NextNumber(0.4, 0.9), rng:NextNumber(0.15, 0.3), rng:NextNumber(0.5, 1))
		piece.Color = SHELL_COLORS[rng:NextInteger(1, #SHELL_COLORS)]
		piece.Material = Enum.Material.SmoothPlastic
		piece.CanQuery = false
		piece.CanTouch = false
		piece.CFrame = CFrame.new(center + Vector3.new(rng:NextNumber(-0.8, 0.8), rng:NextNumber(0, 2.4), rng:NextNumber(-0.8, 0.8)))
			* CFrame.Angles(rng:NextNumber(0, 6.28), rng:NextNumber(0, 6.28), rng:NextNumber(0, 6.28))
		piece.Parent = Juice.folder()
		local out = Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1))
		out = if out.Magnitude > 0.05 then out.Unit else Vector3.xAxis
		piece.AssemblyLinearVelocity = out * rng:NextNumber(14, 26) + Vector3.new(0, rng:NextNumber(18, 32), 0)
		piece.AssemblyAngularVelocity = Vector3.new(rng:NextNumber(-20, 20), rng:NextNumber(-20, 20), rng:NextNumber(-20, 20))
		task.delay(2.6 + rng:NextNumber(0, 0.6), function()
			local fade = TweenService:Create(piece, TweenInfo.new(0.5), { Transparency = 1 })
			fade.Completed:Once(function()
				piece:Destroy()
			end)
			fade:Play()
		end)
	end
	Juice.burst(center + Vector3.new(0, 1.5, 0), color, 26, "star", 1.6)
end

-- Aura da raridade em volta da criatura revelada.
local function revealAura(model: Model, color: Color3, rarity: string, trove: any)
	local body = model.PrimaryPart
	if not body then
		return
	end
	local index = (Config.Rarities[rarity] and Config.Rarities[rarity].Index) or 1
	local glow = Instance.new("Highlight")
	glow.FillColor = color
	glow.FillTransparency = 1
	glow.OutlineColor = color:Lerp(Color3.new(1, 1, 1), 0.4)
	glow.OutlineTransparency = 1
	glow.DepthMode = Enum.HighlightDepthMode.Occluded
	glow.Parent = model
	TweenService:Create(glow, TweenInfo.new(0.5), { FillTransparency = 0.82, OutlineTransparency = 0.1 }):Play()
	local rise = Instance.new("ParticleEmitter")
	rise.Texture = Juice.PFX.sparkle
	rise.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.4), color)
	rise.LightEmission = 1
	rise.Rate = 10 + index * 8
	rise.Lifetime = NumberRange.new(0.9, 1.5)
	rise.Speed = NumberRange.new(2, 4)
	rise.SpreadAngle = Vector2.new(25, 25)
	rise.EmissionDirection = Enum.NormalId.Top
	rise.Shape = Enum.ParticleEmitterShape.Box
	rise.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.3, 0.6), NumberSequenceKeypoint.new(1, 0) })
	rise.Parent = body
	local wisps = Instance.new("ParticleEmitter")
	wisps.Texture = Juice.PFX.glow
	wisps.Color = ColorSequence.new(color)
	wisps.LightEmission = 1
	wisps.Rate = 4 + index * 2
	wisps.Lifetime = NumberRange.new(0.8, 1.2)
	wisps.Speed = NumberRange.new(1, 2)
	wisps.EmissionDirection = Enum.NormalId.Top
	wisps.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.5), NumberSequenceKeypoint.new(1, 3.5) })
	wisps.Transparency = NumberSequence.new(0.6, 1)
	wisps.Parent = body
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 14 + index * 2
	light.Brightness = 2 + index * 0.6
	light.Parent = body
	-- Anéis pulsando no chão, mais rápidos para raridades altas.
	local alive = true
	trove:add(function()
		alive = false
	end)
	task.spawn(function()
		while alive and model.Parent do
			Juice.shockwave(model:GetPivot().Position, color, 4 + index)
			task.wait(math.max(0.45, 1.3 - index * 0.15))
		end
	end)
end

local sync: (data: any) -> ()

local function playHatch(payload: any)
	if playing then
		return
	end
	local altar, top = altarTop()
	if not altar or not top then
		return
	end
	playing = true
	local trove = Trove.new()
	local rarity: string = payload.Rarity
	local color = rarityColor(rarity)
	local index = (Config.Rarities[rarity] and Config.Rarities[rarity].Index) or 1
	local reveal: number = payload.Reveal or Config.Eggs.Reveal

	if not idle then
		showIdle()
	end
	local current = idle
	if not current then
		playing = false
		trove:clean()
		return
	end
	current.Prompt.Enabled = false
	local egg, shell, base, circle = current.Egg, current.Shell, current.Base, current.Circle
	local eggLight = shell:FindFirstChildOfClass("PointLight") :: PointLight
	local tag = shell:FindFirstChildOfClass("BillboardGui")
	if tag then
		tag.Enabled = false
	end

	local restore = enterCinema()
	local cinema = buildCinema()
	trove:add(cinema.Gui)
	TweenService:Create(cinema.Top, TweenInfo.new(0.7, Enum.EasingStyle.Quint), { Position = UDim2.fromScale(0, 0) }):Play()
	TweenService:Create(cinema.Bottom, TweenInfo.new(0.7, Enum.EasingStyle.Quint), { Position = UDim2.fromScale(0, 0.89) }):Play()
	caption(cinema, Locale.t("egg.stirring"))

	-- Tom da cena: escurece de leve e puxa para a cor da raridade quando ela se revela.
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "EggGrade"
	grade.Parent = Lighting
	trove:add(grade)
	TweenService:Create(grade, TweenInfo.new(1.2), { Brightness = -0.08, Contrast = 0.12, Saturation = 0.15 }):Play()

	-- Câmera: sai de onde está e orbita o ovo, cada vez mais perto.
	local focus = top + Vector3.new(0, 1.8, 0)
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local fromDir = if root then (root.Position - top) * Vector3.new(1, 0, 1) else Vector3.new(0, 0, 1)
	fromDir = if fromDir.Magnitude > 0.1 then fromDir.Unit else Vector3.new(0, 0, 1)
	local startAngle = math.atan2(fromDir.Z, fromDir.X)
	local startCam = camera.CFrame
	camera.CameraType = Enum.CameraType.Scriptable
	local t0 = os.clock()
	local BURST = 7
	local shake = 0
	local lift = 0
	local spin = 0
	local wobbleAt = -10
	local wobbleAmp = 0
	local camTarget = focus
	local camGoal = focus
	local orbitRadius = 12
	local radiusGoal = 12
	local creature: Model? = nil
	local creatureBase: CFrame? = nil
	local rays: { BasePart } = {}
	local rayFolder = Instance.new("Folder")
	rayFolder.Name = "EggRays"
	rayFolder.Parent = Juice.folder()
	trove:add(rayFolder)

	local function wobble(strength: number, pitch: number)
		wobbleAt = os.clock()
		wobbleAmp = strength
		shake = math.max(shake, strength * 0.6)
		Audio.playAt("EggCrack", focus, { volume = 0.5 + strength, pitch = pitch })
		Juice.burst(focus + Vector3.new(0, 0.6, 0), SHELL_COLORS[rng:NextInteger(1, #SHELL_COLORS)], math.floor(3 + strength * 8), "shards", 0.5)
		if eggLight then
			eggLight.Brightness += 2 * strength
		end
	end

	-- Só o ovo e a criatura em cena: esconde (localmente) o próprio boneco e o seguidor que o
	-- servidor cria logo após a revelação; ele aparece de verdade ao fechar a cena.
	local hiddenParts: { [Instance]: boolean } = {}
	local function hideLocally(root: Instance?)
		if not root then
			return
		end
		for _, d in root:GetDescendants() do
			if d:IsA("BasePart") or d:IsA("Decal") then -- todo quadro: a câmera padrão também mexe nisso
				hiddenParts[d] = true
				d.LocalTransparencyModifier = 1
			end
		end
	end
	trove:add(function()
		for d in hiddenParts do
			if d.Parent then
				(d :: any).LocalTransparencyModifier = 0
			end
		end
	end)
	RunService:BindToRenderStep("EggCinemaCam", Enum.RenderPriority.Camera.Value, function(dt)
		local t = os.clock() - t0
		hideLocally(localPlayer.Character)
		for _, follower in CollectionService:GetTagged("FollowerCreature") do
			if follower:GetAttribute("OwnerUserId") == localPlayer.UserId then
				hideLocally(follower)
			end
		end
		-- Ovo: tremida da última rachadura + tremor contínuo que cresce + subida antes da explosão.
		if egg.Parent then
			local since = os.clock() - wobbleAt
			local w = if since < 0.5 then math.sin(since * 38) * wobbleAmp * 0.35 * (1 - since / 0.5) else 0
			local jitter = math.clamp((t - 4) / 3, 0, 1) * 0.06
			spin += dt * (0.3 + math.clamp((t - 5) / 2, 0, 1) * 9)
			egg:PivotTo(base * CFrame.new(rng:NextNumber(-jitter, jitter), lift, rng:NextNumber(-jitter, jitter)) * CFrame.Angles(0, spin, 0) * CFrame.Angles(w, 0, w * 0.6))
		end
		if eggLight then
			eggLight.Brightness = math.max(1 + t * 0.5, eggLight.Brightness - dt * 4)
		end
		-- Raios vazando: crescem e giram com o ovo.
		for i, ray in rays do
			local dir = ray:GetAttribute("Dir") :: Vector3
			local len = math.clamp((os.clock() - (ray:GetAttribute("Born") :: number)) * 10, 0, 3.5 + index * 0.5) * (1 + math.sin(t * 9 + i) * 0.08)
			local rot = CFrame.Angles(0, spin, 0)
			local d = rot:VectorToWorldSpace(dir)
			local center = focus + Vector3.new(0, lift, 0)
			ray.Size = Vector3.new(0.08 + len * 0.015, 0.08 + len * 0.015, len)
			ray.CFrame = CFrame.lookAt(center + d * (len / 2 + 0.6), center + d * (len + 0.6))
		end
		circle.CFrame = CFrame.new(circle.Position) * CFrame.Angles(0, t * (0.3 + math.clamp(t / BURST, 0, 1) * 2.5), 0)
		-- Câmera.
		shake = math.max(0, shake - dt * 2.2)
		local follow = 1 - math.exp(-dt * 3)
		camTarget = camTarget:Lerp(camGoal, follow)
		orbitRadius += (radiusGoal - orbitRadius) * follow
		local a = math.clamp(t / 1.1, 0, 1)
		local ease = TweenService:GetValue(a, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
		local angle = startAngle + math.min(t, BURST) * 0.18 + math.max(0, t - BURST) * 0.04
		local pos = camTarget + Vector3.new(math.cos(angle) * orbitRadius, 2.6 + orbitRadius * 0.12, math.sin(angle) * orbitRadius)
		local goal = CFrame.lookAt(pos, camTarget)
		local cam = startCam:Lerp(goal, ease)
		local s = shake * shake
		camera.CFrame = cam * CFrame.Angles(rng:NextNumber(-s, s) * 0.05, rng:NextNumber(-s, s) * 0.05, 0)
	end)
	Juice.fovHold(60)
	trove:add(function()
		RunService:UnbindFromRenderStep("EggCinemaCam")
		camera.CameraType = Enum.CameraType.Custom
		Juice.fovHold(nil)
	end)

	-- Linha do tempo da cena.
	local function at(seconds: number, fn: () -> ())
		task.delay(seconds, function()
			if playing then
				fn()
			end
		end)
	end

	Audio.play("EggShimmer", { volume = 0.8 })
	TweenService:Create(decalOf(circle), TweenInfo.new(1), { Transparency = 0.05 }):Play()
	-- Aproxima aos poucos.
	task.spawn(function()
		while playing and os.clock() - t0 < BURST do
			radiusGoal = 12 - math.clamp((os.clock() - t0) / BURST, 0, 1) * 3
			task.wait()
		end
	end)
	local wobbles = { { 1.3, 0.35, 1 }, { 2.4, 0.45, 1.05 }, { 3.3, 0.6, 1.1 }, { 4.1, 0.75, 1.15 }, { 4.75, 0.85, 1.22 }, { 5.3, 1, 1.3 }, { 5.75, 1, 1.4 }, { 6.15, 1.1, 1.5 } }
	for i, w in wobbles do
		at(w[1], function()
			wobble(w[2], w[3])
			-- A partir da 3ª rachadura vaza luz; da 4ª em diante a luz toma a cor da raridade.
			if i >= 3 then
				local count = math.max(1, math.floor((RAYS[rarity] or 4) * (i - 2) / (#wobbles - 2)) - #rays)
				for _ = 1, count do
					local ray = lightRay(focus, if i >= 4 then color else Color3.new(1, 1, 1), rayFolder)
					ray:SetAttribute("Born", os.clock())
					table.insert(rays, ray)
				end
			end
			if i == 4 then
				-- A aura revela a raridade antes da criatura (GDD §17).
				for _, ray in rays do
					TweenService:Create(ray, TweenInfo.new(0.4), { Color = color }):Play()
				end
				if eggLight then
					TweenService:Create(eggLight, TweenInfo.new(0.4), { Color = color, Range = 16 + index * 2 }):Play()
				end
				TweenService:Create(decalOf(circle), TweenInfo.new(0.6), { Color3 = color }):Play()
				TweenService:Create(grade, TweenInfo.new(1.2), { TintColor = Color3.new(1, 1, 1):Lerp(color, 0.1) }):Play()
				Juice.burst(focus, color, 10 + index * 4, "spark", 1.2)
				if index >= 3 then
					Audio.play("RareReveal", { volume = 0.5, pitch = 1.1 })
				end
			end
		end)
	end
	at(3, function()
		Audio.play("EggRise", { volume = 0.9 })
	end)
	-- Sobe e tudo converge.
	at(5.6, function()
		caption(cinema, "")
		local start = os.clock()
		task.spawn(function()
			while playing and os.clock() - start < 1.4 do
				lift = TweenService:GetValue((os.clock() - start) / 1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out) * 2.2
				task.wait()
			end
		end)
		local pull = Instance.new("ParticleEmitter")
		pull.Texture = Juice.PFX.sparkle
		pull.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.4))
		pull.LightEmission = 1
		pull.Shape = Enum.ParticleEmitterShape.Sphere
		pull.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
		pull.ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward
		pull.Rate = 90 + index * 30
		pull.Lifetime = NumberRange.new(0.35)
		pull.Speed = NumberRange.new(20)
		pull.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(0.6, 0.7), NumberSequenceKeypoint.new(1, 0) })
		local orb = Instance.new("Part")
		orb.Shape = Enum.PartType.Ball
		orb.Size = Vector3.one * 14
		orb.Transparency = 1
		orb.Anchored = true
		orb.CanCollide = false
		orb.CanQuery = false
		orb.CanTouch = false
		orb.CFrame = CFrame.new(focus + Vector3.new(0, 2, 0))
		pull.Parent = orb
		orb.Parent = rayFolder
		Juice.fovHold(54)
		TweenService:Create(grade, TweenInfo.new(1.3), { Brightness = -0.18 }):Play()
	end)

	-- EXPLOSÃO e revelação.
	at(BURST, function()
		Juice.fovHold(58)
		rayFolder:ClearAllChildren()
		table.clear(rays)
		local center = top + Vector3.new(0, lift, 0)
		egg:Destroy()
		lift = 0
		shake = 1.4
		Juice.flash(Color3.new(1, 1, 1), 0.9)
		Juice.shake(0.7)
		Juice.fovPunch(-12, 0.5)
		shellBurst(center, color)
		Juice.impact(center + Vector3.new(0, 1.5, 0), color, 3)
		Juice.shockwave(top, color, 18)
		Juice.shockwave(top, Color3.new(1, 1, 1), 10)
		if index >= 3 then
			Juice.pillar(top, color)
		end
		if index >= 4 then
			Juice.burst(center + Vector3.new(0, 3, 0), color, 60, "confetti")
		end
		Audio.playAt("EggCrack", center, { volume = 1.2, pitch = 0.7 })
		Audio.play("CollectBig", { volume = 0.9, pitch = 0.8 })
		Audio.play("EggReveal", { volume = 0.9 })
		if index >= 5 then
			Audio.play("Fanfare", { volume = 0.7 })
		elseif index >= 3 then
			Audio.play("LevelUp", { volume = 0.6 })
		end
		TweenService:Create(grade, TweenInfo.new(1.5), { Brightness = 0, Contrast = 0.05, Saturation = 0.2 }):Play()

		-- A criatura: cresce com elástico, dá duas voltas e para de frente para a câmera.
		local ok, model = pcall(CreatureVisual.model, payload.Species)
		if ok and model then
			CreatureVisual.applyVariants(model, payload.Species, nil, "Normal", false)
			for _, d in model:GetDescendants() do
				if d:IsA("BasePart") then
					d.Anchored = true
					d.CanCollide = false
					d.CanQuery = false
				end
			end
			local function facingCamera(): CFrame
				local eye = camera.CFrame.Position
				return CFrame.lookAt(top, Vector3.new(eye.X, top.Y, eye.Z))
			end
			creatureBase = facingCamera()
			model:PivotTo(creatureBase :: CFrame)
			local _, size = model:GetBoundingBox()
			model:ScaleTo(0.2)
			model.Parent = workspace
			trove:add(model)
			creature = model
			revealAura(model, color, rarity, trove)
			-- Enquadra a criatura na metade de cima da tela; o cartão fica embaixo, sem cobrir.
			camGoal = top + Vector3.new(0, size.Y * 0.2, 0)
			radiusGoal = math.max(10, size.Y * 3.4)
			local born = os.clock()
			trove:add(RunService.RenderStepped:Connect(function()
				local k = os.clock() - born
				local grow = math.clamp(k / 0.6, 0, 1)
				local s = 0.2 + 0.8 * TweenService:GetValue(grow, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
				pcall(function()
					model:ScaleTo(math.max(0.05, s))
				end)
				local turn = (1 - TweenService:GetValue(math.clamp(k / 1.1, 0, 1), Enum.EasingStyle.Quart, Enum.EasingDirection.Out)) * math.pi * 4
				local hop = math.abs(math.sin(k * 3)) * 0.25 * math.clamp((k - 1.1) / 0.3, 0, 1)
				creatureBase = (creatureBase :: CFrame):Lerp(facingCamera(), 0.1) -- acompanha a câmera que orbita
				model:PivotTo((creatureBase :: CFrame) * CFrame.new(0, hop, 0) * CFrame.Angles(0, turn, 0))
			end))
		end

		-- Cartão: título, nome letra a letra, raridade com a cor dela e a estrela.
		task.delay(0.6, function()
			if not playing then
				return
			end
			local card = cinema.Card
			card.Visible = true
			cinema.Name.Text = string.upper(payload.Species)
			cinema.Name.TextColor3 = Color3.new(1, 1, 1):Lerp(color, 0.35)
			cinema.Name.TextStrokeColor3 = Color3.new(color.R * 0.3, color.G * 0.3, color.B * 0.3)
			cinema.Rarity.Text = string.upper(Locale.t(`rarity.{rarity}`))
			cinema.Rarity.TextColor3 = color
			local pillStroke = cinema.RarityPill:FindFirstChildOfClass("UIStroke")
			if pillStroke then
				pillStroke.Color = color
			end
			for i, item in { cinema.Title, cinema.Name, cinema.RarityPill, cinema.Subtitle } :: { GuiObject } do
				local scale = Build.scaleOf(item)
				scale.Scale = 0
				task.delay((i - 1) * 0.18, function()
					TweenService:Create(scale, TweenInfo.new(0.5, Enum.EasingStyle.Back), { Scale = 1 }):Play()
					Audio.play("Sparkle", { pitch = 0.9 + i * 0.12 })
				end)
			end
		end)
	end)

	-- Botão para seguir (só depois de a criatura entrar no time no servidor).
	at(reveal + 0.2, function()
		cinema.Go.Visible = true
		Build.pop(cinema.Go, 0.4)
	end)

	local finished = false
	local function finish()
		if finished then
			return
		end
		finished = true
		Audio.play("Fanfare", { volume = 0.5, pitch = 1.1 })
		if creature then
			Juice.burst(creature:GetPivot().Position + Vector3.new(0, 1.5, 0), color, 16, "star", 1.2)
		end
		TweenService:Create(cinema.Top, TweenInfo.new(0.5, Enum.EasingStyle.Quint), { Position = UDim2.fromScale(0, -0.11) }):Play()
		TweenService:Create(cinema.Bottom, TweenInfo.new(0.5, Enum.EasingStyle.Quint), { Position = UDim2.fromScale(0, 1) }):Play()
		TweenService:Create(grade, TweenInfo.new(0.6), { Brightness = 0, Contrast = 0, Saturation = 0, TintColor = Color3.new(1, 1, 1) }):Play()
		cinema.Card.Visible = false
		cinema.Go.Visible = false
		task.wait(0.5)
		playing = false
		trove:clean()
		clearIdle()
		restore()
		-- Se o perfil voltou a "Egg" durante a cena (reset no Studio), o ovo reaparece.
		sync(StateController.data)
	end
	cinema.Go.Activated:Connect(finish)
	-- Segurança: se ninguém apertar, segue sozinho.
	task.delay(reveal + 25, function()
		if playing and not finished then
			finish()
		end
	end)
end

-- Outros jogadores: só a explosão e a luz no altar.
local function otherHatch(payload: any)
	local _, top = altarTop()
	if not top then
		return
	end
	local color = rarityColor(payload.Rarity)
	task.delay(Config.Eggs.Reveal * 0.7, function()
		Juice.impact(top + Vector3.new(0, 2, 0), color, 1.6)
		Juice.shockwave(top, color, 10)
		if Config.Rarities[payload.Rarity] and Config.Rarities[payload.Rarity].Index >= 3 then
			Juice.pillar(top, color)
		end
	end)
end

sync = function(data: any)
	if not data or playing then
		return
	end
	if data.Starter == "Egg" then
		-- Ovo na bolsa: primeiro o pedestal pede o ovo; depois de colocado, chocar segurando.
		if HudController.eggPlaced then
			showIdle()
		else
			showPlace()
		end
	else
		clearIdle()
	end
end

function EggController.Start()
	Net.event("Fx").OnClientEvent:Connect(function(name: string, payload: any)
		if name ~= "EggHatch" or type(payload) ~= "table" then
			return
		end
		if payload.UserId == localPlayer.UserId then
			task.spawn(playHatch, payload)
		else
			otherHatch(payload)
		end
	end)
	StateController.Changed:Connect(function(data)
		sync(data)
	end)
	task.spawn(function()
		sync(StateController.await())
	end)
end

return EggController
