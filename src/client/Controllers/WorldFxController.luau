--!strict
-- Vida do mundo, só no cliente:
--  * Criaturas selvagens: surgem do chão com "poof", respiram/pulam, olham ao redor, placa com nome.
--  * Seguidoras: as criaturas equipadas andam em fila atrás do dono, saltitando, e soltam
--    faíscas de energia de tempos em tempos (só visual; produção é do servidor).
--  * Centelha da praça: gira e flutua; tamanho/cor no nível do cristal do jogador local.
--  * Batalha: barra de vida no selvagem, criaturas do dono cercam o alvo e golpeiam, números de
--    dano, revide (pancada + empurrão), estrelas de atordoado, recompensa ao derrotar.
--  * Provocar: monstro treme de raiva e ruge (Taunted), corre até o jogador levantando poeira
--    (atributo Base + MoveTime vindo do servidor) e o líder pula na frente ao começar (BattleStarted).
--  * Eventos do servidor (Fx): coleta, captura de outros, captura rara (raio de luz + aviso),
--    level up do cristal, fuga.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Net = require(Shared.Net)
local Locale = require(Shared.Locale)
local Format = require(Shared.Util.Format)
local StateController = require(script.Parent.StateController)
local Theme = require(script.Parent.Parent.UI.Theme)
local Audio = require(script.Parent.Parent.Lib.Audio)
local Juice = require(script.Parent.Parent.Lib.Juice)

local Feedback = require(script.Parent.Parent.Lib.CombatFeedback)
local Pose = require(script.Parent.Parent.Lib.CreaturePose)
local Motion = require(script.Parent.Parent.Lib.CompanionMotion)
local WorldFxController = {}

local localPlayer = Players.LocalPlayer

type Wild = {
	Pose: Pose.State,
	Model: Model,
	Base: CFrame,
	Phase: number,
	Born: number,
	Impulse: number, -- pulo extra (decai)
	Spin: number, -- giro extra (decai)
	Tag: BillboardGui?,
	Ring: BasePart?,
	Radius: number,
	Stars: BillboardGui?,
	From: CFrame?, -- deslocamento em andamento (investida/volta para casa)
	To: CFrame?,
	MoveStart: number,
	MoveDur: number,
	Rage: number, -- tremedeira de raiva até este os.clock()
	NextDust: number,
	FacePos: Vector3?, -- em luta: encara a criatura que luta com ele
	FaceT: number,
	Knock: Vector3, -- empurrão visual ao apanhar (decai)
	ChargeUntil: number, -- agachado carregando o golpe avisado
	Leap: { Start: number, To: Vector3 }?, -- salto do golpe avisado (vai e volta)
	Lunge: { Start: number, To: Vector3, Hit: boolean, Follower: any }?, -- bote no bicho que luta com ele
	NextLunge: number,
	Flash: Highlight?,
	HitStop: number?, -- congela a pose até este os.clock() (peso do impacto)
}
type Follower = {
	Pose: Pose.State,
	Motion: Motion.State,
	Model: Model,
	Phase: number,
	Pos: Vector3, -- posição no chão (cliente)
	Yaw: number,
	Moving: number, -- 0..1 suavizado
	Knock: number, -- empurrão do revide (decai)
	JumpT: number, -- 0..1 progresso de um pulo de poder
	JumpH: number,
	Dash: number, -- avanço extra de poder (decai)
	NextSpark: number,
	Height: number,
	Faint: number, -- os.clock() do desmaio (cai de lado e levanta)
	-- Carga de poder em andamento: recua, treme e junta energia até Until (o impacto vem do servidor).
	Cast: { Start: number, Until: number, Heavy: boolean, Orb: BasePart?, Ring: BasePart?, Glow: Highlight?, Banner: BillboardGui?, Radius: number }?,
	HitStop: number?,
}

local wilds: { [Model]: Wild } = {}
local wildBySpawn: { [string]: Wild } = {}
local followers: { [Model]: Follower } = {}

local FOLLOW_SNAP = 90 -- longe demais (teleporte/respawn): reaparece ao lado
-- Chão = terreno ou peça sólida (piso da praça, trilha). Ignora criaturas, personagens e efeitos.
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude
groundParams.RespectCanCollide = true
local groundIgnoreAt = 0
local function refreshGroundIgnore()
	local ignore: { Instance } = {}
	for _, name in { "Followers", "Forage" } do
		local f = workspace:FindFirstChild(name)
		if f then
			table.insert(ignore, f)
		end
	end
	local wild = workspace:FindFirstChild("World") and workspace.World:FindFirstChild("WildCreatures")
	if wild then
		table.insert(ignore, wild)
	end
	for _, plr in Players:GetPlayers() do
		if plr.Character then
			table.insert(ignore, plr.Character)
		end
	end
	table.insert(ignore, Juice.folder())
	groundParams.FilterDescendantsInstances = ignore
end

local function nameTag(model: Model, owner: string?): BillboardGui
	local species = model:GetAttribute("Species") :: string
	local rarity = model:GetAttribute("Rarity") :: string
	local mutation = model:GetAttribute("Mutation") :: string
	local size = model:GetAttribute("Size") :: string
	local color = Config.Rarities[rarity].Color
	local _, ext = model:GetBoundingBox()

	local bb = Instance.new("BillboardGui")
	bb.Name = "NameTag"
	bb.Size = UDim2.fromOffset(200, 52)
	bb.StudsOffsetWorldSpace = Vector3.new(0, ext.Y + 1.6, 0)
	bb.MaxDistance = 70
	bb.LightInfluence = 0
	bb.Adornee = model.PrimaryPart
	local nameLabel = Instance.new("TextLabel")
	nameLabel.BackgroundTransparency = 1
	nameLabel.Size = UDim2.new(1, 0, 0.55, 0)
	nameLabel.Font = Theme.Font
	nameLabel.TextScaled = true
	nameLabel.TextColor3 = color
	nameLabel.TextStrokeTransparency = 0.2
	nameLabel.Text = if owner then `{species} • {owner}` else species
	nameLabel.Parent = bb
	local info = Instance.new("TextLabel")
	info.Name = "Info"
	info.BackgroundTransparency = 1
	info.Position = UDim2.fromScale(0, 0.55)
	info.Size = UDim2.new(1, 0, 0.45, 0)
	info.Font = Theme.Font
	info.TextScaled = true
	info.TextColor3 = Color3.new(1, 1, 1)
	info.TextStrokeTransparency = 0.3
	local function refresh()
		local bits = { Locale.t(`rarity.{rarity}`) }
		if mutation ~= "Normal" then
			table.insert(bits, Locale.t(`mut.{mutation}`))
		end
		if size ~= "Normal" then
			table.insert(bits, Locale.t(`size.{size}`))
		end
		info.Text = table.concat(bits, " • ")
	end
	refresh()
	Locale.Changed:Connect(refresh)
	info.Parent = bb
	if model:GetAttribute("MaxHP") then
		bb.Size = UDim2.fromOffset(200, 70)
		nameLabel.Size = UDim2.new(1, 0, 0.4, 0)
		info.Position = UDim2.fromScale(0, 0.4)
		info.Size = UDim2.new(1, 0, 0.32, 0)
		local back = Instance.new("Frame")
		back.Name = "HpBack"
		back.AnchorPoint = Vector2.new(0.5, 0)
		back.Position = UDim2.new(0.5, 0, 0.76, 0)
		back.Size = UDim2.new(0.8, 0, 0.2, 0)
		back.BackgroundColor3 = Color3.fromRGB(25, 20, 35)
		back.BorderSizePixel = 0
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = back
		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.new(0, 0, 0)
		stroke.Thickness = 1.5
		stroke.Parent = back
		local ghost = Instance.new("Frame")
		ghost.Name = "Ghost"
		ghost.Size = UDim2.fromScale(1, 1)
		ghost.BackgroundColor3 = Color3.new(1, 1, 1)
		ghost.BorderSizePixel = 0
		corner:Clone().Parent = ghost
		ghost.Parent = back
		local fill = Instance.new("Frame")
		fill.Name = "Fill"
		fill.Size = UDim2.fromScale(1, 1)
		fill.BackgroundColor3 = Color3.fromRGB(110, 230, 90)
		fill.BorderSizePixel = 0
		corner:Clone().Parent = fill
		fill.Parent = back
		back.Parent = bb
		local function hpChanged()
			local hp = (model:GetAttribute("HP") :: number?) or 0
			local max = math.max((model:GetAttribute("MaxHP") :: number?) or 1, 1)
			local frac = math.clamp(hp / max, 0, 1)
			local thresh = Config.Combat.StunThreshold
			fill.BackgroundColor3 = if frac <= thresh + 0.001 then Theme.Gold elseif frac < 0.6 then Color3.fromRGB(255, 160, 60) else Color3.fromRGB(110, 230, 90)
			TweenService:Create(fill, TweenInfo.new(0.15, Enum.EasingStyle.Quad), { Size = UDim2.fromScale(frac, 1) }):Play()
			TweenService:Create(ghost, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = UDim2.fromScale(frac, 1) }):Play()
		end
		model:GetAttributeChangedSignal("HP"):Connect(hpChanged)
		hpChanged()
	end
	bb.Parent = model
	return bb
end

local function reservedRing(wild: Wild, on: boolean)
	if on and not wild.Ring then
		local _, ext = wild.Model:GetBoundingBox()
		local ring = Instance.new("Part")
		ring.Shape = Enum.PartType.Cylinder
		ring.Anchored = true
		ring.CanCollide = false
		ring.CanQuery = false
		ring.CanTouch = false
		ring.CastShadow = false
		-- Marca discreta de "ocupado": disco claro e translúcido no chão (não ofusca a grama).
		ring.Material = Enum.Material.ForceField
		ring.Color = Color3.fromRGB(255, 210, 120)
		ring.Transparency = 0.2
		local r = math.max(ext.X, ext.Z) * 1.5
		ring.Size = Vector3.new(0.1, r, r)
		ring.Parent = Juice.folder()
		wild.Ring = ring
	elseif not on and wild.Ring then
		wild.Ring:Destroy()
		wild.Ring = nil
	end
end

local function setStars(wild: Wild, on: boolean)
	if on and not wild.Stars then
		local bb = Instance.new("BillboardGui")
		bb.Name = "Stars"
		bb.Size = UDim2.fromOffset(90, 40)
		bb.StudsOffsetWorldSpace = Vector3.new(0, wild.Model:GetExtentsSize().Y + 0.3, 0)
		bb.LightInfluence = 0
		bb.AlwaysOnTop = false
		bb.Adornee = wild.Model.PrimaryPart
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.TextScaled = true
		label.Text = "💫 ⭐ 💫"
		label.Parent = bb
		bb.Parent = wild.Model
		wild.Stars = bb
		-- Brilho dourado pulsando: "pode domar agora".
		local glow = Instance.new("Highlight")
		glow.Name = "StunGlow"
		glow.FillColor = Theme.Gold
		glow.FillTransparency = 0.85
		glow.OutlineColor = Theme.Gold
		glow.OutlineTransparency = 0
		glow.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		glow.Parent = wild.Model
		TweenService:Create(glow, TweenInfo.new(0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { OutlineTransparency = 0.7, FillTransparency = 1 }):Play()
	elseif not on and wild.Stars then
		wild.Stars:Destroy()
		wild.Stars = nil
		local glow = wild.Model:FindFirstChild("StunGlow")
		if glow then
			glow:Destroy()
		end
	end
end

-- Pisca o modelo (branco ao apanhar, vermelho carregando golpe). Um Highlight por modelo, reaproveitado.
local function flashModel(model: Model, color: Color3, strength: number?, duration: number?)
	local h = model:FindFirstChild("HitFlash") :: Highlight?
	if not h then
		h = Instance.new("Highlight")
		h.Name = "HitFlash"
		h.OutlineTransparency = 1
		h.FillTransparency = 1
		h.DepthMode = Enum.HighlightDepthMode.Occluded
		h.Parent = model
	end
	local hl = h :: Highlight
	hl.FillColor = color
	hl.FillTransparency = 1 - (strength or 0.65)
	TweenService:Create(hl, TweenInfo.new(duration or 0.22, Enum.EasingStyle.Quad), { FillTransparency = 1 }):Play()
end

local function addWild(model: Instance)
	if not model:IsA("Model") or wilds[model] or not model.PrimaryPart then
		return
	end
	local wild: Wild = {
		Pose = Pose.new(model),
		Model = model,
		Base = (model:GetAttribute("Base") :: CFrame?) or model:GetPivot(),
		Phase = math.random() * 10,
		Born = os.clock(),
		Impulse = 0,
		Spin = 0,
		Tag = nil,
		Ring = nil,
		Radius = model:GetExtentsSize().Magnitude / 2,
		Stars = nil,
		From = nil,
		To = nil,
		MoveStart = 0,
		MoveDur = 0,
		Rage = 0,
		NextDust = 0,
		FacePos = nil,
		FaceT = 0,
		Knock = Vector3.zero,
		ChargeUntil = 0,
		Leap = nil,
		Lunge = nil,
		NextLunge = 0,
		Flash = nil,
	}
	wilds[model] = wild
	model:GetAttributeChangedSignal("Base"):Connect(function()
		local goal = model:GetAttribute("Base") :: CFrame?
		if goal then
			wild.From = wild.Base
			wild.To = goal
			wild.MoveStart = os.clock()
			wild.MoveDur = math.max((model:GetAttribute("MoveTime") :: number?) or 0.5, 0.05)
		end
	end)
	local spawnId = model:GetAttribute("SpawnId") :: string?
	if spawnId then
		wildBySpawn[spawnId] = wild
	end
	wild.Tag = nameTag(model)
	model:GetAttributeChangedSignal("ReservedBy"):Connect(function()
		reservedRing(wild, model:GetAttribute("ReservedBy") ~= nil)
	end)
	reservedRing(wild, model:GetAttribute("ReservedBy") ~= nil)
	model:GetAttributeChangedSignal("Stunned"):Connect(function()
		setStars(wild, model:GetAttribute("Stunned") == true)
	end)
	setStars(wild, model:GetAttribute("Stunned") == true)
	-- Surgimento: poof de fumaça + brilho da raridade.
	local rarity = model:GetAttribute("Rarity") :: string
	local pos = wild.Base.Position
	Juice.burst(pos + Vector3.new(0, 1, 0), Color3.fromRGB(230, 230, 230), 8, "smoke")
	if Config.Rarities[rarity].Index >= 3 then
		Juice.burst(pos + Vector3.new(0, 2, 0), Config.Rarities[rarity].Color, 16, "spark")
	end
end

local function removeWild(model: Instance)
	local wild = wilds[model :: Model]
	if not wild then
		return
	end
	wilds[model :: Model] = nil
	local spawnId = (model :: Model):GetAttribute("SpawnId") :: string?
	if spawnId and wildBySpawn[spawnId] == wild then
		wildBySpawn[spawnId] = nil
	end
	reservedRing(wild, false)
end

local function groundY(pos: Vector3): number?
	if os.clock() - groundIgnoreAt > 1 then
		groundIgnoreAt = os.clock()
		refreshGroundIgnore()
	end
	local hit = workspace:Raycast(pos + Vector3.new(0, 12, 0), Vector3.new(0, -40, 0), groundParams)
	if hit and hit.Instance:GetAttribute("AvoidRadius") then
		-- Um tronco pode barrar o trajeto, mas nunca serve de piso.
		local terrain = RaycastParams.new()
		terrain.FilterType = Enum.RaycastFilterType.Include
		terrain.FilterDescendantsInstances = { workspace.Terrain }
		local point = hit.Position
		hit = workspace:Raycast(point, -Vector3.yAxis * 70, terrain)
	end
	return if hit then hit.Position.Y else nil
end

local function ownerRoot(model: Model): BasePart?
	local owner = Players:GetPlayerByUserId((model:GetAttribute("OwnerUserId") :: number?) or 0)
	local character = owner and owner.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function addFollower(model: Instance)
	if not model:IsA("Model") or followers[model] or not model.PrimaryPart then
		return
	end
	local _, ext = model:GetBoundingBox()
	local pos = model:GetPivot().Position
	local root = ownerRoot(model)
	if root then
		local index = (model:GetAttribute("Index") :: number?) or 1
		pos = root.Position + root.CFrame.RightVector * (if index % 2 == 1 then -6 else 6)
			- root.CFrame.LookVector * (if index > 2 then 7 else 0)
		pos = Vector3.new(pos.X, groundY(pos) or root.Position.Y - 3, pos.Z)
	end
	followers[model] = {
		Pose = Pose.new(model),
		Motion = Motion.new(pos, math.max(ext.X, ext.Z) / 2),
		Model = model,
		Phase = math.random() * 10,
		Pos = pos,
		Yaw = 0,
		Moving = 0,
		Knock = 0,
		JumpT = 1,
		JumpH = 0,
		Dash = 0,
		NextSpark = os.clock() + 2 + math.random() * 4,
		Faint = -10,
		Height = ext.Y,
	}
	local ownerId = model:GetAttribute("OwnerUserId") :: number?
	if ownerId ~= localPlayer.UserId and model:GetAttribute("Species") then
		local owner = Players:GetPlayerByUserId(ownerId or 0)
		nameTag(model, owner and owner.DisplayName or nil)
	end
	-- Entrada: poof + brilho da raridade.
	local rarity = model:GetAttribute("Rarity") :: string?
	local color = if rarity and Config.Rarities[rarity] then Config.Rarities[rarity].Color else Theme.Gold
	Juice.burst(pos + Vector3.new(0, 2, 0), color, 14, "spark")
	Juice.burst(pos + Vector3.new(0, 1, 0), Color3.fromRGB(230, 230, 230), 6, "smoke")
end

local function removeFollower(model: Instance)
	local f = followers[model :: Model]
	if f then
		followers[model :: Model] = nil
		Juice.burst(f.Pos + Vector3.new(0, 1.5, 0), Color3.fromRGB(230, 230, 230), 8, "smoke")
	end
end

local function rareBeam(position: Vector3, color: Color3)
	-- Raio alto que se vê de longe (mapa inteiro), dura alguns segundos.
	local beam = Instance.new("Part")
	beam.Shape = Enum.PartType.Cylinder
	beam.Anchored = true
	beam.CanCollide = false
	beam.CanQuery = false
	beam.CanTouch = false
	beam.CastShadow = false
	beam.Material = Enum.Material.Neon
	beam.Color = color
	beam.Transparency = 0.15
	beam.Size = Vector3.new(500, 0.5, 0.5)
	beam.CFrame = CFrame.new(position + Vector3.new(0, 250, 0)) * CFrame.Angles(0, 0, math.rad(90))
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 40
	light.Brightness = 4
	light.Parent = beam
	beam.Parent = Juice.folder()
	local grow = TweenService:Create(beam, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = Vector3.new(500, 6, 6) })
	local fade = TweenService:Create(beam, TweenInfo.new(2.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = Vector3.new(500, 0.2, 0.2), Transparency = 1 })
	grow.Completed:Once(function()
		task.delay(4, function()
			fade:Play()
		end)
	end)
	fade.Completed:Once(function()
		beam:Destroy()
	end)
	grow:Play()
end

function WorldFxController.wildModel(spawnId: string): Model?
	local wild = wildBySpawn[spawnId]
	return if wild then wild.Model else nil
end

function WorldFxController.punch(spawnId: string, strength: number)
	local wild = wildBySpawn[spawnId]
	if wild then
		wild.Impulse = math.max(wild.Impulse, 1.6 * strength)
		wild.Spin += math.pi * 0.5 * strength
	end
end

function WorldFxController.taunt(spawnId: string)
	local wild = wildBySpawn[spawnId]
	if wild then
		wild.Impulse = 2.4
		wild.Spin += math.pi * 2
	end
end

local function speciesColor(speciesId: string?): Color3
	local sp = speciesId and Config.Species.ById[speciesId]
	return if sp then sp.Visual.Color else Theme.Energy
end

local function step(dt: number)
	local t = os.clock()
	local serverTime = workspace:GetServerTimeNow()
	for model, wild in wilds do
		if not model.Parent then
			removeWild(model)
			continue
		end
		local age = t - wild.Born
		local rise = if age < 0.5 then TweenService:GetValue(age / 0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out) else 1
		wild.Impulse = math.max(0, wild.Impulse - dt * 6)
		wild.Spin *= math.exp(-dt * 4)
		local hop = wild.Impulse
		local previousBase = wild.Base.Position
		local look = wild.Spin
		local sway = 0
		local shakeX = 0
		if wild.To and wild.From then
			-- Investida ou volta para casa.
			local a = math.clamp((t - wild.MoveStart) / wild.MoveDur, 0, 1)
			local charging = wild.MoveDur < 1.3
			local eased = if charging then a else TweenService:GetValue(a, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
			wild.Base = wild.From:Lerp(wild.To, eased)

			look = 0
			sway = 0
			if t >= wild.NextDust then
				wild.NextDust = t + (if charging then 0.07 else 0.25)
				Juice.burst(wild.Base.Position + Vector3.new(0, 0.4, 0), Color3.fromRGB(205, 185, 150), if charging then 4 else 2, "smoke")
			end
			if a >= 1 then
				wild.From = nil
				wild.To = nil
			end
		end
		if t < wild.Rage then
			shakeX = math.sin(t * 60) * 0.18
			hop = math.abs(math.sin(t * 20)) * 0.3
		end
		if model:GetAttribute("Stunned") then
			hop = 0
			look = wild.Spin
			sway = math.sin(t * 5) * 0.18 -- cambaleando
			if wild.Stars then
				local label = wild.Stars:FindFirstChildOfClass("TextLabel")
				if label then
					label.Rotation = math.sin(t * 3) * 15
				end
			end
		end
		wild.Knock = wild.Knock * math.exp(-dt * 7)
		local cf = wild.Base * CFrame.new(shakeX, (rise - 1) * 3 + hop, 0) * CFrame.Angles(0, look, sway)
		local fighting = wild.FacePos ~= nil and t - wild.FaceT < 0.3 and not model:GetAttribute("Stunned")
		if fighting or wild.Leap then
			-- Em luta: encara a criatura, anda de lado, agacha carregando e salta no golpe avisado.
			local basePos = wild.Base.Position
			local face = if wild.FacePos then Vector3.new(wild.FacePos.X - basePos.X, 0, wild.FacePos.Z - basePos.Z) else Vector3.new(0, 0, -1)
			local yaw = if face.Magnitude > 0.01 then math.atan2(-face.X, -face.Z) else 0
			local right = CFrame.Angles(0, yaw, 0).RightVector
			local strafe = right * math.sin(t * 0.9 + wild.Phase) * 0.35 -- só um balanço, sem andar de lado
			local charging = t < wild.ChargeUntil
			local crouch = if charging then 0.55 + math.sin(t * 40) * 0.05 else 0
			local up = (rise - 1) * 3 + wild.Impulse
			local pos = basePos + strafe + wild.Knock + Vector3.new(0, up, 0)
			if wild.Lunge and not wild.Leap then
				-- Bote no bicho: avança, acerta no meio do caminho, volta.
				local L = wild.Lunge
				local a = (t - L.Start) / 0.55
				if a >= 1 then
					wild.Lunge = nil
				else
					local goOut = if a < 0.35 then TweenService:GetValue(a / 0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In) else 1 - TweenService:GetValue((a - 0.35) / 0.65, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
					local target = Vector3.new(L.To.X, basePos.Y, L.To.Z)
					pos = pos:Lerp(target, goOut * 0.6)
					if a >= 0.35 and not L.Hit then
						L.Hit = true
						local f = L.Follower
						if f and f.Model.Parent then
							f.Knock = 0.6
							flashModel(f.Model, Color3.fromRGB(255, 70, 60), 0.6, 0.25)
							local hitPos = f.Pos + Vector3.new(0, f.Height * 0.6, 0)
							Juice.impact(hitPos, Color3.fromRGB(255, 120, 90), 0.8)
							Audio.playAt("Hit", hitPos, { volume = 0.5, pitch = 0.75 })
						end
					end
				end
			end
			if wild.Leap then
				local a = (t - wild.Leap.Start) / 0.7
				if a >= 1 then
					wild.Leap = nil
				else
					local goOut = if a < 0.45 then a / 0.45 else 1 - (a - 0.45) / 0.55
					local target = Vector3.new(wild.Leap.To.X, basePos.Y, wild.Leap.To.Z)
					pos = basePos:Lerp(target, TweenService:GetValue(goOut, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)) + Vector3.new(0, math.sin(math.min(a / 0.45, 1) * math.pi) * 5, 0)
				end
			end
			cf = CFrame.new(pos) * CFrame.Angles(-crouch * 0.26, yaw + shakeX, sway)
		end
		local attack = if wild.Lunge then math.max(0, 1 - math.abs(t - wild.Lunge.Start - 0.19) * 4) else 0
		Pose.advance(wild.Pose, (wild.Base.Position - previousBase).Magnitude, dt)
		local dy, pitch, bank, turn = Pose.sample(wild.Pose, t, attack, if t < wild.ChargeUntil or model:GetAttribute("Stunned") then 1 else 0, wild.Phase)
		if t >= (wild.HitStop or 0) then
			model:PivotTo(cf * CFrame.new(0, dy, 0) * CFrame.Angles(pitch, turn, bank))
		end
		-- Alvo da minha luta: a barra do topo já mostra a vida; a placa some para limpar a tela.
		if wild.Tag then
			wild.Tag.Enabled = localPlayer:GetAttribute("BattleTarget") == nil
		end
		if wild.Ring then
			wild.Ring.CFrame = CFrame.new(wild.Base.Position + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, t * 2, math.rad(90))
		end
	end

	-- Agrupa por dono para manter espaço entre companheiros.
	local chains: { [number]: { Follower } } = {}
	for model, f in followers do
		if not model.Parent then
			followers[model] = nil
			continue
		end
		local owner = (model:GetAttribute("OwnerUserId") :: number?) or 0
		local list = chains[owner]
		if not list then
			list = {}
			chains[owner] = list
		end
		table.insert(list, f)
	end
	for _, list in chains do
		table.sort(list, function(a, b)
			return ((a.Model:GetAttribute("Index") :: number?) or 0) < ((b.Model:GetAttribute("Index") :: number?) or 0)
		end)
		local root = ownerRoot(list[1].Model)
		if not root then
			continue
		end
		-- Referência para escolher destinos nas laterais do dono.
		local base = root.Position - Vector3.new(0, 2.5, 0)
		local look = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
		look = if look.Magnitude > 0.01 then look.Unit else Vector3.new(0, 0, -1)
		-- Somente a criatura ativa entra no corpo a corpo.
		local ownerPlayer = Players:GetPlayerByUserId((list[1].Model:GetAttribute("OwnerUserId") :: number?) or 0)
		local targetId = ownerPlayer and ownerPlayer:GetAttribute("BattleTarget") :: string?
		local target = targetId and wildBySpawn[targetId]
		local fighting = target ~= nil and target.Model.Parent ~= nil and not target.Model:GetAttribute("Stunned")
		local activeId = ownerPlayer and ownerPlayer:GetAttribute("ActiveCreature") :: string?
		for i, f in list do
			local isActive = activeId ~= nil and f.Model:GetAttribute("CreatureId") == activeId
			local motion = f.Motion
			local side = if i % 2 == 1 then -1 else 1
			local spacing = if i > 2 then 4 + motion.Width + list[i - 2].Motion.Width else 0
			local slot = f.Pos
			local separation = Vector3.zero
			for _, other in list do
				if other == f then continue end
				local gap = (f.Pos - other.Pos) * Vector3.new(1, 0, 1)
				local overlap = motion.Width + other.Motion.Width + 1 - gap.Magnitude
				if overlap > 0 and gap.Magnitude > 0.01 then
					separation += gap.Unit * overlap * 5
				end
			end
			local lunge, crouch = 0, 0
			local lungeDist = 0
			local tpos: Vector3? = nil
			if target and target.Model.Parent and isActive then
				tpos = target.Base.Position
				local toOwner = Vector3.new(base.X - tpos.X, 0, base.Z - tpos.Z)
				local angle = (if toOwner.Magnitude > 0.1 then math.atan2(toOwner.Z, toOwner.X) else 0)
					+ 0.94 + 0.28 * math.sin(t * 1.8 + f.Phase)
				local radius = target.Radius + 4 + math.max(2, motion.Width)
				lungeDist = radius - target.Radius - math.max(0.8, motion.Width * 0.55)
				slot = tpos + Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
				target.FacePos = f.Pos
				target.FaceT = t

				local cast = f.Cast
				local casting = cast ~= nil and t < cast.Until + 0.3
				if fighting and not casting then
					-- Ciclo do golpe: prepara (agacha), dispara, acerta, quica de volta, descansa.
					local P = Config.Combat.BasicPeriod
					local epoch = target.Model:GetAttribute("StrikeEpoch") :: number?
					local cycles = (serverTime - (epoch or serverTime)) / P
					local c = (cycles + 0.22) % 1
					if c < 0.12 then
						crouch = TweenService:GetValue(c / 0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
						lunge = -0.1 * crouch
					elseif c < 0.22 then
						local a = (c - 0.12) / 0.1
						lunge = TweenService:GetValue(a, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
						crouch = 1 - a
					elseif c < 0.4 then
						local a = (c - 0.22) / 0.18
						lunge = 1 - TweenService:GetValue(a, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)

					end
					local hitKey = (epoch or 0) + math.floor(cycles)
					-- Revide do monstro na segunda metade do ritmo.
					if c >= 0.55 and c < 0.7 and f.Model:GetAttribute("LastCounter") ~= hitKey and not target.Leap and t >= target.ChargeUntil then
						f.Model:SetAttribute("LastCounter", hitKey)
						target.Lunge = { Start = t, To = f.Pos, Hit = false, Follower = f }
					end
					if cycles >= 1 and c >= 0.22 and c < 0.5 and f.Model:GetAttribute("LastHit") ~= hitKey then
						f.Model:SetAttribute("LastHit", hitKey)
						local dir = Vector3.new(tpos.X - f.Pos.X, 0, tpos.Z - f.Pos.Z)
						dir = if dir.Magnitude > 0.01 then dir.Unit else Vector3.zAxis
						local contact = tpos - dir * target.Radius * 0.8 + Vector3.new(0, f.Height * 0.6, 0)
						local color = speciesColor(f.Model:GetAttribute("Species") :: string?)
						Juice.impact(contact, color:Lerp(Color3.new(1, 1, 1), 0.3), 0.6)
						Audio.playAt("Hit", contact, { volume = 0.45, pitch = 0.9 + math.random() * 0.3 })

						target.Knock += dir * 0.35
						flashModel(target.Model, Color3.new(1, 1, 1), 0.6, 0.15)
					end
				end
			end
			f.Knock = math.max(0, f.Knock - dt * 3)
			f.Dash = math.max(0, f.Dash - dt * 4)
			local jumpY = 0
			if f.JumpT < 1 then
				f.JumpT = math.min(1, f.JumpT + dt / 0.55)
				jumpY = math.sin(f.JumpT * math.pi) * f.JumpH
			end
			if not tpos then
				slot = Motion.roam(motion, base, look, root.AssemblyLinearVelocity, side, spacing, t)
			end
			if (slot - f.Pos).Magnitude > FOLLOW_SNAP then
				f.Pos = slot
				motion.Velocity = Vector3.zero
				Juice.burst(f.Pos + Vector3.yAxis * 1.5, Theme.Gold, 8, "spark")
			end
			local before = f.Pos
			f.Pos, f.Yaw, f.Moving = Motion.step(motion, f.Pos, f.Yaw, slot, base, tpos, separation, groundParams, t, dt)
			local y = groundY(f.Pos)
			if y then
				f.Pos = Vector3.new(f.Pos.X, y, f.Pos.Z)
			end
			local contact = Pose.advance(f.Pose, ((f.Pos - before) * Vector3.new(1,0,1)).Magnitude, dt)
			local hop, tilt, roll, turn = Pose.sample(f.Pose, t,
				math.clamp(lunge + f.Dash, 0, 1), crouch, f.Phase)
			if f.Moving > 0.85 and contact
				and t >= motion.NextDust and ownerPlayer == localPlayer then
				f.Motion.NextDust = t + 0.26
				Juice.burst(f.Pos + Vector3.yAxis * 0.18, Color3.fromRGB(213, 199, 164), 2, "dust", 0.42)
			end
			roll -= motion.Turn * 0.055
			local offset = Vector3.new(0, hop, 0)
			-- Carga de poder: recua para tomar distância (ease-out), treme de energia e volta no impacto.
			local retreat = 0
			local cast = f.Cast
			if cast then
				if t < cast.Until then
					local a = math.clamp((t - cast.Start) / math.max(0.05, cast.Until - cast.Start), 0, 1)
					retreat = TweenService:GetValue(math.min(a / 0.4, 1), Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
					-- Pulinho para trás no começo da recuada (lê como "tomar distância").
					offset += Vector3.new(0, math.sin(math.min(a / 0.4, 1) * math.pi) * (if cast.Heavy then 1.4 else 1), 0)
					local shake = (0.08 + 0.22 * a) * (if cast.Heavy then 1.4 else 1)
					offset += Vector3.new(math.noise(t * 31, f.Phase) * shake, 0, math.noise(f.Phase, t * 29) * shake)
					tilt -= 0.12 * retreat
				else
					retreat = math.max(0, 1 - (t - cast.Until) / 0.18)
				end
			end
			if tpos then
				local dir = Vector3.new(tpos.X - f.Pos.X, 0, tpos.Z - f.Pos.Z)
				if dir.Magnitude > 0.01 then
					-- Avanço do golpe e empurrão do revide (só visual, posição base não muda).
					local back = retreat * (if cast and cast.Heavy then 9 else 6.5)
					offset += dir.Unit * (lunge * lungeDist + f.Dash * math.max(4.5, lungeDist * 0.62) - f.Knock * 2 - back)
				end
			end
			offset += Vector3.new(0, jumpY, 0)
			-- Antecipação inclina para trás; o bote inclina para frente.
			tilt += crouch * 0.14 - lunge * 0.19
			-- Desmaio: tomba de lado, fica um instante e levanta.
			local faintAge = t - f.Faint
			if faintAge < 1.6 then
				local env = if faintAge < 0.25 then faintAge / 0.25 elseif faintAge < 1.2 then 1 else 1 - (faintAge - 1.2) / 0.4
				roll += math.rad(85) * env
			end
			if t >= (f.HitStop or 0) then
				f.Model:PivotTo(CFrame.new(f.Pos + offset) * CFrame.Angles(0, f.Yaw + turn, 0) * CFrame.Angles(tilt, 0, roll))
			end
			if cast and (cast.Orb or cast.Ring) then
				local a = math.clamp((t - cast.Start) / math.max(0.05, cast.Until - cast.Start), 0, 1)
				local body = f.Model.PrimaryPart
				if cast.Orb and body then
					cast.Orb.CFrame = body.CFrame
				end
				if cast.Ring then
					local d = cast.Radius * (0.35 + 0.65 * TweenService:GetValue(a, Enum.EasingStyle.Back, Enum.EasingDirection.Out))
					cast.Ring.Size = Vector3.new(0.12, d, d)
					cast.Ring.CFrame = CFrame.new(f.Pos + offset * Vector3.new(1, 0, 1) + Vector3.new(0, 0.12, 0)) * CFrame.Angles(0, t * 3, math.rad(90))
					local decal = cast.Ring:FindFirstChildOfClass("Decal")
					if decal then
						decal.Transparency = 0.05 + 0.3 * math.sin(t * (10 + 14 * a)) ^ 2
					end
				end
			end
			-- Produção visível: faísca de energia subindo de tempos em tempos.
			if t >= f.NextSpark then
				f.NextSpark = t + 4 + math.random() * 4
				local top = f.Pos + Vector3.new(0, f.Height + 0.8, 0)
				Juice.burst(top, Theme.Energy, 5, "spark")
				if f.Model:GetAttribute("OwnerUserId") == localPlayer.UserId and (top - root.Position).Magnitude < 40 then
					Audio.playAt("Sparkle", top, { volume = 0.25, pitch = 1.4 })
				end
			end
		end
	end
end

local function knockFollowers(ownerId: number)
	for model, f in followers do
		if model:GetAttribute("OwnerUserId") == ownerId then
			f.Knock = 1
		end
	end
end

local function followerById(id: string?): Follower?
	if not id then
		return nil
	end
	for model, f in followers do
		if model:GetAttribute("CreatureId") == id then
			return f
		end
	end
	return nil
end

-- Fim da carga de poder: some com aura, círculo e luz (no impacto ou se o poder falhar).
local function endCast(f: Follower?, mine: boolean?)
	local cast = f and f.Cast
	if not f or not cast then
		return
	end
	f.Cast = { Start = cast.Start, Until = math.min(cast.Until, os.clock()), Heavy = cast.Heavy, Radius = cast.Radius }
	if cast.Banner then
		-- Balão do poder: estoura (cresce e some) no momento do golpe.
		local banner = cast.Banner
		local scale = banner:FindFirstChild("Pop", true) :: UIScale?
		if scale then
			TweenService:Create(scale, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.3 }):Play()
		end
		for _, item in banner:GetDescendants() do
			if item:IsA("TextLabel") then
				TweenService:Create(item, TweenInfo.new(0.3), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
			elseif item:IsA("Frame") then
				TweenService:Create(item, TweenInfo.new(0.3), { BackgroundTransparency = 1 }):Play()
			elseif item:IsA("UIStroke") then
				TweenService:Create(item, TweenInfo.new(0.3), { Transparency = 1 }):Play()
			end
		end
		task.delay(0.35, function()
			banner:Destroy()
		end)
	end
	if cast.Glow then
		local glow = cast.Glow
		TweenService:Create(glow, TweenInfo.new(0.25), { FillTransparency = 1, OutlineTransparency = 1 }):Play()
		task.delay(0.3, function()
			glow:Destroy()
		end)
	end
	for _, part in { cast.Orb, cast.Ring } do
		if part then
			local emitter = part:FindFirstChildOfClass("ParticleEmitter")
			if emitter then
				emitter.Enabled = false
			end
			TweenService:Create(part, TweenInfo.new(0.2), { Transparency = 1 }):Play()
			local decal = part:FindFirstChildOfClass("Decal")
			if decal then
				TweenService:Create(decal, TweenInfo.new(0.25), { Transparency = 1 }):Play()
			end
			task.delay(0.6, function()
				part:Destroy()
			end)
		end
	end
	if mine then
		Juice.fovOffset("SkillCast", nil)
	end
end

-- Carga de poder (SkillCast): a criatura recua, brilha, junta energia e mostra o nome do poder.
-- O golpe só sai no SkillUsed, depois da carga. Só visual.
local function castSkill(payload: any)
	local f = followerById(payload.CreatureId)
	if not f then
		return
	end
	local mine = payload.UserId == localPlayer.UserId
	local color = speciesColor(payload.Species)
	local heavy = payload.Slot == 2
	local windup = payload.Windup or 0.6
	local now = os.clock()
	endCast(f)
	local radius = math.max(5, f.Height * 1.9) * (if heavy then 1.35 else 1)
	-- Aura no corpo (realce que acende durante a carga).
	local glow = Instance.new("Highlight")
	glow.FillColor = color
	glow.OutlineColor = color:Lerp(Color3.new(1, 1, 1), 0.5)
	glow.FillTransparency = 1
	glow.OutlineTransparency = 1
	glow.DepthMode = Enum.HighlightDepthMode.Occluded
	glow.Parent = f.Model
	local fill = if heavy then 0.62 else 0.72
	local ramp = TweenService:Create(glow, TweenInfo.new(math.min(0.2, windup * 0.3), Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
		FillTransparency = fill,
		OutlineTransparency = 0,
	})
	ramp.Completed:Once(function()
		-- Pulsa cada vez mais rápido (sinal de que está quase saindo).
		if glow.Parent then
			TweenService:Create(glow, TweenInfo.new(0.12, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { FillTransparency = fill + 0.22 }):Play()
		end
	end)
	ramp:Play()
	-- Esfera invisível que segue o corpo: partículas entram nela (energia sendo puxada) e a luz cresce.
	local orb = Instance.new("Part")
	orb.Name = "SkillCharge"
	orb.Shape = Enum.PartType.Ball
	orb.Size = Vector3.one * math.max(4, f.Height * 1.8)
	orb.Transparency = 1
	orb.Anchored = true
	orb.CanCollide = false
	orb.CanQuery = false
	orb.CanTouch = false
	orb.CastShadow = false
	local body = f.Model.PrimaryPart
	orb.CFrame = if body then body.CFrame else CFrame.new(f.Pos)
	local pull = Instance.new("ParticleEmitter")
	pull.Texture = Juice.PFX.sparkle
	pull.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.35), color)
	pull.LightEmission = 1
	pull.Shape = Enum.ParticleEmitterShape.Sphere
	pull.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	pull.ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward
	pull.Rate = if heavy then 120 else 70
	pull.Lifetime = NumberRange.new(0.28, 0.4)
	pull.Speed = NumberRange.new(orb.Size.X * 1.1)
	pull.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(0.7, 0.55), NumberSequenceKeypoint.new(1, 0) })
	pull.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(0.4, 0), NumberSequenceKeypoint.new(1, 0.2) })
	pull.Parent = orb
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 14
	light.Brightness = 0
	light.Parent = orb
	TweenService:Create(light, TweenInfo.new(windup, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Brightness = if heavy then 6 else 4 }):Play()
	orb.Parent = Juice.folder()
	-- Círculo de carga no chão, girando e pulsando (cresce até o fim da carga).
	local ring = Instance.new("Part")
	ring.Name = "SkillRing"
	ring.Shape = Enum.PartType.Cylinder
	ring.Transparency = 1
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	ring.Size = Vector3.new(0.12, 1, 1)
	ring.CFrame = CFrame.new(f.Pos + Vector3.new(0, 0.12, 0)) * CFrame.Angles(0, 0, math.rad(90))
	local decal = Instance.new("Decal")
	-- Círculo mágico (POLYGON) na cor da espécie, brilhando acima da luz da cena.
	decal.Texture = Juice.PFX.ritual
	decal.Face = Enum.NormalId.Right
	decal.Color3 = Color3.new(color.R * 1.6, color.G * 1.6, color.B * 1.6)
	decal.Parent = ring
	ring.Parent = Juice.folder()
	-- Balão do poder em cima da criatura durante a carga: nome + barra enchendo. Todo mundo vê o que vem aí.
	local banner = Instance.new("BillboardGui")
	banner.Name = "SkillBanner"
	banner.Size = UDim2.fromOffset(if heavy then 250 else 210, if heavy then 62 else 52)
	banner.StudsOffsetWorldSpace = Vector3.new(0, f.Height * 0.55 + 2.6, 0)
	banner.AlwaysOnTop = false
	banner.LightInfluence = 0
	banner.MaxDistance = 140
	banner.Adornee = orb
	local pill = Instance.new("Frame")
	pill.AnchorPoint = Vector2.new(0.5, 0.5)
	pill.Position = UDim2.fromScale(0.5, 0.5)
	pill.Size = UDim2.fromScale(1, 1)
	pill.BackgroundColor3 = Color3.fromRGB(24, 22, 36)
	pill.BackgroundTransparency = 0.1
	pill.Parent = banner
	local pop = Instance.new("UIScale")
	pop.Name = "Pop"
	pop.Scale = 0.3
	pop.Parent = pill
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = pill
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = if heavy then 3 else 2.5
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = pill
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromScale(0.06, 0.08)
	label.Size = UDim2.fromScale(0.88, 0.6)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = color:Lerp(Color3.new(1, 1, 1), 0.45)
	label.TextStrokeTransparency = 0.4
	local name = Locale.t(`skill.{payload.Skill}`)
	label.Text = if heavy then `{string.upper(name)}!` else `{name}!`
	label.Parent = pill
	local track = Instance.new("Frame")
	track.AnchorPoint = Vector2.new(0.5, 0)
	track.Position = UDim2.fromScale(0.5, 0.72)
	track.Size = UDim2.fromScale(0.78, 0.13)
	track.BackgroundColor3 = Color3.fromRGB(60, 56, 80)
	track.BorderSizePixel = 0
	track.Parent = pill
	local trackCorner = Instance.new("UICorner")
	trackCorner.CornerRadius = UDim.new(1, 0)
	trackCorner.Parent = track
	local bar = Instance.new("Frame")
	bar.Size = UDim2.fromScale(0, 1)
	bar.BackgroundColor3 = color:Lerp(Color3.new(1, 1, 1), 0.2)
	bar.BorderSizePixel = 0
	bar.Parent = track
	trackCorner:Clone().Parent = bar
	banner.Parent = localPlayer:FindFirstChildOfClass("PlayerGui")
	local grow = TweenService:Create(pop, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.15 })
	grow.Completed:Once(function()
		TweenService:Create(pop, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end)
	grow:Play()
	TweenService:Create(bar, TweenInfo.new(windup, Enum.EasingStyle.Linear), { Size = UDim2.fromScale(1, 1) }):Play()
	f.Cast = { Start = now, Until = now + windup, Heavy = heavy, Orb = orb, Ring = ring, Glow = glow, Banner = banner, Radius = radius }
	Juice.burst(f.Pos + Vector3.new(0, 0.4, 0), color, if heavy then 14 else 8, "dust", 1.2)
	-- Som: grito da criatura + energia subindo (mais grave e forte no poder pesado).
	Audio.playAt("Roar", f.Pos, { volume = if heavy then 0.75 else 0.45, pitch = (if heavy then 1.05 else 1.45) + math.random() * 0.1 })
	Audio.playAt("Sparkle", f.Pos, { volume = 0.7, pitch = if heavy then 0.45 else 0.7 })
	if heavy then
		task.delay(windup * 0.45, function()
			if f.Cast and f.Cast.Orb == orb then
				Audio.playAt("CaptureStart", f.Pos, { volume = 0.55, pitch = 1.2 })
				Juice.burst(f.Pos + Vector3.new(0, f.Height * 0.5, 0), color, 2, "lightning", 1.2)
			end
		end)
	end
	if mine then
		-- Câmera abre um pouco para mostrar a carga; fecha com soco no impacto.
		Juice.fovOffset("SkillCast", if heavy then 6 else 3.5)
	end
	-- Segurança: se o impacto não chegar (luta acabou), limpa sozinho.
	task.delay(windup + 1, function()
		if f.Cast and f.Cast.Orb == orb then
			endCast(f, mine)
		end
	end)
end

local function fizzleSkill(payload: any)
	local f = followerById(payload.CreatureId)
	if f then
		Juice.burst(f.Pos + Vector3.new(0, f.Height * 0.5, 0), Color3.fromRGB(200, 200, 210), 10, "dust", 1)
		Audio.playAt("CaptureMiss", f.Pos, { volume = 0.4, pitch = 1.2 })
	end
	endCast(f, payload.UserId == localPlayer.UserId)
end

-- Projétil (bola neon) do ponto A ao B; chama onHit ao chegar.
local function projectile(from: Vector3, to: Vector3, color: Color3, size: number, duration: number, onHit: (() -> ())?)
	local ball = Instance.new("Part")
	ball.Shape = Enum.PartType.Ball
	ball.Anchored = true
	ball.CanCollide = false
	ball.CanQuery = false
	ball.CanTouch = false
	ball.CastShadow = false
	ball.Material = Enum.Material.Neon
	ball.Color = color
	ball.Size = Vector3.one * size
	ball.Position = from
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 10
	light.Brightness = 2.5
	light.Parent = ball
	-- Rastro + faíscas: o projétil deixa um risco de luz no ar.
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, size * 0.35, 0)
	a0.Parent = ball
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -size * 0.35, 0)
	a1.Parent = ball
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = 0.22
	trail.LightEmission = 1
	trail.FaceCamera = true
	trail.Color = ColorSequence.new(Color3.new(1, 1, 1), color)
	trail.Transparency = NumberSequence.new(0, 1)
	trail.WidthScale = NumberSequence.new(1, 0)
	trail.Parent = ball
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = "rbxassetid://9997556038"
	sparks.Color = ColorSequence.new(color)
	sparks.LightEmission = 1
	sparks.Rate = 60
	sparks.Lifetime = NumberRange.new(0.2, 0.35)
	sparks.Speed = NumberRange.new(1, 3)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Size = NumberSequence.new(size * 0.4, 0)
	sparks.Parent = ball
	ball.Parent = Juice.folder()
	local mid = from:Lerp(to, 0.5) + Vector3.new(0, (to - from).Magnitude * 0.15, 0)
	local start = os.clock()
	local conn: RBXScriptConnection
	conn = RunService.PreRender:Connect(function()
		local a = math.min(1, (os.clock() - start) / duration)
		-- Curva de Bézier quadrática: arco bonito.
		local p = from:Lerp(mid, a):Lerp(mid:Lerp(to, a), a)
		ball.Position = p
		if a >= 1 then
			conn:Disconnect()
			-- Deixa o rastro terminar antes de sumir.
			ball.Transparency = 1
			light.Enabled = false
			sparks.Enabled = false
			task.delay(0.3, function()
				ball:Destroy()
			end)
			if onHit then
				onHit()
			end
		end
	end)
end

local function damageText(position: Vector3, amount: number, crit: boolean, big: boolean?)
	if amount <= 0 then
		return
	end
	local size = if big then 60 elseif crit then 46 else 34
	Juice.worldText(position, if crit then `{amount}!` else tostring(amount), if crit or big then Theme.Gold else Color3.new(1, 1, 1), size)
end

-- Poderes com efeito visual próprio abaixo; os demais caem no efeito do seu tipo (Strategy).
local SKILL_VFX = { Bolt = true, Burst = true, Dash = true, Heal = true, Shield = true, Nova = true, Barrage = true, Rush = true }
local KIND_VFX = { Projectile = "Bolt", Area = "Burst", Dash = "Dash", Heal = "Heal", Shield = "Shield" }

local function playSkill(payload: any)
	local wild = wildBySpawn[payload.SpawnId]
	local f = followerById(payload.CreatureId)
	local mine = payload.UserId == localPlayer.UserId
	local color = speciesColor(payload.Species)
	local skill = payload.Skill
	if not SKILL_VFX[skill] then
		skill = KIND_VFX[payload.Kind] or skill
	end
	local from = if f then f.Pos + Vector3.new(0, f.Height * 0.7, 0) else nil
	local ext = if wild then wild.Model:GetExtentsSize() else Vector3.one
	local tpos = if wild then wild.Base.Position + Vector3.new(0, ext.Y * 0.5, 0) else nil
	endCast(f, mine)
	if mine then
		Juice.fovPunch(if payload.Slot == 2 then -8 else -4, 0.3)
	end
	local function impact(scale: number)
		if not wild or not tpos then
			return
		end
		-- Hit-stop: atacante e alvo congelam um instante para o golpe "pesar".
		local stop = os.clock() + 0.05 + 0.035 * scale
		wild.HitStop = stop
		if f then
			f.HitStop = stop
		end
		wild.Impulse = math.max(wild.Impulse, 0.8 * scale)
		wild.Spin += 0.4 * scale
		Juice.impact(tpos, color, 0.8 + scale * 0.45)
		flashModel(wild.Model, Color3.new(1, 1, 1), 0.7, 0.2)
		if from then
			local push = Vector3.new(tpos.X - from.X, 0, tpos.Z - from.Z)
			if push.Magnitude > 0.01 then
				wild.Knock += push.Unit * (0.8 * scale)
			end
		end
		Audio.playAt("Hit", tpos, { volume = 0.6, pitch = 1.05 - scale * 0.1 })
		damageText(tpos + Vector3.new(0, ext.Y * 0.6 + 1, 0), payload.Damage, payload.Crit, scale >= 2)
		Audio.playAt("CaptureHit", tpos, { volume = 0.5 + 0.2 * scale, pitch = 0.9 - 0.1 * scale + math.random() * 0.1 })
		if mine then
			Juice.shake(0.1 * scale)
			if scale >= 1.5 then
				Feedback.pulse(true)
				Juice.fovPunch(-3, 0.26)
				Juice.burst(tpos, color, 9, "star", 1.25)
			end
		end
	end
	if skill == "Bolt" and from and tpos then
		if f then
			f.JumpT, f.JumpH = 0, 1
		end
		Audio.playAt("LassoThrow", from, { volume = 0.5, pitch = 1.3 })
		projectile(from, tpos, color, 1.4, 0.28, function()
			impact(1)
		end)
	elseif skill == "Burst" and f and tpos then
		f.JumpT, f.JumpH = 0, 2
		task.delay(0.3, function()
			if wild then
				Juice.groundBreak(wild.Base.Position, color, wild.Radius + 6)
			end
			impact(1.3)
		end)
	elseif skill == "Dash" and f then
		f.Dash = 1.6
		task.delay(0.15, function()
			impact(1.2)
		end)
	elseif skill == "Heal" and f then
		local top = f.Pos + Vector3.new(0, f.Height + 1, 0)
		local green = Color3.fromRGB(120, 255, 140)
		Juice.burst(f.Pos + Vector3.new(0, 1, 0), green, 18, "specs", 1.4)
		Juice.burst(top, green, 1, "energy", 1.2)
		Juice.burst(top, green, 22, "spark")
		Juice.shockwave(f.Pos, Color3.fromRGB(120, 255, 140), 6)
		Juice.worldText(top + Vector3.new(0, 1, 0), `+{payload.Healed}`, Color3.fromRGB(120, 255, 140), 40)
		Audio.playAt("Sparkle", top, { volume = 0.7, pitch = 1.2 })
	elseif skill == "Shield" then
		local owner = Players:GetPlayerByUserId(payload.UserId)
		local hrp = owner and owner.Character and owner.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if hrp then
			local bubble = Instance.new("Part")
			bubble.Shape = Enum.PartType.Ball
			bubble.Size = Vector3.one * 9
			bubble.Material = Enum.Material.ForceField
			bubble.Color = color
			bubble.CanCollide = false
			bubble.CanQuery = false
			bubble.CanTouch = false
			bubble.Massless = true
			bubble.CastShadow = false
			bubble.CFrame = hrp.CFrame
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = hrp
			weld.Part1 = bubble
			weld.Parent = bubble
			bubble.Parent = Juice.folder()
			-- Bolha surge com estalo e some encolhendo.
			bubble.Size = Vector3.one * 2
			TweenService:Create(bubble, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Size = Vector3.one * 9 }):Play()
			Juice.burst(hrp.Position, color, 1, "energy", 1.6)
			Juice.burst(hrp.Position, color, 14, "specs", 1.2)
			task.delay(payload.Shield or 5, function()
				local shrink = TweenService:Create(bubble, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Size = Vector3.one * 0.5 })
				shrink.Completed:Once(function()
					bubble:Destroy()
				end)
				shrink:Play()
			end)
			Audio.playAt("Equip", hrp.Position, { volume = 0.6, pitch = 0.8 })
		end
		if f then
			f.JumpT, f.JumpH = 0, 1
		end
		task.delay(0.2, function()
			impact(0.8)
		end)
	elseif skill == "Nova" and f and wild then
		f.JumpT, f.JumpH = 0, 5
		if mine then
			Juice.fovPunch(-10, 0.5)
		end
		task.delay(0.45, function()
			local ground = wild.Base.Position
			Juice.pillar(ground, color)
			Juice.groundBreak(ground, color, wild.Radius + 12)
			Juice.burst(ground + Vector3.new(0, 2, 0), color, 30, "star")
			Juice.burst(ground + Vector3.new(0, 4, 0), color, 2, "lightning", 2)
			impact(2.5)
			Audio.playAt("CollectBig", ground, { volume = 0.8, pitch = 0.7 })
			if mine then
				Juice.flash(color, 0.35)
				Juice.shake(0.6)
			end
		end)
	elseif skill == "Barrage" and from and tpos then
		local hits = 5
		for i = 1, hits do
			task.delay((i - 1) * 0.09, function()
				local jitter = Vector3.new(math.random(-15, 15) / 10, math.random(0, 15) / 10, math.random(-15, 15) / 10)
				projectile(from, tpos + jitter, color, 1, 0.25, function()
					if wild then
						wild.Impulse = math.max(wild.Impulse, 0.6)
						Juice.burst(tpos + jitter, color, 6, "spark")
					end
					if i == hits then
						if wild then
							Juice.shockwave(wild.Base.Position, color, wild.Radius + 10)
						end
						impact(2.2)
						if mine then
							Juice.flash(color, 0.25)
						end
					end
				end)
			end)
		end
		if f then
			f.JumpT, f.JumpH = 0, 1.5
		end
	elseif skill == "Rush" and f then
		for i = 1, 3 do
			task.delay((i - 1) * 0.22, function()
				f.Dash = 1.8
				if wild and tpos then
					Juice.burst(tpos, color, 8, "spark")
					wild.Impulse = math.max(wild.Impulse, 1)
				end
				if mine then
					Juice.shake(0.15)
				end
			end)
		end
		task.delay(0.7, function()
			if wild then
				Juice.groundBreak(wild.Base.Position, color, wild.Radius + 9)
			end
			impact(2.4)
			if mine then
				Juice.flash(color, 0.3)
				Juice.shake(0.5)
			end
		end)
	else
		impact(1)
	end
end

local slamCircles: { [string]: { Ring: BasePart, Fill: BasePart } } = {}

local function clearSlam(spawnId: string)
	local c = slamCircles[spawnId]
	if c then
		slamCircles[spawnId] = nil
		local wild = wildBySpawn[spawnId]
		if wild then wild.ChargeUntil = 0 end
		c.Ring:Destroy()
		c.Fill:Destroy()
	end
end

local function slamCharge(payload: any)
	clearSlam(payload.SpawnId)
	payload.Delay = math.max(0.05, payload.Impact - workspace:GetServerTimeNow())
	local function disk(name: string, transparency: number, height: number): BasePart
		local p = Instance.new("Part")
		p.Name = name
		p.Shape = Enum.PartType.Cylinder
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.Neon
		p.Color = if payload.Heavy then Color3.fromRGB(255, 42, 112) else Color3.fromRGB(255, 91, 42)
		p.Transparency = transparency
		p.Size = Vector3.new(height, payload.Radius * 2, payload.Radius * 2)
		p.CFrame = CFrame.new(payload.Position + Vector3.new(0, 0.12, 0)) * CFrame.Angles(0, 0, math.rad(90))
		p.Parent = Juice.folder()
		return p
	end
	-- Aviso no chão: área clara + preenchimento crescendo (fica pronto quando o golpe cai).
	local ring = disk("SlamRing", 0.78, 0.15)
	for i = 1, 24 do
		local tickMark = Instance.new("Part")
		tickMark.Anchored = true
		tickMark.CanCollide = false
		tickMark.CanTouch = false
		tickMark.CanQuery = false
		tickMark.CastShadow = false
		tickMark.Material = Enum.Material.Neon
		tickMark.Color = ring.Color:Lerp(Color3.new(1, 1, 1), 0.35)
		tickMark.Size = Vector3.new(payload.Radius * 0.21, 0.16, 0.24)
		tickMark.CFrame = CFrame.new(payload.Position) * CFrame.Angles(0, i * math.pi / 12, 0) * CFrame.new(0, 0.22, -payload.Radius)
		tickMark.Parent = ring
	end
	local fill = disk("SlamFill", 0.45, 0.2)
	fill.Size = Vector3.new(0.2, 0.2, 0.2)
	TweenService:Create(fill, TweenInfo.new(payload.Delay, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = Vector3.new(0.2, payload.Radius * 2, payload.Radius * 2) }):Play()
	TweenService:Create(ring, TweenInfo.new(0.3, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Transparency = 0.55 }):Play()
	slamCircles[payload.SpawnId] = { Ring = ring, Fill = fill }
	local wild = wildBySpawn[payload.SpawnId]
	if wild then
		-- Carregando: agacha, treme e pisca vermelho até soltar o golpe.
		wild.ChargeUntil = os.clock() + payload.Delay
		local model = wild.Model
		task.spawn(function()
			local stop = os.clock() + payload.Delay
			while os.clock() < stop and model.Parent and ring.Parent do
				flashModel(model, Color3.fromRGB(255, 60, 50), 0.55, 0.25)
				Juice.burst(wild.Base.Position + Vector3.new(0, 1, 0), Color3.fromRGB(255, 90, 60), 3, "energy", 0.7)
				task.wait(0.28)
			end
		end)
		Audio.playAt("Roar", wild.Base.Position, { volume = 0.5, pitch = 1.6 })
		-- Arremesso: perto do fim da carga ele lança uma bola de energia que cai no círculo na hora do dano.
		local FLIGHT = math.min(0.45, payload.Delay)
		task.delay(math.max(0, payload.Delay - FLIGHT), function()
			if not model.Parent or not ring.Parent then
				return
			end
			local _, ext = model:GetBoundingBox()
			local from = wild.Base.Position + Vector3.new(0, ext.Y * 0.8, 0)
			wild.Impulse = math.max(wild.Impulse, 1.2)
			Juice.burst(from, Color3.fromRGB(255, 110, 70), 1, "energy", 1.2)
			Audio.playAt("LassoThrow", from, { volume = 0.6, pitch = 0.7 })
			projectile(from, payload.Position + Vector3.new(0, 0.5, 0), Color3.fromRGB(255, 110, 70), 1.8, FLIGHT, nil)
		end)
	end
	if payload.UserId == localPlayer.UserId then
		Audio.play("Notify", { pitch = 0.7, volume = 0.6 })
	end
end

local function slamImpact(payload: any)
	clearSlam(payload.SpawnId)
	local pos: Vector3 = payload.Position
	local wild = wildBySpawn[payload.SpawnId]
	if wild then
		-- Golpe solto: ele se estica para frente (a bola de energia já caiu no círculo).
		wild.ChargeUntil = 0
		wild.Impulse = math.max(wild.Impulse, 0.8)
	end
	Juice.groundBreak(pos, Color3.fromRGB(255, 90, 70), payload.Radius + 2)
	Juice.impact(pos + Vector3.new(0, 1, 0), Color3.fromRGB(255, 120, 80), 1.1)
	Audio.playAt("Hit", pos, { volume = 0.8, pitch = 0.55 })
	local mine = payload.UserId == localPlayer.UserId
	if payload.Hit then
		knockFollowers(payload.UserId)
		if mine then
			Feedback.pulse(true)
			Juice.shake(0.45)
			Juice.flash(Theme.Bad, 0.3)
			Audio.play("CaptureMiss", { volume = 0.7, pitch = 0.7 })
			local owner = localPlayer.Character
			local hrp = owner and owner:FindFirstChild("HumanoidRootPart") :: BasePart?
			if hrp then
				Juice.worldText(hrp.Position + Vector3.new(0, 4, 0), `-{payload.Damage}`, Theme.Bad, 44)
			end
		end
	elseif payload.Blocked then
		Juice.burst(pos + Vector3.new(0, 2, 0), Theme.Energy, 20, "spark")
		if mine then
			Juice.worldText(pos + Vector3.new(0, 4, 0), Locale.t("battle.blocked"), Theme.Energy, 40)
			Audio.play("Purchase", { volume = 0.5, pitch = 1.3 })
		end
	elseif mine then
		Audio.play("Sparkle", { volume = 0.55, pitch = 1.4 })
		Juice.worldText(pos + Vector3.yAxis * 3, Locale.t("battle.dodge"), Theme.Energy, 34)
		Feedback.pulse(false)
	end
end


local function onFx(name: string, payload: any)
	if name == "CaptureSuccess" then
		if payload.UserId == localPlayer.UserId or not payload.Position then
			return -- o próprio jogador já tem a celebração completa no CaptureController
		end
		local color = Config.Rarities[payload.Rarity].Color
		Juice.burst(payload.Position + Vector3.new(0, 2, 0), color, 24, "star")
		Juice.shockwave(payload.Position, color, 8)
		Audio.playAt("CaptureSuccess", payload.Position, { volume = 0.5 })
	elseif name == "Foraged" then
		-- Colheita pessoal: farfalhar, "+N" e o fruto voa para a fileira de comida do HUD.
		local item = Config.Food.ById[payload.FoodId]
		local pos: Vector3 = payload.Position
		if not item or not pos then
			return
		end
		Audio.playAt("Foliage", pos, { volume = 0.8 })
		Audio.play("Collect", { pitch = 1.2 })
		Juice.burst(pos, Color3.fromRGB(120, 200, 90), 12, "spark")
		Juice.burst(pos + Vector3.new(0, 1, 0), item.Color, 10, "star")
		local stars = string.rep("★", item.Quality)
		Juice.worldText(pos + Vector3.new(0, 2.5, 0), `+{payload.Amount} {item.Icon} {Locale.t("food." .. item.Id)} {stars}`, item.Color, 40)
		if item.Quality >= 3 then
			Audio.play("RareReveal", { volume = 0.6, pitch = 1.2 })
			Juice.flash(item.Color, 0.15)
		end
		local hud = localPlayer.PlayerGui:FindFirstChild("HUD")
		local chip = hud and hud:FindFirstChild(item.Type, true) :: GuiObject?
		local from = Juice.toScreen(pos)
		if chip and from then
			Juice.flyToGui(from, chip, payload.Amount, item.Color, function()
				Audio.play("UiHover", { pitch = 1.3 })
			end)
		end
		local ForageController = require(script.Parent.ForageController) :: any
		ForageController.harvested(payload.Id, payload.ReadyAt)
	elseif name == "BushRustle" then
		local ForageController = require(script.Parent.ForageController) :: any
		ForageController.rustle(payload.Id)
	elseif name == "FoodReaction" then
		-- Reação à comida oferecida (todos veem): adora = corações; normal = mastiga; não gosta = careta.
		local wild = wildBySpawn[payload.SpawnId]
		if not wild then
			return
		end
		local item = Config.Food.ById[payload.FoodId]
		local top = wild.Base.Position + Vector3.new(0, wild.Model:GetExtentsSize().Y + 1.5, 0)
		local foodName = if item then Locale.t("food." .. item.Id) else ""
		local mine = payload.UserId == localPlayer.UserId
		if payload.Taste == "Love" then
			wild.Impulse = 2.2
			Juice.burst(top, Color3.fromRGB(255, 110, 150), 24, "star")
			Juice.worldText(top, "❤ " .. Locale.t("taste.react.Love", { food = foodName }), Color3.fromRGB(255, 130, 170), 48)
			Audio.playAt("RareReveal", top, { volume = 0.6, pitch = 1.3 })
			if mine then
				Juice.flash(Color3.fromRGB(255, 150, 190), 0.15)
			end
		elseif payload.Taste == "Dislike" then
			wild.Spin += math.pi * 0.5
			wild.Rage = os.clock() + 0.6
			Juice.burst(top, Color3.fromRGB(150, 220, 110), 14, "smoke")
			Juice.worldText(top, "✖ " .. Locale.t("taste.react.Dislike", { food = foodName }), Color3.fromRGB(160, 230, 120), 44)
			Audio.playAt("CaptureFail", top, { volume = 0.6, pitch = 1.2 })
		else
			wild.Impulse = 0.8
			Juice.worldText(top, Locale.t("taste.react.Like", { food = foodName }), Color3.fromRGB(230, 230, 240), 38)
			Audio.playAt("UiClick", top, { volume = 0.6, pitch = 0.8 })
		end
	elseif name == "Taunted" then
		local wild = wildBySpawn[payload.SpawnId]
		if not wild then
			return
		end
		local windup = payload.Windup or 0.7
		wild.Rage = os.clock() + windup
		wild.Impulse = 1.5
		local top = wild.Base.Position + Vector3.new(0, wild.Model:GetExtentsSize().Y + 1, 0)
		Juice.worldText(top, "!", Color3.fromRGB(255, 70, 60), 70)
		Juice.burst(top, Color3.fromRGB(255, 90, 70), 14, "spark")
		Juice.burst(wild.Base.Position + Vector3.new(0, 1, 0), Color3.fromRGB(240, 240, 240), 8, "smoke")
		Audio.playAt("CaptureFail", wild.Base.Position, { volume = 0.8, pitch = 0.55 }) -- rugido
		if payload.UserId == localPlayer.UserId then
			Juice.shake(0.12)
		end
	elseif name == "WildRush" then
		local wild = wildBySpawn[payload.SpawnId]
		if not wild then
			return
		end
		Audio.playAt("Sprint", wild.Base.Position, { volume = 0.8, pitch = 0.8 })
		Juice.shockwave(wild.Base.Position, Color3.fromRGB(205, 185, 150), wild.Radius + 4)
		if payload.UserId == localPlayer.UserId then
			Juice.fovPunch(6, payload.Duration or 0.5)
			Juice.shake(0.2)
		end
	elseif name == "BattleStarted" then
		local wild = wildBySpawn[payload.SpawnId]
		if not wild then
			return
		end
		wild.Impulse = 2
		wild.Spin += math.pi * 2
		local pos = wild.Base.Position
		Juice.shockwave(pos, Color3.fromRGB(255, 120, 80), wild.Radius + 6)
		local mine = payload.UserId == localPlayer.UserId
		if mine then
			Audio.play("CaptureStart", { pitch = 0.85 })
			Juice.fovPunch(-6, 0.4)
			Juice.shake(0.15)
		end
		-- Provocado: o líder salta para a frente do dono e segura a chegada do monstro.
		local f = payload.Taunted and followerById(payload.CreatureId)
		local owner = Players:GetPlayerByUserId(payload.UserId)
		local char = owner and owner.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if f and hrp then
			local guard = hrp.Position:Lerp(pos, 0.45)
			f.Pos = Vector3.new(guard.X, f.Pos.Y, guard.Z)
			f.JumpT = 0
			f.JumpH = 4
			local top = f.Pos + Vector3.new(0, f.Height + 1, 0)
			Juice.burst(top, Theme.Gold, 18, "spark")
			Juice.shockwave(f.Pos, Theme.Gold, 7)
			Juice.burst(f.Pos + Vector3.new(0, 0.5, 0), Color3.fromRGB(205, 185, 150), 12, "smoke")
			Audio.playAt("CaptureHit", f.Pos, { volume = 0.8, pitch = 0.6 })
			if mine then
				Juice.shake(0.35)
				Juice.fovPunch(-8, 0.5)
				Juice.flash(Theme.Gold, 0.15)
			end
		end
	elseif name == "BattleHit" then
		local wild = wildBySpawn[payload.SpawnId]
		if not wild then
			return
		end
		local _, ext = wild.Model:GetBoundingBox()
		local top = wild.Base.Position + Vector3.new(math.random(-10, 10) / 10, ext.Y + 0.5, math.random(-10, 10) / 10)
		local crit = payload.Crit == true
		Juice.worldText(top, if crit then `{payload.Damage}!` else tostring(payload.Damage), if crit then Theme.Gold else Color3.new(1, 1, 1), if crit then 46 else 30)
		wild.Impulse = math.max(wild.Impulse, if crit then 0.9 else 0.4)
		Juice.burst(wild.Base.Position + Vector3.new(0, ext.Y * 0.5, 0), if crit then Theme.Gold else Theme.Energy, if crit then 10 else 4, "spark")
		if crit then
			Juice.impact(wild.Base.Position + Vector3.new(0, ext.Y * 0.5, 0), Theme.Gold, 1)
			flashModel(wild.Model, Theme.Gold, 0.6, 0.2)
		end
		Audio.playAt("CaptureHit", wild.Base.Position, { volume = if crit then 0.6 else 0.3, pitch = if crit then 1.25 else 0.8 + math.random() * 0.2 })
		if crit then
			Juice.shake(0.12)
		end
	elseif name == "SpellConfirmed" then
		local wild = wildBySpawn[payload.SpawnId]
		if wild and wild.Model.Parent then
			Feedback.confirm(false)
			local top = wild.Base.Position + Vector3.yAxis * (wild.Model:GetExtentsSize().Y + 1)
			Juice.worldText(top, `✦ {payload.Damage}`, Color3.fromRGB(210, 190, 255), 38)
		end
	elseif name == "SpellCast" then
		-- Faísca Arcana (projétil mirado): sai da mão em linha reta na direção da mira.
		-- Acertou (servidor decidiu): explode no monstro. Errou: some no fim do alcance ou no chão.
		local caster = Players:GetPlayerByUserId(payload.UserId)
		local char = caster and caster.Character
		local hand = char and (char:FindFirstChild("RightHand") or char:FindFirstChild("Right Arm")) :: BasePart?
		local dir: Vector3 = payload.Dir
		local origin: Vector3 = if hand then hand.Position else payload.Origin
		local wild = wildBySpawn[payload.SpawnId]
		local mine = payload.UserId == localPlayer.UserId
		if char and not mine then Feedback.cast(char, dir, false) end
		local ARCANE = Color3.fromRGB(170, 140, 255)
		local distance = payload.Distance or 80
		local endPoint = payload.Origin + dir * distance
		if not payload.Hit then
			-- Visual: para no chão/obstáculo se bater antes.
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			params.FilterDescendantsInstances = { char :: Instance, workspace:FindFirstChild("Followers") or workspace.Terrain, Juice.folder() }
			local hit = workspace:Raycast(origin, dir * distance, params)
			if hit then
				endPoint = hit.Position
			end
		end
		Juice.burst(origin, ARCANE, 1, "energy", 0.7)
		Juice.burst(origin, Color3.new(1, 1, 1), 1, "flash", 0.5)
		Audio.playAt("LassoThrow", origin, { volume = 0.6, pitch = 1.6 })
		Audio.playAt("Sparkle", origin, { volume = 0.6, pitch = 0.75 })

		local orb = Instance.new("Part")
		orb.Shape = Enum.PartType.Ball
		orb.Size = Vector3.one * 0.85
		orb.Material = Enum.Material.Neon
		orb.Color = ARCANE:Lerp(Color3.new(1, 1, 1), 0.72)
		orb.Anchored = true
		orb.CanCollide = false
		orb.CanQuery = false
		orb.CanTouch = false
		orb.CastShadow = false
		orb.CFrame = CFrame.new(origin)
		local a0 = Instance.new("Attachment")
		a0.Position = Vector3.new(0, 0.35, 0)
		a0.Parent = orb
		local a1 = Instance.new("Attachment")
		a1.Position = Vector3.new(0, -0.35, 0)
		a1.Parent = orb
		local trail = Instance.new("Trail")
		trail.Attachment0 = a0
		trail.Attachment1 = a1
		trail.Lifetime = 0.2
		trail.LightEmission = 1
		trail.FaceCamera = true
		trail.Color = ColorSequence.new(Color3.new(1, 1, 1), ARCANE)
		trail.Transparency = NumberSequence.new(0, 1)
		trail.WidthScale = NumberSequence.new(1, 0)
		trail.Parent = orb
		local light = Instance.new("PointLight")
		light.Color = ARCANE
		light.Range = 12
		light.Brightness = 3
		light.Parent = orb
		local sparks = Instance.new("ParticleEmitter")
		sparks.Texture = "rbxassetid://9997556038"
		sparks.Color = ColorSequence.new(ARCANE)
		sparks.LightEmission = 1
		sparks.Rate = 90
		sparks.Lifetime = NumberRange.new(0.15, 0.35)
		sparks.Speed = NumberRange.new(1, 3)
		sparks.SpreadAngle = Vector2.new(180, 180)
		sparks.Size = NumberSequence.new(0.4, 0)
		sparks.Parent = orb
		orb.Parent = Juice.folder()
		local start = os.clock()
		local duration = math.max(0.05, (endPoint - origin).Magnitude / (payload.Speed or 140))
		local conn
		conn = RunService.PreRender:Connect(function()
			local a = math.clamp((os.clock() - start) / duration, 0, 1)
			local point = origin:Lerp(endPoint, a)
			orb.CFrame = CFrame.lookAlong(point, dir)
			if a < 1 then
				return
			end
			conn:Disconnect()
			sparks.Enabled = false
			orb.Transparency = 1
			light.Enabled = false
			task.delay(0.3, function()
				orb:Destroy()
			end)
			if payload.Hit and wild and wild.Model.Parent then
				local crit = payload.Crit == true
				local at = endPoint
				Juice.impact(at, ARCANE, if crit then 1.5 else 1.1)
				Juice.burst(at, ARCANE, 1, "lightning", if crit then 1.4 else 1)
				Juice.burst(at, Color3.new(1, 1, 1), 12, "star", 0.8)
				Juice.shockwave(wild.Base.Position, ARCANE, wild.Radius + 5)
				flashModel(wild.Model, Color3.fromRGB(220, 200, 255), 0.75, 0.25)
				wild.Impulse = math.max(wild.Impulse, 0.8)
				Audio.playAt("CaptureHit", at, { volume = 0.8, pitch = if crit then 1.3 else 1.05 })
				Audio.playAt("Hit", at, { volume = 0.5, pitch = 1.2 })
				if mine then
					Juice.shake(if crit then 0.3 else 0.15)
				end
			else
				-- Errou: a faísca se desfaz.
				Juice.burst(endPoint, ARCANE, 8, "specs", 0.8)
				Juice.burst(endPoint, Color3.fromRGB(200, 190, 230), 3, "dust", 0.6)
				Audio.playAt("CaptureMiss", endPoint, { volume = 0.35, pitch = 1.4 })
				if mine then
					Juice.worldText(endPoint + Vector3.new(0, 2, 0), Locale.t("battle.miss"), Color3.fromRGB(200, 200, 220), 30)
				end
			end
		end)
	elseif name == "SkillCast" then
		castSkill(payload)
	elseif name == "SkillFizzled" then
		fizzleSkill(payload)
	elseif name == "SkillUsed" then
		playSkill(payload)
	elseif name == "ChargeCancelled" then
		clearSlam(payload.SpawnId)
	elseif name == "WildCharge" then
		slamCharge(payload)
	elseif name == "WildImpact" then
		slamImpact(payload)
	elseif name == "CreatureFainted" then
		local f = followerById(payload.CreatureId)
		if f then
			f.JumpT, f.JumpH = 0, 1.2
			f.Faint = os.clock()
			flashModel(f.Model, Color3.fromRGB(180, 180, 200), 0.8, 0.6)
			Juice.burst(f.Pos + Vector3.new(0, 1.5, 0), Color3.fromRGB(220, 220, 230), 10, "smoke")
			Juice.burst(f.Pos + Vector3.new(0, f.Height + 1, 0), Theme.Gold, 8, "star", 0.7)
			if payload.UserId == localPlayer.UserId then
				local NotifyController = require(script.Parent.NotifyController) :: any
				NotifyController.show(Locale.t("n.fainted", { name = f.Model:GetAttribute("Species") or "?" }), "error")
				Audio.play("CaptureFail", { volume = 0.6 })
			end
		end
	elseif name == "CreatureSwapped" then
		local f = followerById(payload.CreatureId)
		if f then
			f.JumpT, f.JumpH = 0, 2
			Juice.burst(f.Pos + Vector3.new(0, 2, 0), Theme.Gold, 16, "spark")
			Juice.shockwave(f.Pos, Theme.Gold, 5)
		end
	elseif name == "WildSlam" then
		local wild = wildBySpawn[payload.SpawnId]
		if not wild then
			return
		end
		wild.Impulse = 2.6
		local pos = wild.Base.Position
		task.delay(0.28, function()
			Juice.shockwave(pos, Color3.fromRGB(230, 200, 160), wild.Radius + 7)
			Juice.burst(pos + Vector3.new(0, 0.5, 0), Color3.fromRGB(200, 180, 150), 10, "smoke")
			knockFollowers(payload.UserId)
			if payload.UserId == localPlayer.UserId then
				Juice.shake(0.3)
				Audio.playAt("CaptureMiss", pos, { volume = 0.5, pitch = 0.7 })
			end
		end)
	elseif name == "Stunned" then
		clearSlam(payload.SpawnId)
		local wild = wildBySpawn[payload.SpawnId]
		if not wild then
			return
		end
		wild.Spin += math.pi * 3
		local _, ext = wild.Model:GetBoundingBox()
		local pos = wild.Base.Position + Vector3.new(0, ext.Y, 0)
		Juice.burst(pos, Theme.Gold, 24, "star")
		Juice.shockwave(wild.Base.Position, Theme.Gold, wild.Radius + 8)
		if payload.UserId == localPlayer.UserId then
			Audio.play("RareReveal", { volume = 0.7, pitch = 1.15 })
			Juice.flash(Theme.Gold, 0.25)
			Juice.fovPunch(-8, 0.6)
		end
	elseif name == "Recovered" then
		local wild = wildBySpawn[payload.SpawnId]
		if wild then
			wild.Impulse = 2
			Juice.burst(wild.Base.Position + Vector3.new(0, 2, 0), Color3.fromRGB(120, 255, 140), 16, "spark")
		end
		clearSlam(payload.SpawnId)
	elseif name == "Defeated" then
		local pos: Vector3? = payload.Position
		if not pos then
			return
		end
		-- Vitória: o time do dono comemora pulando e soltando estrelas, um depois do outro.
		local n = 0
		for model, fl in followers do
			if model:GetAttribute("OwnerUserId") == payload.UserId then
				n += 1
				task.delay(0.15 * n, function()
					fl.JumpT, fl.JumpH = 0, 3.5
					Juice.burst(fl.Pos + Vector3.new(0, fl.Height + 1, 0), Theme.Gold, 10, "star", 0.8)
				end)
			end
		end
		local color = if Config.Rarities[payload.Rarity] then Config.Rarities[payload.Rarity].Color else Theme.Energy
		Juice.burst(pos + Vector3.new(0, 1.5, 0), Color3.fromRGB(235, 235, 235), 18, "smoke")
		Juice.burst(pos + Vector3.new(0, 2, 0), color, 26, "star")
		Juice.shockwave(pos, Theme.Gold, 12)
		if payload.UserId == localPlayer.UserId then
			local HudController = require(script.Parent.HudController) :: any
			Audio.play("CollectBig")
			Juice.shake(0.35)
			Juice.worldText(pos + Vector3.new(0, 4, 0), `+{Format.number(payload.Amount)} {Locale.t("hud.gold")}`, Theme.Gold, 52)
			local screen = Juice.toScreen(pos + Vector3.new(0, 2, 0))
			local target = HudController.GoldTarget
			if screen and target then
				local count = math.clamp(math.floor(payload.Amount / 8) + 5, 6, 18)
				local per = payload.Amount / count
				HudController.holdGold(payload.Amount)
				Juice.flyToGui(screen, target, count, Theme.Gold, function(i)
					Audio.play("UiHover", { pitch = 1.2 + i * 0.05, volume = 0.6 })
					HudController.releaseGold(per)
				end)
			end
		else
			Audio.playAt("Collect", pos, { volume = 0.5 })
		end
	elseif name == "BattleEnded" then
		clearSlam(payload.SpawnId)
		if payload.Reason == "Leash" then
			local NotifyController = require(script.Parent.NotifyController) :: any
			NotifyController.show(Locale.t("n.leash"), "error")
		end
	elseif name == "RareCatch" then
		local rarity = Config.Rarities[payload.Rarity]
		local mutation = payload.Mutation ~= "Normal" and Config.Variants.MutationById[payload.Mutation] or nil
		local color = if mutation then mutation.UiColor elseif rarity then rarity.Color else Theme.Gold
		local mine = payload.UserId == localPlayer.UserId
		local bits = { payload.Species, Locale.t(`rarity.{payload.Rarity}`) }
		if payload.Mutation ~= "Normal" then
			table.insert(bits, Locale.t(`mut.{payload.Mutation}`))
		end
		local creature = table.concat(bits, " • ")
		if payload.Position then
			rareBeam(payload.Position, color)
			Juice.shockwave(payload.Position, color, 18)
			Juice.burst(payload.Position + Vector3.new(0, 4, 0), color, 40, "star")
		end
		local NotifyController = require(script.Parent.NotifyController) :: any
		if mine then
			task.delay(2.5, function()
				NotifyController.show(Locale.t("n.rareCatchYou", { creature = creature }), "reward")
			end)
		else
			NotifyController.show(Locale.t("n.rareCatch", { name = payload.Name, creature = creature }), "reward")
			Audio.play("RareReveal", { volume = 0.6 })
		end
	elseif name == "CreatureEscaped" then
		local wild = wildBySpawn[payload.SpawnId]
		if wild then
			wild.Impulse = 3
			wild.Spin += math.pi * 4
			Juice.burst(wild.Base.Position + Vector3.new(0, 1, 0), Color3.fromRGB(220, 220, 220), 10, "smoke")
		end
	end
end

function WorldFxController.Init()
	-- 3D: o ouvinte padrão fica na câmera (configurado no SoundService do place).
end

function WorldFxController.Start()
	for _, m in CollectionService:GetTagged("WildCreature") do
		addWild(m)
	end
	CollectionService:GetInstanceAddedSignal("WildCreature"):Connect(addWild)
	CollectionService:GetInstanceRemovedSignal("WildCreature"):Connect(removeWild)
	for _, m in CollectionService:GetTagged("FollowerCreature") do
		addFollower(m)
	end
	CollectionService:GetInstanceAddedSignal("FollowerCreature"):Connect(addFollower)
	CollectionService:GetInstanceRemovedSignal("FollowerCreature"):Connect(removeFollower)
	RunService.PreRender:Connect(step)
	Net.event("Fx").OnClientEvent:Connect(onFx)
end

return WorldFxController
