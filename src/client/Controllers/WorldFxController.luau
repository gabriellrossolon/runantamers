--!strict
-- Vida do mundo, só no cliente:
--  * Criaturas selvagens: surgem do chão com "poof", respiram/pulam, olham ao redor, placa com nome.
--  * Seguidoras: as criaturas equipadas andam em fila atrás do dono, saltitando, e soltam
--    faíscas de energia de tempos em tempos (só visual; produção é do servidor).
--  * Centelha da praça: gira e flutua; tamanho/cor no nível do cristal do jogador local.
--  * Batalha: barra de vida no selvagem, criaturas do dono cercam o alvo e golpeiam, números de
--    dano, revide (pancada + empurrão), estrelas de atordoado, recompensa ao derrotar.
--  * A primeira Faísca inicia a luta. Depois do desmaio, novos acertos podem derrotar o alvo.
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
local Build = require(script.Parent.Parent.UI.Build)
local StateController = require(script.Parent.StateController)
local Theme = require(script.Parent.Parent.UI.Theme)
local Audio = require(script.Parent.Parent.Lib.Audio)
local Juice = require(script.Parent.Parent.Lib.Juice)
local FighterBrain = require(script.Parent.Parent.Lib.FighterBrain)
local Kit = require(script.Parent.Parent.Lib.CombatKit)
local ShotFx = require(script.Parent.Parent.Lib.ShotFx)
local essenceFx = require(script.Parent.Parent.Lib.EssenceFx)
local tameFx = require(script.Parent.Parent.Lib.TameFx)
local Signals = require(script.Parent.Parent.Lib.CreatureSignals)
local SlamFx = require(script.Parent.Parent.Lib.SlamFx)
local Particles = require(script.Parent.Parent.Lib.CombatParticles)
local EntranceFx = require(script.Parent.Parent.Lib.EntranceFx)
local PowerFx = require(script.Parent.Parent.Lib.PowerFx)
local SwapBanner = require(script.Parent.Parent.UI.SwapBanner)
local ElementBadge = require(script.Parent.Parent.UI.ElementBadge)
local VariantFx = require(script.Parent.Parent.Lib.VariantFx)
local ElementFx = require(script.Parent.Parent.Lib.ElementFx)
local Sightline = require(script.Parent.Parent.Lib.BattleSightline)

local SpellFx = require(script.Parent.Parent.Lib.SpellFx)
local ReactionFx = require(script.Parent.Parent.Lib.ReactionFx)
local BenchOrbs = require(script.Parent.Parent.Lib.BenchOrbs)
local Feedback = require(script.Parent.Parent.Lib.CombatFeedback)
local Pose = require(script.Parent.Parent.Lib.CreaturePose)
local CreatureVisual = require(script.Parent.Parent.Lib.CreatureVisual)
local Motion = require(script.Parent.Parent.Lib.CompanionMotion)
local StarFx = require(script.Parent.Parent.Lib.StarFx)
local WildTrickFx = require(script.Parent.Parent.Lib.WildTrickFx)
local BattleLayout = require(Shared.Util.BattleLayout)
local WorldFxController = {}

local localPlayer = Players.LocalPlayer

local function spellStars(payload: any, id: string): number
	if payload.UserId == localPlayer.UserId then
		return Config.Spells.starsOf(StateController.data and StateController.data.Grimoire, id)
	end
	return math.clamp(math.floor(tonumber(payload.Stars) or 1), 1, Config.Spells.Stars.Max)
end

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
	BattleRadius: number,
	Stars: boolean,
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
	Lunge: { Start: number, Follower: any, Contact: Vector3? }?,
	Flash: Highlight?,
	HitStop: number?, -- congela a pose até este os.clock() (peso do impacto)
	-- LOD da pose (longe da câmera): próxima aplicação e o que acumulou desde a última.
	LodNext: number?,
	LodMove: number?,
	LodTurn: number?,
	LodDt: number?,
}
type Follower = {
	Pose: Pose.State,
	Motion: Motion.State,
	BattleWidth: number,
	Model: Model,
	Phase: number,
	Pos: Vector3, -- posição no chão (cliente)
	Yaw: number,
	Moving: number, -- 0..1 suavizado
	Knock: number, -- empurrão do revide (decai)
	JumpT: number, -- 0..1 progresso de um pulo de poder
	JumpH: number,
	Dash: number,
	DashStart: number?,
	DashTravel: number?,
	ContactUntil: number?,
	JumpDuration: number?,
	NextSpark: number,
	Height: number,
	Aura: Attachment?,
	Ready: boolean?,
	Faint: number, -- os.clock() do desmaio (cai de lado e levanta)
	-- Carga de poder em andamento: recua, treme e junta energia até Until (o impacto vem do servidor).
	-- NoRetreat: ataque de entrada (a carga é o salto, sem recuar).
	Cast: { Start: number, Until: number, Heavy: boolean, Orb: BasePart?, Ring: BasePart?, Glow: Highlight?, Banner: BillboardGui?, Radius: number, NoRetreat: boolean? }?,
	HitStop: number?,
	-- Salto da plateia para o campo na troca de líder (ataque de entrada).
	-- Entry: categoria da entrada (Slam, Meteor, Dash, Sprout, Rift). Pose = inclinação extra (X) e giro (Y).
	Leap: { Start: number, Dur: number, From: Vector3, Height: number, Mine: boolean, Color: Color3, Entry: string,
		Shell: BasePart?, NextPuff: number, Stage: number, Pose: Vector2? }?,
	-- Golpe avisado mirando esta criatura: ela segura a posição dentro do círculo até o impacto.
	Pin: { Pos: Vector3, Until: number }?,
	NextCheer: number,
	Seat: number?,
	Return: { Start: number, Dur: number, From: Vector3 }?,
	-- Estilo de combate (Lib/FighterBrain): FSM de posição, tipo do golpe atual/próximo e o último tiro.
	Brain: FighterBrain.Brain?,
	KindNow: string?,
	KindNext: string?,
	KindSwitch: number?,
	ShotAt: number?,
	ShotFired: number?,
}

local wilds: { [Model]: Wild } = {}
local wildBySpawn: { [string]: Wild } = {}
-- Boneco de treino: as cópias de cada jogador ("Dummy_<UserId>") usam o mesmo modelo ("Dummy").
setmetatable(wildBySpawn :: any, {
	__index = function(t, key)
		if type(key) == "string" and string.sub(key, 1, 6) == "Dummy_" then
			return rawget(t, "Dummy")
		end
		return nil
	end,
})
-- Boneco: corpo numa mola (só visual). Tilt/Vel em radianos, no plano XZ do mundo.
-- O vetor aponta para onde o topo tomba; o tamanho é o ângulo. LastImpulse detecta cada golpe novo.
type Dummy = { Wild: Wild, Body: Model, Home: CFrame, Tilt: Vector3, Vel: Vector3, LastImpulse: number }
local dummy: Dummy? = nil
local followers: { [Model]: Follower } = {}

local FOLLOW_SNAP = 90 -- longe demais (teleporte/respawn): reaparece ao lado
-- LOD dos selvagens: até NEAR a pose roda todo frame; até FAR, 10 vezes por segundo; além, 4.
local WILD_LOD_NEAR = 110
local WILD_LOD_FAR = 260
-- Chão = terreno ou peça sólida (piso da praça, trilha). Ignora criaturas, personagens e efeitos.
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude
groundParams.RespectCanCollide = true
local floorParams = RaycastParams.new()
floorParams.RespectCanCollide = true
floorParams.FilterType = Enum.RaycastFilterType.Exclude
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
	-- A cerca é obstáculo para a caminhada, mas não serve de piso no pouso.
	local world = workspace:FindFirstChild("World")
	local hub = world and world:FindFirstChild("Hub")
	local yard = hub and hub:FindFirstChild("TrainingYard")
	local fence = yard and yard:FindFirstChild("Fence")
	if fence then
		table.insert(ignore, fence)
	end
	floorParams.FilterDescendantsInstances = ignore
end

-- Nível de referência para o perigo do selvagem: o do Runan mais forte equipado.
local LEVEL_CAUTION, LEVEL_DANGER = 3, 6
local function teamLevel(): number
	local data = StateController.data
	local best = 1
	if data and data.Equipped and data.Creatures then
		for _, id in data.Equipped do
			local rec = data.Creatures[id]
			if rec then
				best = math.max(best, rec.Level or 1)
			end
		end
	end
	return best
end

local function nameTag(model: Model, owner: string?): BillboardGui
	local isDummy = model:GetAttribute("Dummy") == true
	local species = if isDummy then Locale.t("dummy.name") else model:GetAttribute("Species") :: string
	local rarity = (model:GetAttribute("Rarity") :: string?) or "Common"
	local variant = model:GetAttribute("Variant") :: string?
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
	-- Linha do nome: ícone do elemento + nome, centralizados juntos.
	local row = Instance.new("Frame")
	row.Name = "NameRow"
	row.BackgroundTransparency = 1
	row.Size = UDim2.new(1, 0, 0.55, 0)
	row.Parent = bb
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 5)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = row
	local badge = ElementBadge.new(row, 26, { LayoutOrder = 1 })
	ElementBadge.set(badge, model:GetAttribute("Element") :: string?)
	-- O elemento pode mudar (boneco de treino: cada jogador escolhe o seu): troca com um pop.
	local badgeScale = Instance.new("UIScale")
	badgeScale.Parent = badge
	model:GetAttributeChangedSignal("Element"):Connect(function()
		local el = model:GetAttribute("Element") :: string?
		ElementBadge.set(badge, el)
		badgeScale.Scale = 1.6
		TweenService:Create(badgeScale, TweenInfo.new(0.45, Enum.EasingStyle.Elastic), { Scale = 1 }):Play()
		local def = el and Config.Elements.ById[el]
		if def then
			Juice.burst(model:GetPivot().Position + Vector3.yAxis * (ext.Y + 1), def.Color, 12, "star", 0.8)
		end
	end)
	local nameLabel = Instance.new("TextLabel")
	nameLabel.BackgroundTransparency = 1
	nameLabel.AutomaticSize = Enum.AutomaticSize.X
	nameLabel.Size = UDim2.fromScale(0, 1)
	nameLabel.LayoutOrder = 2
	nameLabel.Font = Theme.Font
	nameLabel.TextSize = 24
	nameLabel.TextColor3 = color
	nameLabel.TextStrokeTransparency = 0.2
	if isDummy then
		nameLabel.TextColor3 = Color3.fromRGB(255, 222, 130)
	end
	nameLabel.Text = if owner then `{species} • {owner}` else species
	nameLabel.Parent = row
	if variant then
		-- Variante: nome na cor do elemento, com degradê brilhando de um lado para o outro.
		nameLabel.TextColor3 = Color3.new(1, 1, 1)
		local ec = VariantFx.color(variant)
		local grad = Instance.new("UIGradient")
		grad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, ec),
			ColorSequenceKeypoint.new(0.45, ec),
			ColorSequenceKeypoint.new(0.5, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(0.55, ec),
			ColorSequenceKeypoint.new(1, ec),
		})
		grad.Offset = Vector2.new(-1, 0)
		grad.Parent = nameLabel
		TweenService:Create(grad, TweenInfo.new(2.4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, false, 1.2), { Offset = Vector2.new(1, 0) }):Play()
	end
	local info = Instance.new("TextLabel")
	info.Name = "Info"
	info.BackgroundTransparency = 1
	info.Position = UDim2.fromScale(0, 0.55)
	info.Size = UDim2.new(1, 0, 0.45, 0)
	info.Font = Theme.Font
	info.TextScaled = true
	info.TextColor3 = Color3.new(1, 1, 1)
	info.TextStrokeTransparency = 0.3
	info.RichText = true
	local function refresh()
		if isDummy then
			nameLabel.Text = Locale.t("dummy.name")
			info.Text = Locale.t("dummy.endless")
			return
		end
		nameLabel.Text = if owner then `{VariantFx.name(species, variant)} • {owner}` else VariantFx.name(species, variant)
		local bits = { if variant then `{Locale.t("var.tag")} • {Locale.t(`rarity.{rarity}`)}` else Locale.t(`rarity.{rarity}`) }
		local lvl = model:GetAttribute("Level") :: number?
		if lvl then
			local text = Locale.t("lvl.short", { n = lvl })
			-- Selvagem: o nível ganha a cor do perigo em relação ao seu time (dono, 21/12/2026: "tomo um
			-- couro sem entender nada"). Até +2 do seu Runan mais forte = branco; +3 a +5 = amarelo; +6 = vermelho.
			local gap = if owner then 0 else lvl - teamLevel()
			if gap >= LEVEL_DANGER then
				text = `<font color="#FF5A50">{text}</font>`
			elseif gap >= LEVEL_CAUTION then
				text = `<font color="#FFD75A">{text}</font>`
			end
			table.insert(bits, 1, text)
		end
		if size ~= "Normal" then
			table.insert(bits, Locale.t(`size.{size}`))
		end
		-- Estrelas (Config/Stars) na frente, na cor do patamar.
		info.Text = `{StarFx.rich(model:GetAttribute("Stars") :: number?)} {table.concat(bits, " • ")}`
	end
	refresh()
	Locale.Changed:Connect(refresh)
	if not owner and not isDummy then
		-- O time subiu de nível ou mudou: a cor do perigo acompanha.
		local conn = StateController.Changed:Connect(refresh)
		model.Destroying:Connect(function()
			conn:Disconnect()
		end)
	end
	if not isDummy then
		StarFx.apply(model, model:GetAttribute("Stars") :: number?)
	end
	-- Fusão: estrela nova na placa (pulo dourado) e aura refeita.
	model:GetAttributeChangedSignal("Stars"):Connect(function()
		refresh()
		StarFx.apply(model, model:GetAttribute("Stars") :: number?)
		info.TextColor3 = Theme.Gold
		TweenService:Create(info, TweenInfo.new(1.2, Enum.EasingStyle.Quad), { TextColor3 = Color3.new(1, 1, 1) }):Play()
	end)
	-- Companheiro que sobe de nível: a etiqueta acompanha e dá um pulinho.
	model:GetAttributeChangedSignal("Level"):Connect(function()
		refresh()
		info.TextColor3 = Theme.Gold
		TweenService:Create(info, TweenInfo.new(1.2, Enum.EasingStyle.Quad), { TextColor3 = Color3.new(1, 1, 1) }):Play()
	end)
	info.Parent = bb
	if model:GetAttribute("MaxHP") then
		-- Barra de vida grande na placa: a luta acontece aqui, não no canto da tela.
		bb.Size = UDim2.fromOffset(220, 80)
		row.Size = UDim2.new(1, 0, 0.36, 0)
		info.Position = UDim2.fromScale(0, 0.36)
		info.Size = UDim2.new(1, 0, 0.28, 0)
		local back = Instance.new("Frame")
		back.Name = "HpBack"
		back.AnchorPoint = Vector2.new(0.5, 0)
		back.Position = UDim2.new(0.5, 0, 0.68, 0)
		back.Size = UDim2.new(0.86, 0, 0.26, 0)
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
			-- Companheiro: verde → laranja → vermelho. Selvagem: dourado quando dá para domar (atordoado).
			local thresh = if isDummy or owner then -1 else Config.Combat.stunThreshold(model:GetAttribute("Rarity") :: string?)
			fill.BackgroundColor3 = if frac <= thresh + 0.001 then Theme.Gold
				elseif owner and frac < 0.3 then Color3.fromRGB(240, 70, 60)
				elseif frac < 0.6 then Color3.fromRGB(255, 160, 60) else Color3.fromRGB(110, 230, 90)
			fill.Size = UDim2.fromScale(frac, 1)
			TweenService:Create(ghost, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = UDim2.fromScale(frac, 1) }):Play()
		end
		model:GetAttributeChangedSignal("HP"):Connect(hpChanged)
		hpChanged()
	end
	bb.Parent = model
	return bb
end

-- Barra de vida em cima dos SEUS Runans (sem nome: você já sabe quem são). Aparece em luta ou ferido.
local function ownHpBar(model: Model)
	local _, ext = model:GetBoundingBox()
	local bb = Instance.new("BillboardGui")
	bb.Name = "HpTag"
	bb.Size = UDim2.fromOffset(130, 30)
	bb.StudsOffsetWorldSpace = Vector3.new(0, ext.Y + 1.2, 0)
	bb.MaxDistance = 90
	bb.LightInfluence = 0
	bb.AlwaysOnTop = true
	bb.Adornee = model.PrimaryPart
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(1, 0, 0, 14)
	label.Font = Theme.Font
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.2
	label.Parent = bb
	local back = Instance.new("Frame")
	back.AnchorPoint = Vector2.new(0.5, 0)
	back.Position = UDim2.new(0.5, 0, 0, 15)
	back.Size = UDim2.new(1, -10, 0, 12)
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
	ghost.Size = UDim2.fromScale(1, 1)
	ghost.BackgroundColor3 = Color3.new(1, 1, 1)
	ghost.BorderSizePixel = 0
	corner:Clone().Parent = ghost
	ghost.Parent = back
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BorderSizePixel = 0
	corner:Clone().Parent = fill
	fill.Parent = back
	back.Parent = bb
	local scale = Instance.new("UIScale")
	scale.Parent = back
	local last = -1
	local function update()
		local hp = (model:GetAttribute("HP") :: number?) or 0
		local max = math.max((model:GetAttribute("MaxHP") :: number?) or 1, 1)
		local frac = math.clamp(hp / max, 0, 1)
		local active = localPlayer:GetAttribute("ActiveCreature") == model:GetAttribute("CreatureId")
		local fighting = localPlayer:GetAttribute("BattleTarget") ~= nil
		-- Na reserva da luta o Runan vira orbe (BenchOrbs): a placa some junto.
		bb.Enabled = not model:GetAttribute("Benched") and ((fighting and (active or frac < 1)) or frac < 1)
		label.Text = `{math.ceil(hp)}/{max}`
		fill.BackgroundColor3 = if frac < 0.3 then Color3.fromRGB(240, 70, 60) elseif frac < 0.6 then Color3.fromRGB(255, 160, 60) else Color3.fromRGB(110, 230, 90)
		fill.Size = UDim2.fromScale(frac, 1)
		TweenService:Create(ghost, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = UDim2.fromScale(frac, 1) }):Play()
		-- Tomou dano: a barra dá um tranco.
		if last >= 0 and hp < last then
			scale.Scale = 1.2
			TweenService:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Scale = 1 }):Play()
		end
		last = hp
	end
	model:GetAttributeChangedSignal("HP"):Connect(update)
	model:GetAttributeChangedSignal("MaxHP"):Connect(update)
	localPlayer:GetAttributeChangedSignal("BattleTarget"):Connect(update)
	localPlayer:GetAttributeChangedSignal("ActiveCreature"):Connect(update)
	model:GetAttributeChangedSignal("Benched"):Connect(update)
	update()
	bb.Parent = model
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
		wild.Stars = true
		Signals.show(wild.Model, "Stun", math.huge)
		Juice.burst(wild.Base.Position + Vector3.yAxis * wild.Model:GetExtentsSize().Y, Theme.Gold, 9, "comet")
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
		Signals.clear(wild.Model)
		wild.Stars = false
		local glow = wild.Model:FindFirstChild("StunGlow")
		if glow then
			glow:Destroy()
		end
	end
end

-- Pisca o modelo (branco ao apanhar, vermelho carregando golpe). Um Highlight por modelo, reaproveitado.
-- Some/volta a criatura só neste cliente (entradas Brotar e Fenda).
local function fadeModel(model: Model, amount: number)
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") or item:IsA("Decal") then
			item.LocalTransparencyModifier = amount
		end
	end
end

-- Fenda escura no chão (entrada do Void): abre, gira e fecha.
local function riftAt(pos: Vector3, life: number)
	local violet = Color3.fromRGB(150, 70, 255)
	local disc = Instance.new("Part")
	disc.Shape = Enum.PartType.Cylinder
	disc.Anchored, disc.CanCollide, disc.CanQuery, disc.CanTouch, disc.CastShadow = true, false, false, false, false
	disc.Transparency = 1
	disc.Size = Vector3.new(0.1, 0.5, 0.5)
	disc.CFrame = CFrame.new(pos + Vector3.yAxis * 0.15) * CFrame.Angles(0, 0, math.rad(90))
	local decal = Instance.new("Decal")
	decal.Texture = Juice.PFX.vortex
	decal.Face = Enum.NormalId.Right
	decal.Color3 = Color3.new(0.9, 0.45, 1.6)
	decal.Parent = disc
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = Juice.PFX.smoke
	smoke.Color = ColorSequence.new(Color3.fromRGB(40, 10, 70), violet)
	smoke.LightEmission = 0.4
	smoke.Rate = 40
	smoke.Lifetime = NumberRange.new(0.4, 0.7)
	smoke.Speed = NumberRange.new(3, 7)
	smoke.SpreadAngle = Vector2.new(20, 20)
	smoke.EmissionDirection = Enum.NormalId.Right
	smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 3) })
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
	smoke.Parent = disc
	disc.Parent = Juice.folder()
	TweenService:Create(disc, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = Vector3.new(0.1, 7, 7) }):Play()
	TweenService:Create(disc, TweenInfo.new(life, Enum.EasingStyle.Linear), {
		CFrame = disc.CFrame * CFrame.Angles(math.rad(540), 0, 0),
	}):Play()
	task.delay(life, function()
		smoke.Enabled = false
		TweenService:Create(disc, TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Size = Vector3.new(0.1, 0.2, 0.2) }):Play()
		TweenService:Create(decal, TweenInfo.new(0.2), { Transparency = 1 }):Play()
		task.delay(0.8, function()
			disc:Destroy()
		end)
	end)
	Juice.burst(pos + Vector3.yAxis, violet, 12, "energy", 1)
	Audio.playAt("DodgeWhoosh", pos, { volume = 0.5, pitch = 0.55 })
end

-- Fim (ou corte) do caminho da entrada: volta a aparecer e tira a casca de pedra.
local function endLeap(f: any, leap: any)
	if leap.Entry == "Sprout" or leap.Entry == "Rift" then
		fadeModel(f.Model, 0)
	end
	if leap.Shell then
		leap.Shell:Destroy()
		leap.Shell = nil
	end
end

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

local addDummy: (Model) -> ()
local function addWild(model: Instance)
	if model:IsA("Model") and model:GetAttribute("Dummy") then
		addDummy(model) -- espera as peças chegarem (streaming), se preciso
		return
	end
	if not model:IsA("Model") or wilds[model] or not model.PrimaryPart then
		return
	end
	-- A posição da luta usa as dimensões replicadas. Animação e efeitos usam o porte local.
	local bounds = CreatureVisual.fitWorld(model)
	local wild: Wild = {
		BattleRadius = bounds.Magnitude / 2,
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
		Stars = false,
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
		Flash = nil,
	}
	wilds[model] = wild
	if model:GetAttribute("Miniboss") then
		local hp0,maxHP = model:GetAttribute("HP"),model:GetAttribute("MaxHP")
		local furious = hp0~=nil and maxHP~=nil and hp0<=maxHP*Config.Runebark.Phase
		if wild.Pose.Fx then wild.Pose.Fx.furious = furious end
		model:GetAttributeChangedSignal("HP"):Connect(function()
			local hp = model:GetAttribute("HP") :: number
			local limit = (model:GetAttribute("MaxHP") :: number)*Config.Runebark.Phase
			if wild.Pose.Fx then wild.Pose.Fx.furious = hp<=limit end
			if hp>limit then furious=false return end
			if furious then return end
			furious = true
			local base = wild.Base.Position
			local camera = workspace.CurrentCamera
			if not camera or (camera.CFrame.Position-base).Magnitude > 130 then return end
			wild.Rage = os.clock()+.56
			Audio.playAt("Roar",base,{volume=.9,pitch=.67})
			Juice.shockwave(base,Theme.Gold,12)
			Juice.burst(base+Vector3.yAxis*5,Theme.Gold,30,"energy",1.4)
		end)
	end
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
	PowerFx.track(model, function()
		return wild.Base.Position, wild.Radius
	end)
	VariantFx.attach(model)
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
	Signals.clear(wild.Model)
	PowerFx.untrack(wild.Model)
	wilds[model :: Model] = nil
	local spawnId = (model :: Model):GetAttribute("SpawnId") :: string?
	if spawnId and wildBySpawn[spawnId] == wild then
		wildBySpawn[spawnId] = nil
	end
	reservedRing(wild, false)
end

-- Boneco de treino ---------------------------------------------------------------------------------
addDummy = function(model: Model)
	if dummy and dummy.Wild.Model == model then
		return
	end
	local body = model:FindFirstChild("Body") :: Model?
	if not body or not body.PrimaryPart then
		-- Streaming: as peças podem chegar depois da tag. Tenta de novo em seguida.
		if model.Parent and not model:GetAttribute("_DummyRetry") then
			model:SetAttribute("_DummyRetry", true)
			task.spawn(function()
				local t0 = os.clock()
				while os.clock() - t0 < 15 and model.Parent do
					local b = model:FindFirstChild("Body") :: Model?
					if b and b.PrimaryPart then
						break
					end
					task.wait(0.25)
				end
				model:SetAttribute("_DummyRetry", nil)
				addDummy(model)
			end)
		end
		return
	end
	local base = (model:GetAttribute("Base") :: CFrame?) or model:GetPivot()
	local wild: Wild = {
		Pose = Pose.new(model), Model = model, Base = base, Phase = 0, Born = os.clock() - 10,
		Impulse = 0, Spin = 0, Tag = nil, Ring = nil, Radius = model:GetExtentsSize().Magnitude / 2, BattleRadius = model:GetExtentsSize().Magnitude / 2, Stars = false,
		From = nil, To = nil, MoveStart = 0, MoveDur = 0, Rage = 0, NextDust = 0, FacePos = nil, FaceT = 0,
		Knock = Vector3.zero, ChargeUntil = 0, Leap = nil, Lunge = nil, Flash = nil,
	}
	wildBySpawn["Dummy"] = wild
	PowerFx.track(model, function()
		return wild.Base.Position, wild.Radius
	end)
	-- Placa igual à de um selvagem (vida própria de cada jogador: TrainingController espelha
	-- DummyHP/DummyMaxHP nos atributos locais HP/MaxHP do modelo).
	if model:GetAttribute("MaxHP") == nil then
		model:SetAttribute("MaxHP", Config.Dummy.MaxHp)
		model:SetAttribute("HP", Config.Dummy.MaxHp)
	end
	wild.Tag = nameTag(model)
	dummy = { Wild = wild, Body = body, Home = body:GetPivot(), Tilt = Vector3.zero, Vel = Vector3.zero, LastImpulse = 0 }
end

-- Reação do boneco: cada golpe (Impulse subindo) dá um tranco que tomba o corpo em volta da base,
-- para o lado do empurrão (Knock) ou, sem direção, para um lado ao acaso. Uma mola amortecida traz
-- de volta balançando. A base e o pé do poste ficam parados.
local DUMMY_SPRING, DUMMY_DAMP, DUMMY_KICK, DUMMY_MAX_TILT = 70, 6.5, 2.6, 0.42
local dummyRng = Random.new()
local function stepDummy(dt: number, t: number)
	local d = dummy
	if not d then
		return
	end
	local w = d.Wild
	if w.Impulse > d.LastImpulse + 0.05 then
		local flat = Vector3.new(w.Knock.X, 0, w.Knock.Z)
		local dir = if flat.Magnitude > 0.05 then flat.Unit else Vector3.zero
		local a = dummyRng:NextNumber(0, math.pi * 2)
		dir = (dir * 0.7 + Vector3.new(math.cos(a), 0, math.sin(a)) * (if dir.Magnitude > 0 then 0.45 else 1))
		if dir.Magnitude > 0.01 then
			d.Vel += dir.Unit * DUMMY_KICK * math.clamp(w.Impulse - d.LastImpulse, 0.5, 2)
		end
	end
	local frozen = t < (w.HitStop or 0) or (w.Model:GetAttribute("StFrozen") or 0) > workspace:GetServerTimeNow()
	if not frozen then
		local step = math.min(dt, 1 / 30)
		d.Vel += (-d.Tilt * DUMMY_SPRING - d.Vel * DUMMY_DAMP) * step
		d.Tilt += d.Vel * step
		if d.Tilt.Magnitude > DUMMY_MAX_TILT then
			d.Tilt = d.Tilt.Unit * DUMMY_MAX_TILT
			d.Vel *= 0.5
		end
	end
	if not w.Model.Parent then
		PowerFx.untrack(w.Model)
		if rawget(wildBySpawn, "Dummy") == w then
			wildBySpawn["Dummy"] = nil
		end
		dummy = nil
		return
	end
	w.Impulse = math.max(0, w.Impulse - dt * 6)
	d.LastImpulse = w.Impulse
	w.Spin *= math.exp(-dt * 4)
	if not frozen then
		w.Knock = w.Knock * math.exp(-dt * 7)
		local angle = d.Tilt.Magnitude
		local lean = if angle > 1e-4 then CFrame.fromAxisAngle(Vector3.yAxis:Cross(d.Tilt.Unit), angle) else CFrame.identity
		d.Body:PivotTo(CFrame.new(d.Home.Position) * lean * d.Home.Rotation)
	end
	if w.Tag then
		w.Tag.Enabled = localPlayer:GetAttribute("BattleTarget") == nil
	end
end

local function groundY(pos: Vector3): number?
	if os.clock() - groundIgnoreAt > 1 then
		groundIgnoreAt = os.clock()
		refreshGroundIgnore()
	end
	local hit = workspace:Raycast(pos + Vector3.new(0, 12, 0), Vector3.new(0, -40, 0), floorParams)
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
	-- Nos modelos procedurais a PrimaryPart sobrepõe o WorldPivot dos pés.
	-- Corrige só no seguidor local, antes de guardar a altura e animar a escala.
	local body = model.PrimaryPart
	if body:IsA("Part") and body.PivotOffset == CFrame.identity then
		local cylinder = body.Shape == Enum.PartType.Cylinder
		local height = if cylinder then body.Size.X else body.Size.Y
		local upright = if cylinder then CFrame.Angles(0, 0, -math.pi / 2) else CFrame.identity
		body.PivotOffset = upright * CFrame.new(0, -height / 2, 0)
	end
	local bounds = CreatureVisual.fitWorld(model)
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
		BattleWidth = math.max(bounds.X, bounds.Z) / 2,
		Pose = Pose.new(model),
		Motion = Motion.new(pos, math.max(ext.X, ext.Z) / 2, model:GetAttribute("Spd") :: number?),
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
		NextCheer = 0,
		Faint = -10,
		Height = ext.Y,
	}
	VariantFx.attach(model)
	local ownerId = model:GetAttribute("OwnerUserId") :: number?
	if ownerId ~= localPlayer.UserId and model:GetAttribute("Species") then
		local owner = Players:GetPlayerByUserId(ownerId or 0)
		nameTag(model, owner and owner.DisplayName or nil)
	elseif ownerId == localPlayer.UserId and model.PrimaryPart then
		ownHpBar(model)
	end
	-- Entrada: poof + brilho da raridade.
	local rarity = model:GetAttribute("Rarity") :: string?
	local color = if rarity and Config.Rarities[rarity] then Config.Rarities[rarity].Color else Theme.Gold
	Juice.burst(pos + Vector3.new(0, 2, 0), color, 14, "spark")
	Juice.burst(pos + Vector3.new(0, 1, 0), Color3.fromRGB(230, 230, 230), 6, "smoke")
end

local function clearAura(f: Follower)
	if f.Aura then f.Aura:Destroy() f.Aura = nil end
end

local function removeFollower(model: Instance)
	local f = followers[model :: Model]
	if f then
		clearAura(f)
		followers[model :: Model] = nil
		BenchOrbs.clear(model :: Model)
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

-- Cor dos golpes de uma criatura: a do elemento, se for variante; senão a da espécie.
local function creatureColor(model: Model?, speciesId: string?): Color3
	local variant = model and model:GetAttribute("Variant") :: string?
	if variant then
		return VariantFx.color(variant)
	end
	return speciesColor(speciesId or (model and model:GetAttribute("Species") :: string?))
end

local flights: { (number) -> boolean } = {}

-- Reusa os vetores de seguidores e a marcação dos assentos entre quadros.
local chains: { [number]: { Follower } } = {}
local occupied: { [number]: boolean } = {}
local function bySeat(a: Follower,b: Follower): boolean
	return ((a.Model:GetAttribute("Index") :: number?) or 0) < ((b.Model:GetAttribute("Index") :: number?) or 0)
end

-- O pivô do boneco já fica na cintura. Somar meia altura mirava no chapéu.
local function aimPoint(wild: Wild): Vector3
	if dummy and dummy.Wild == wild then
		return dummy.Body:GetPivot().Position+Vector3.yAxis*3.5
	end
	return wild.Model:GetPivot().Position+Vector3.yAxis*wild.Pose.Height*.5
end

local function step(dt: number)
	local t = os.clock()
	local serverTime = workspace:GetServerTimeNow()
	SlamFx.step(serverTime)
	local target = localPlayer:GetAttribute("BattleTarget")
	local fighter: Vector3? = nil
	local cam = workspace.CurrentCamera
	local camPos = if cam then cam.CFrame.Position else Vector3.zero
	for i = #flights, 1, -1 do
		if flights[i](t) then
			table.remove(flights, i)
		end
	end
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
		local previousLook = wild.Base.LookVector
		local look = wild.Spin
		local sway = 0
		local shakeX = 0
		if wild.To and wild.From then
			-- Investida ou volta para casa.
			local a = math.clamp((t - wild.MoveStart) / wild.MoveDur, 0, 1)
			local charging = wild.MoveDur < 1.3
			local eased = if charging then a else TweenService:GetValue(a, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
			-- Anda de frente: vira para o destino logo no começo (patrulha, fuga, investida, volta).
			local turn = TweenService:GetValue(math.clamp((t - wild.MoveStart) / 0.28, 0, 1), Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			local rotation = wild.From.Rotation:Lerp(wild.To.Rotation, turn)
			wild.Base = CFrame.new(wild.From.Position:Lerp(wild.To.Position, eased)) * rotation

			look = 0
			sway = 0
			if t >= wild.NextDust and (wild.To.Position - wild.From.Position).Magnitude > .5 then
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
			local crouch = if charging and wild.Pose.Name ~= "Runebark" then 0.55 + math.sin(t * 40) * 0.05 else 0
			local up = (rise - 1) * 3 + wild.Impulse
			local pos = basePos + strafe + wild.Knock + Vector3.new(0, up, 0)
			if wild.Lunge and not wild.Leap then
				local L = wild.Lunge
				local age = t - L.Start
				local travel = Config.Combat.CounterWindup
				local f = L.Follower
				if age > travel + 0.33 or not f.Model.Parent then
					wild.Lunge = nil
				else
					local delta = (f.Model:GetPivot().Position - pos) * Vector3.new(1, 0, 1)
					local reach = math.max(0, delta.Magnitude - wild.Radius * 0.65 - f.Motion.Width * 0.62)
					local contact = L.Contact or pos + delta * (reach / math.max(0.01, delta.Magnitude))
					if age >= travel then L.Contact = contact end
					local advance = math.clamp(age / travel, 0, 1) ^ 2
					local retreat = math.clamp((age - travel - 0.05) / 0.28, 0, 1)
					pos = pos:Lerp(contact, advance * (1 - retreat * retreat * (3 - 2 * retreat)))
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
		local attack = if wild.Lunge then math.max(0, 1 - math.abs(t - wild.Lunge.Start - Config.Combat.CounterWindup) * 4) else 0
		-- LOD (22/12/2026, ~200 selvagens): longe da câmera e fora de luta, a pose é aplicada menos
		-- vezes por segundo; passo e tempo acumulam para a passada não perder o ritmo.
		local lookDir = wild.Base.LookVector
		wild.LodMove = (wild.LodMove or 0) + (wild.Base.Position - previousBase).Magnitude
		wild.LodTurn = (wild.LodTurn or 0) + math.atan2(previousLook:Cross(lookDir).Y, previousLook:Dot(lookDir))
		wild.LodDt = (wild.LodDt or 0) + dt
		local camGap = (wild.Base.Position - camPos).Magnitude
		local near = camGap < WILD_LOD_NEAR or fighting or wild.Leap ~= nil or model:GetAttribute("ReservedBy") ~= nil
		if near or t >= (wild.LodNext or 0) then
			wild.LodNext = t + (if camGap < WILD_LOD_FAR then 1 / 10 else 1 / 4)
			if t >= (wild.HitStop or 0) and (model:GetAttribute("StFrozen") or 0) <= serverTime then
				Pose.advance(wild.Pose, wild.LodMove, wild.LodDt, wild.LodTurn)
				local dy, pitch, bank, turn = Pose.sample(wild.Pose, t, attack, if t < wild.ChargeUntil or model:GetAttribute("Stunned") then 1 else 0, wild.Phase)
				model:PivotTo(cf * CFrame.new(0, dy, 0) * CFrame.Angles(pitch, turn, bank))
			end
			wild.LodMove, wild.LodTurn, wild.LodDt = 0, 0, 0
		end
		-- Alvo da minha luta: a placa de combate (EnemyPlate) ou a barra do chefe mostram a vida; esta some.
		local signaling = Signals.step(model, t)
		if wild.Tag then
			wild.Tag.Enabled = not signaling and localPlayer:GetAttribute("BattleTarget") == nil
		end
		if wild.Ring then
			wild.Ring.CFrame = CFrame.new(wild.Base.Position + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, t * 2, math.rad(90))
		end
	end

	stepDummy(dt, t)

	-- Agrupa por dono para manter espaço entre companheiros.
	for _,list in chains do table.clear(list) end
	BenchOrbs.step(dt)
	for model, f in followers do
		if not model.Parent then
			removeFollower(model)
			continue
		end
		local owner = (model:GetAttribute("OwnerUserId") :: number?) or 0
		if target and owner == localPlayer.UserId and model:GetAttribute("CreatureId") == localPlayer:GetAttribute("ActiveCreature") then
			fighter = f.Pos + Vector3.yAxis * (f.Height * .5)
		end
		local list = chains[owner]
		if not list then
			list = {}
			chains[owner] = list
		end
		table.insert(list, f)
	end
	Sightline.step(t, if typeof(target) == "string" then WorldFxController.wildModel(target) else nil, fighter)
	for owner,list in chains do
		if #list==0 then
			chains[owner] = nil
			continue
		end
		table.sort(list,bySeat)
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
		table.clear(occupied)
		for _, member in list do
			local seat = member.Seat
			if seat and target and member.Model:GetAttribute("CreatureId") ~= activeId then
				occupied[seat] = true
			else
				member.Seat = nil
			end
		end
		for i, f in list do
			-- Quem está saltando para o campo já conta como em campo (o atributo pode chegar depois do Fx).
			local isActive = f.Leap ~= nil or (not f.Return and activeId ~= nil and f.Model:GetAttribute("CreatureId") == activeId)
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
			f.Pose.Throw = 0
			f.Pose.Shot = math.max(0,1-(t-(f.ShotFired or -1))/.36)^2
			local tpos: Vector3? = nil
			if target and target.Model.Parent and isActive then
				tpos = target.Base.Position
				-- Relógio do básico (servidor): época, período real (SPD/Acelerar/ritmo) e tipo do próximo golpe.
				local holder: Instance? = if target.Model:GetAttribute("Dummy") then ownerPlayer else target.Model
				local key = if holder == target.Model then "StrikeEpoch" else "DummyStrike"
				local epoch = if holder then holder:GetAttribute(key) :: number? else nil
				local P = (if holder then holder:GetAttribute(key .. "Period") :: number? else nil) or Config.Combat.BasicPeriod
				local next = (if holder then holder:GetAttribute(key .. "Kind") :: string? else nil) or "Melee"
				-- O servidor já anuncia o próximo tipo no instante do golpe; a troca (bote ↔ tiro) espera a
				-- volta do bote atual terminar, para o corpo não pular de posição.
				if not f.KindNow then
					f.KindNow = next
				elseif next ~= f.KindNow and next ~= f.KindNext then
					f.KindNext, f.KindSwitch = next, t + P * 0.25
				end
				if f.KindNext and t >= (f.KindSwitch or 0) then
					f.KindNow, f.KindNext = f.KindNext, nil
				end
				local kind = f.KindNow or next
				-- Estilo de combate (Config/CombatStyles): a FSM do Lib/FighterBrain escolhe distância e lado.
				local species = (f.Model:GetAttribute("Species") :: string?) or ""
				local stage = (f.Model:GetAttribute("Stage") :: number?) or 1
				if not FighterBrain.matches(f.Brain, species, stage) then
					FighterBrain.destroy(f.Brain)
					f.Brain = FighterBrain.new(species, stage)
				end
				local extra, turn = FighterBrain.update(f.Brain, dt, kind)
				slot = BattleLayout.fighter(tpos, target.BattleRadius, base, f.BattleWidth,
					BattleLayout.FighterSway * math.sin(t * 1.8 + f.Phase) + turn, extra)
				if f.Pin and t < f.Pin.Until then
					slot = Vector3.new(f.Pin.Pos.X, slot.Y, f.Pin.Pos.Z)
				end
				target.FacePos = f.Pos
				target.FaceT = t

				local cast = f.Cast
				local casting = cast ~= nil and t < cast.Until + 0.3
				if fighting and not casting then
					-- Ciclo do golpe: prepara (agacha), dispara, acerta, quica de volta, descansa.
					-- O contato cai em época + n × período, que é o instante do dano.
					local cycles = (serverTime - (epoch or serverTime)) / P
					-- Sem bote fantasma no começo da luta ou durante a recuperação.
					local rhythm = Config.CombatStyles.rhythm(species)
					local wind = .12*rhythm
					local prep = wind+.1
					local c = if cycles >= 1-prep then (cycles+prep)%1 else .6
					if kind == "Shot" then
						-- Tiro: agacha e dá um tranco para trás ao disparar; o projétil chega no instante do dano.
						local contactAt = (epoch or serverTime) + math.ceil(cycles) * P
						local shot = Config.CombatStyles.species(species).Shot
						local aim = aimPoint(target)
						local from = ShotFx.origin(shot,f.Model:GetPivot(),f.Height,aim)
						local flight = math.min(ShotFx.flight(from, aim),P*.48)
						local lead = contactAt - serverTime
						if cycles > .4 and lead <= flight and lead > 0 and math.abs((f.ShotAt or 0) - contactAt) > 0.05 then
							f.ShotAt = contactAt
							f.ShotFired = t
							ShotFx.launch(shot,from,aim,lead,target.Model,ownerPlayer==localPlayer,
								ShotFx.size(shot,f.Height),nil,ownerPlayer~=localPlayer)
						end
						local since = t - (f.ShotFired or -1)
						if since < 0.3 then
							f.Pose.Shot = (1-since/.36)^2
							crouch = 0
							lunge = if shot=="Rock" then 0 else -.5*(1-since/.3)
						elseif cycles > .4 then
							local untilThrow = lead-flight
							if shot=="Rock" then
								f.Pose.Throw = math.clamp(1-untilThrow/.34,0,1)*math.clamp(untilThrow/.1,0,1)
								f.Pose.Shot = math.clamp(1-untilThrow/.1,0,1)^2
								crouch = f.Pose.Throw
							else
								crouch = .72*math.clamp(1-untilThrow/.16,0,1)
							end
						end
					elseif c < wind then
						crouch = TweenService:GetValue(c / wind, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)*rhythm*.85
						lunge = -0.1 * crouch
					elseif c < prep then
						local a = (c - wind) / 0.1
						lunge = a * a
						crouch = (1-a)*rhythm*.85
					elseif c < prep+.24 then
						-- Mantém a pose de contato enquanto chega a confirmação.
						local a = math.clamp((c-prep-.08) / .16, 0, 1)
						lunge = 1 - TweenService:GetValue(a, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
					end
				end
			end
			if not tpos then
				f.KindNow, f.KindNext = nil, nil -- fora de campo: a próxima luta começa do tipo anunciado
			end
			f.Knock = math.max(0, f.Knock - dt * 3)
			local contactPose = t < (f.ContactUntil or 0) and isActive and tpos ~= nil
			if contactPose then lunge, crouch = 1, 0 end
			f.Dash = 0
			if f.DashStart and f.DashTravel then
				local age = t - f.DashStart
				local travel = f.DashTravel
				f.Dash = math.clamp(age / travel, 0, 1) ^ 2 * (1 - math.clamp((age - travel - 0.035) / 0.13, 0, 1))
				if age > travel + 0.17 then f.DashStart = nil end
			end
			local jumpY = 0
			if f.JumpT < 1 then
				f.JumpT = math.min(1, f.JumpT + dt / (f.JumpDuration or 0.55))
				jumpY = math.sin(f.JumpT * math.pi) * f.JumpH
				if f.JumpT >= 1 then f.JumpDuration = nil end
			end
			-- Plateia: as outras assistem de trás do Domador, abertas para os lados e viradas para a luta.
			local watching = not tpos and target ~= nil and target.Model.Parent ~= nil and f.Faint < t - 1.6
			if watching and target then
				local seat = f.Seat or (if occupied[-1] then 1 else -1)
				occupied[seat] = true
				f.Seat = seat
				slot = BattleLayout.audience(target.Base.Position, base, seat, motion.Width)
			elseif not tpos then
				slot = Motion.roam(motion, base, look, root.AssemblyLinearVelocity, side, spacing, t, i)
			end
			-- Reserva da luta: vira orbe em volta do Domador; no fim da luta pousa ao lado dele.
			-- Desmaiado fora da luta (HP 0): também vira orbe (apagado, ver BenchOrbs) depois de tombar;
			-- só pousa de novo quando for curado.
			local down = ((f.Model:GetAttribute("HP") :: number?) or 1) <= 0
			if not targetId or down then f.Ready = false end
			local body = f.Model.PrimaryPart
			if f.Ready and isActive and body and not f.Return then
				if not f.Aura then f.Aura = PowerFx.ready(body,f.Height,ownerPlayer==localPlayer) end
			elseif f.Aura then
				clearAura(f)
			end
			local knocked = down and not tpos and f.Faint < t - 1.6
			if (watching or knocked) and not f.Return and not f.Leap then
				BenchOrbs.stow(f.Model, (f.Model:GetAttribute("OwnerUserId") :: number?) or 0, ownerRoot,
					f.Pos + Vector3.yAxis * (f.Height * 0.5), f.Height, ownerPlayer == localPlayer)
			elseif BenchOrbs.held(f.Model) then
				if tpos then
					BenchOrbs.burst(f.Model)
				elseif not watching and not down then
					local floor = Vector3.new(slot.X, groundY(slot) or f.Pos.Y, slot.Z)
					BenchOrbs.release(f.Model, floor, nil)
				end
			end
			if (slot - f.Pos).Magnitude > FOLLOW_SNAP then
				f.Pos = slot
				motion.Velocity = Vector3.zero
				Juice.burst(f.Pos + Vector3.yAxis * 1.5, Theme.Gold, 8, "spark")
			end
			local before = f.Pos
			local previousYaw = f.Yaw
			local retreating = f.Return
			if retreating and not watching then
				f.Return = nil
				retreating = nil
			end
			local leap = f.Leap
			if leap and (not tpos or t > leap.Start + leap.Dur + 0.5) then
				endLeap(f, leap)
				f.Leap = nil
				leap = nil
			end
			if retreating then
				local a = math.clamp((t-retreating.Start)/retreating.Dur, 0, 1)
				local dir = (slot-retreating.From) * Vector3.new(1,0,1)
				local bend = if dir.Magnitude > .1 then dir.Unit:Cross(Vector3.yAxis) * math.min(4,dir.Magnitude*.23) else Vector3.zero
				f.Pos = retreating.From + dir * (a*a*(3-2*a)) + bend * math.sin(a*math.pi)
				jumpY = 3.4 * math.sin(a*math.pi)
				motion.Velocity = Vector3.zero
				f.Moving = .3
				if a >= 1 then
					f.Return = nil
					Juice.burst(slot, Theme.Energy, 5, "spark", .6)
				end
			elseif leap and tpos then
				-- Entrada no campo (categorias em docs/PODERES.md §5). Termina já soltando o ataque de entrada.
				local a = math.clamp((t - leap.Start) / leap.Dur, 0, 1)
				local entry = leap.Entry
				local flatPos = leap.From
				local ground = Vector3.new(f.Pos.X, f.Pos.Y, f.Pos.Z)
				leap.Pose = nil
				if entry == "Dash" then
					-- Investida rasante: acelera colada no chão, inclinada, deixando vento para trás.
					flatPos = leap.From:Lerp(slot, TweenService:GetValue(a, Enum.EasingStyle.Quad, Enum.EasingDirection.In))
					jumpY = math.sin(a * math.pi) * 0.9
					leap.Pose = Vector2.new(-0.42 * math.sin(math.min(a * 1.3, 1) * math.pi * 0.5), 0)
					if t >= leap.NextPuff then
						leap.NextPuff = t + 0.035
						Juice.burst(ground + Vector3.yAxis * (f.Height * 0.5), leap.Color, 2, "wind", 0.7)
						Juice.burst(ground + Vector3.yAxis * 0.2, Color3.fromRGB(213, 199, 164), 1, "dust", 0.5)
					end
				elseif entry == "Meteor" then
					-- Sobe alto, para um instante e despenca girando dentro de uma casca de pedra.
					flatPos = leap.From:Lerp(slot, TweenService:GetValue(a, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut))
					local peak = leap.Height * 2.4
					jumpY = if a < 0.42 then peak * TweenService:GetValue(a / 0.42, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
						else peak * (1 - ((a - 0.42) / 0.58) ^ 2)
					leap.Pose = Vector2.new(-a * math.pi * 4, 0)
					if leap.Mine and a >= 0.42 and leap.Stage == 0 then
						leap.Stage = 1
						local shell = Instance.new("Part")
						shell.Shape = Enum.PartType.Ball
						local rock = Config.CombatStyles.species(f.Pose.Name).Shot == "Rock"
						shell.Material = if rock then Enum.Material.Slate else Enum.Material.ForceField
						shell.Color = if rock then Color3.fromRGB(122,108,96) else leap.Color
						shell.Transparency = 0.15
						shell.Anchored, shell.CanCollide, shell.CanQuery, shell.CanTouch = true, false, false, false
						shell.Size = Vector3.one * (f.Height * 1.25 + 1)
						local fire = Instance.new("ParticleEmitter")
						fire.Texture = Juice.PFX.smoke
						fire.Color = ColorSequence.new(Color3.fromRGB(255, 190, 90), Color3.fromRGB(110, 98, 86))
						fire.LightEmission = 0.5
						fire.Rate = 28
						fire.Lifetime = NumberRange.new(0.3, 0.5)
						fire.Speed = NumberRange.new(0)
						fire.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, shell.Size.X * 0.7), NumberSequenceKeypoint.new(1, shell.Size.X * 1.4) })
						fire.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
						fire.Parent = shell
						shell.Parent = Juice.folder()
						game:GetService("Debris"):AddItem(shell,leap.Dur+1)
						leap.Shell = shell
						Audio.playAt("DodgeWhoosh", ground, { volume = 0.7, pitch = 0.5 })
					end
				elseif entry == "Sprout" then
					-- Mergulha no chão, corre por baixo (um rastro de terra mostra o caminho) e brota no campo.
					local deep = -(f.Height + 1.6)
					if a < 0.28 then
						jumpY = deep * TweenService:GetValue(a / 0.28, Enum.EasingStyle.Back, Enum.EasingDirection.In)
					elseif a < 0.74 then
						flatPos = leap.From:Lerp(slot, TweenService:GetValue((a - 0.28) / 0.46, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut))
						jumpY = deep
					else
						local b = (a - 0.74) / 0.26
						flatPos = slot
						jumpY = deep * (1 - TweenService:GetValue(b, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)) + 2.4 * math.sin(b * math.pi)
					end
					if a >= 0.26 and leap.Stage == 0 then
						leap.Stage = 1
						fadeModel(f.Model, 1)
						Juice.burst(leap.From + Vector3.yAxis * 0.5, Color3.fromRGB(150, 118, 80), 14, "dust", 1.1)
						Juice.burst(leap.From + Vector3.yAxis * 0.6, leap.Color, 8, "rocks", 0.6)
						Audio.playAt("Foliage", leap.From, { volume = 0.8, pitch = 0.7 })
					elseif a >= 0.74 and leap.Stage == 1 then
						leap.Stage = 2
						fadeModel(f.Model, 0)
						EntranceFx.roots("Thorns", slot, 3 + motion.Width)
						Juice.burst(slot + Vector3.yAxis * 0.6, Color3.fromRGB(150, 118, 80), 18, "dust", 1.3)
						Juice.burst(slot + Vector3.yAxis * 1.2, leap.Color, 12, "spark", 1)
						Audio.playAt("Foliage", slot, { volume = 0.9, pitch = 1 })
					end
					if leap.Stage == 1 and t >= leap.NextPuff then
						leap.NextPuff = t + 0.05
						Juice.burst(Vector3.new(flatPos.X, f.Pos.Y + 0.3, flatPos.Z), Color3.fromRGB(150, 118, 80), 3, "dust", 0.7)
					end
				elseif entry == "Rift" then
					-- Afunda numa fenda escura e sai de outra no campo.
					if a < 0.3 then
						jumpY = -f.Height * 0.9 * TweenService:GetValue(a / 0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
						leap.Pose = Vector2.new(0, 0)
					elseif a < 0.66 then
						flatPos = slot
						jumpY = -f.Height
					else
						flatPos = slot
						jumpY = -f.Height * (1 - TweenService:GetValue((a - 0.66) / 0.34, Enum.EasingStyle.Back, Enum.EasingDirection.Out))
					end
					if leap.Stage == 0 then
						leap.Stage = 1
						riftAt(leap.From, leap.Dur * 0.4)
					elseif a >= 0.3 and leap.Stage == 1 then
						leap.Stage = 2
						fadeModel(f.Model, 1)
						riftAt(slot, leap.Dur * 0.55)
					elseif a >= 0.66 and leap.Stage == 2 then
						leap.Stage = 3
						fadeModel(f.Model, 0)
						Juice.burst(slot + Vector3.yAxis * f.Height * 0.5, Color3.fromRGB(150, 70, 255), 14, "energy", 1.1)
					end
				else
					-- Salto esmagador: arco alto e queda pesada.
					flatPos = leap.From:Lerp(slot, TweenService:GetValue(a, Enum.EasingStyle.Sine, Enum.EasingDirection.Out))
					jumpY = if a < 0.6 then leap.Height * math.sin(a / 0.6 * math.pi * 0.5)
						else leap.Height * (1 - ((a - 0.6) / 0.4) ^ 2)
					leap.Pose = Vector2.new(0.25 * math.sin(a * math.pi), 0)
				end
				f.Pos = Vector3.new(flatPos.X, f.Pos.Y, flatPos.Z)
				motion.Velocity = Vector3.zero
				f.Moving = 0.3
				local face = Vector3.new(tpos.X - f.Pos.X, 0, tpos.Z - f.Pos.Z)
				if face.Magnitude > 0.05 then
					f.Yaw = math.atan2(-face.X, -face.Z)
				end
				if leap.Shell then
					leap.Shell.CFrame = CFrame.new(f.Pos + Vector3.yAxis * (jumpY + f.Height * 0.5)) * CFrame.Angles(t * 9, t * 5, 0)
				end
				if a >= 1 then
					endLeap(f, leap)
					f.Leap = nil
					-- Aterrissagem com peso: congela um instante (câmera lenta), poeira e soco na câmera.
					local heavy = entry == "Slam" or entry == "Meteor"
					local land = f.Pos
					f.HitStop = t + (if heavy then 0.12 else 0.06)
					Juice.burst(land + Vector3.yAxis, leap.Color, if leap.Mine then 5 else 2, "comet", .74)
					if leap.Mine then
						-- A chegada só marca o chão. A reação do alvo espera SkillUsed.
						if heavy then
							Juice.burst(land+Vector3.yAxis*.5,Color3.fromRGB(205,185,150),8,"dust",.9)
						elseif entry=="Dash" then
							Juice.burst(land+Vector3.yAxis*f.Height*.5,leap.Color,6,"wind",.85)
						end
						Juice.shockwave(land,leap.Color,motion.Width+2)
						Audio.playAt("DodgeLand",land,{volume=.6,pitch=if heavy then .72 else .92})
						Juice.shake(if entry == "Meteor" then 0.45 elseif heavy then 0.32 else 0.16)
						Juice.fovPunch(if heavy then -7 else -4, 0.3)
						if heavy then
							Juice.flash(leap.Color, 0.12)
						end
					end
				end
			else
				f.Pos, f.Yaw, f.Moving = Motion.step(motion, f.Pos, f.Yaw, slot, base, tpos, separation, groundParams, t, dt)
			end
			if watching and target and f.Moving < 0.35 then
				-- Parada na plateia: encara a luta e torce de vez em quando.
				local face = Vector3.new(target.Base.Position.X - f.Pos.X, 0, target.Base.Position.Z - f.Pos.Z)
				if face.Magnitude > 0.05 then
					local want = math.atan2(-face.X, -face.Z)
					f.Yaw += math.atan2(math.sin(want - f.Yaw), math.cos(want - f.Yaw)) * (1 - math.exp(-dt * 6))
				end
				if t >= f.NextCheer then
					f.NextCheer = t + 2.2 + math.random() * 3.5
					if f.JumpT >= 1 then
						f.JumpT, f.JumpH, f.JumpDuration = 0, 0.9 + math.random() * 0.5, 0.4
					end
				end
			end
			local stowedAt = BenchOrbs.anchor(f.Model)
			if stowedAt then
				f.Pos = Vector3.new(stowedAt.X, f.Pos.Y, stowedAt.Z)
				motion.Velocity = Vector3.zero
			end
			local y = groundY(f.Pos)
			if y then
				f.Pos = Vector3.new(f.Pos.X, y, f.Pos.Z)
			end
			local rotation = if leap or stowedAt then 0 else f.Yaw - previousYaw
			local delta = (f.Pos-before)*Vector3.new(1,0,1)
			local lateral = 0
			if tpos and delta.Magnitude > .001 then
				-- Mede a passada real, inclusive a desaceleração ao sair do Reposition.
				lateral = delta.Unit:Dot(CFrame.Angles(0,f.Yaw,0).RightVector)
			end
			local contact = Pose.advance(f.Pose, delta.Magnitude, dt, rotation, lateral)
			local faintAge = t-f.Faint
			f.Pose.Down = math.clamp(math.min(faintAge/.25,(1.6-faintAge)/.4),0,1)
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
			if cast and not cast.NoRetreat then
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
					local reach = 0
					if target and (lunge > 0 or f.Dash > 0) then
						local actual = (target.Model:GetPivot().Position - f.Pos) * Vector3.new(1, 0, 1)
						if actual.Magnitude > 0.01 then
							dir = actual
							reach = math.max(0, actual.Magnitude - target.Radius * 0.65 - motion.Width * 0.62)
						end
					end
					local advance = math.max(lunge, f.Dash)
					offset += dir.Unit * (advance * reach - (f.Knock * 2 + back) * (1 - advance))
				end
			end
			offset += Vector3.new(0, jumpY, 0)
			local leapPose = f.Leap and f.Leap.Pose
			if leapPose then
				tilt += leapPose.X
				roll += leapPose.Y
			end
			-- Antecipação inclina para trás; o bote inclina para frente.
			local lean = crouch * 0.14 - lunge * 0.19
			if f.Pose.Fx and not f.Pose.Flyer then
				-- Quadrúpedes compridos (Dewy, Loom) inclinam menos e giram
				-- sobre o apoio da frente ou de trás durante o bote.
				local front = f.Pose.Bones.FootL
				local rear = f.Pose.Bones.RearL
				local body = f.Pose.Body
				if body and front and rear and lean ~= 0 then
					local support = if lean<0 then front else rear
					local reach = math.abs(body.CFrame:PointToObjectSpace(support.WorldPosition).Z)
					lean *= math.min(1, f.Height*.32/math.max(.01,reach))
					offset += Vector3.yAxis*(reach*math.abs(math.sin(lean)))
				end
			end
			tilt += lean
			-- Desmaio: tomba de lado, fica um instante e levanta.
			if f.Pose.Down>0 then
				roll += (math.rad(85)-f.Pose.Style.Profile.Fall)*f.Pose.Down
				local center = f.Height*.5
				offset += Vector3.yAxis*(math.abs(math.sin(roll))*motion.Width*.5+center*(math.abs(math.cos(roll))-1))
			end
			if contactPose or t >= (f.HitStop or 0) then
				local pivot = CFrame.new(f.Pos + offset) * CFrame.Angles(0, f.Yaw + turn, 0) * CFrame.Angles(tilt, 0, roll)
				if f.Pose.Name == "Bloomback" and f.DashStart and f.DashTravel then
					-- Gira pelo centro do corpo, sem enterrar a cabeça no chão.
					local a = math.clamp((t - f.DashStart) / f.DashTravel, 0, 1)
					local radius = f.Height * .5
					pivot *= CFrame.new(0, radius * (1 + .42 * math.sin(a * math.pi)), 0)
						* CFrame.Angles(-2 * math.pi * a, 0, 0) * CFrame.new(0, -radius, 0)
				end
				local suction = BenchOrbs.suctionPivot(f.Model, f.Height)
				f.Model:PivotTo(if suction then CFrame.new(suction) * pivot.Rotation else pivot)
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
	f.Cast = { Start = cast.Start, Until = math.min(cast.Until, os.clock()), Heavy = cast.Heavy, Radius = cast.Radius, NoRetreat = cast.NoRetreat }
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
-- SkillLaunch solta o golpe. Cada SkillUsed confirma um contato.
local function castSkill(payload: any)
	local f = followerById(payload.CreatureId)
	if not f then
		return
	end
	local mine = payload.UserId == localPlayer.UserId
	local color = creatureColor(f.Model, payload.Species)
	local entrance = payload.Slot == 0
	if mine then VariantFx.cast(f.Model, f.Height) end
	local heavy = payload.Heavy == true or entrance
	local windup = payload.Windup or 0.6
	local now = os.clock()
	endCast(f)
	Pose.prepare(f.Pose,now,windup,payload.Kind=="Projectile")
	if payload.Slot == Config.Skills.AwakeningSlot then
		f.Ready = false
		clearAura(f)
	end
	if not mine then
		f.Cast = { Start=now, Until=now+windup, Heavy=heavy, Radius=0, NoRetreat=entrance }
		flashModel(f.Model,color,.32,windup)
		return
	end
	local radius = math.max(5, f.Height * 1.9)*Kit.weight(payload.Slot)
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
	Particles.focus(orb,color,radius*1.32,windup)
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
	f.Cast = { Start = now, Until = now + windup, Heavy = heavy, Orb = orb, Ring = ring, Glow = glow, Banner = banner, Radius = radius, NoRetreat = entrance }
	if f.Pose.Name == "Bloomback" then
		f.Pose.Cast, f.Pose.Contact, f.Pose.Duration = payload.Kind, now + windup, windup
	end
	Juice.burst(f.Pos + Vector3.new(0, 0.4, 0), color, if heavy then 5 else 3, "dust", .72)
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
		f.Pose.PowerAt, f.Pose.Cast, f.Pose.Contact = -10, "", 0
		Juice.burst(f.Pos + Vector3.new(0, f.Height * 0.5, 0), Color3.fromRGB(200, 200, 210), 10, "dust", 1)
		Audio.playAt("CaptureMiss", f.Pos, { volume = 0.4, pitch = 1.2 })
	end
	endCast(f, payload.UserId == localPlayer.UserId)
end

-- Projétil (bola neon) do ponto A ao B; chama onHit ao chegar.
local function projectile(from: Vector3, to: Vector3, color: Color3, size: number, duration: number, target: Model?, warning: BasePart?, normal: Vector3?, quill: number?)
	local ball = Instance.new("Part")
	ball.Shape = Enum.PartType.Ball
	ball.Anchored = true
	ball.CanCollide = false
	ball.CanQuery = false
	ball.CanTouch = false
	ball.CastShadow = false
	ball.Material = Enum.Material.Neon
	ball.Color = color:Lerp(Color3.new(1,1,1),.72)
	ball.Size = if quill then Vector3.new(.32,.32,2.1) else Vector3.one * (size*.65)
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
	-- Dois fios em hélice acompanham a tangente do arco nos disparos grandes.
	local braided = size >= 1.4
	if braided then
		for side = -1, 1, 2 do
			local inner = a0:Clone()
			inner.Position = Vector3.xAxis * size * side * 0.54
			inner.Parent = ball
			local outer = a1:Clone()
			outer.Position = Vector3.xAxis * size * side * 0.69
			outer.Parent = ball
			local ribbon = trail:Clone()
			ribbon.Attachment0, ribbon.Attachment1 = inner, outer
			ribbon.Lifetime = 0.15
			ribbon.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.5), color)
			ribbon.Parent = ball
		end
	end
	ball.Parent = Juice.folder()
	local stopPlasma = Particles.coat(ball,color,size)
	local mid = from:Lerp(to, 0.5) + Vector3.new(0, if normal then 0 else (to - from).Magnitude * 0.15, 0)
	if quill and (to-from).Magnitude > .01 then
		mid += CFrame.lookAt(from,to).RightVector * (quill-2) * 5
	end
	local height = if target then target:GetExtentsSize().Y * 0.5 else 0
	local start = os.clock()
	table.insert(flights, function(now: number): boolean
		if (warning and not warning.Parent) or (target and not target.Parent) then
			ball:Destroy()
			return true
		end
		local a = math.clamp((now - start) / duration, 0, 1)
		if target then to = target:GetPivot().Position + Vector3.yAxis * height end
		-- Curva de Bézier quadrática: arco bonito.
		local p = from:Lerp(mid, a):Lerp(mid:Lerp(to, a), a)
		local tangent = (mid - from):Lerp(to - mid, a)
		if (braided or quill) and tangent.Magnitude > 0.001 then
			local up = if math.abs(tangent.Unit.Y) > 0.99 then Vector3.xAxis else Vector3.yAxis
			ball.CFrame = CFrame.lookAt(p, p + tangent, up) * CFrame.Angles(0, 0, a * math.pi * 2)
		else
			ball.Position = p
		end
		if a >= 1 then
			if normal then SpellFx.surface(to,normal,color,"Bolt",false) end
			-- Deixa o rastro terminar antes de sumir.
			ball.Transparency = 1
			light.Enabled = false
			stopPlasma()
			task.delay(0.3, function()
				ball:Destroy()
			end)
			return true
		end
		return false
	end)
end

-- Vantagem elemental (Config/Elements): número laranja e maior; desvantagem: cinza e menor.
local STRONG = Color3.fromRGB(255, 150, 60)
local WEAK = Color3.fromRGB(165, 170, 185)
local function damageText(position: Vector3, amount: number, crit: boolean, big: boolean?, relation: string?)
	if amount <= 0 then
		return
	end
	local size = (if big then 60 elseif crit then 46 else 34) + (if relation == "Strong" then 8 elseif relation == "Weak" then -6 else 0)
	local color = if crit then Theme.Gold elseif relation == "Strong" then STRONG elseif relation == "Weak" then WEAK elseif big then Theme.Gold else Color3.new(1, 1, 1)
	Juice.worldText(position, if crit then `{amount}!` else tostring(amount), color, size)
end

-- "Super efetivo!" / "Pouco efetivo…" sobre quem apanhou (Lib/ElementFx). petAttacks: quem bateu foi a
-- criatura do jogador (senão, o selvagem bateu nela).
local function elementCue(key: string, position: Vector3, relation: string?, mine: boolean, payload: any, petAttacks: boolean)
	if relation ~= "Strong" and relation ~= "Weak" then
		return
	end
	-- No boneco, o elemento que eu vejo é o do MEU boneco: o aviso dos outros não faria sentido.
	if not mine and string.sub(tostring(payload.SpawnId), 1, 5) == "Dummy" then
		return
	end
	local f = payload.CreatureId and followerById(payload.CreatureId)
	local w = payload.SpawnId and wildBySpawn[payload.SpawnId]
	local petEl = if f and f.Model then f.Model:GetAttribute("Element") :: string? else nil
	local wildEl = if w and w.Model then w.Model:GetAttribute("Element") :: string? else nil
	if petAttacks then
		ElementFx.cue(key, position, relation, petEl, wildEl, mine)
	else
		ElementFx.cue(key, position, relation, wildEl, petEl, mine)
	end
end

-- Poderes com efeito visual próprio abaixo; os demais caem no efeito do seu tipo (Strategy).
local HEAVY_VFX = { Projectile = "Barrage", Area = "Nova", Dash = "Rush" }
local KIND_VFX = { Projectile = "Bolt", Area = "Burst", Dash = "Dash", Heal = "Heal", Shield = "Shield" }

-- Bolha de escudo no Domador (poder Escudo e entradas com escudo).
local function shieldBubble(payload: any, color: Color3)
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
		Particles.guard(bubble,color,payload.Shield or 5)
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
end

-- Contexto dos efeitos de poder (Lib/PowerFx).
local function powerCtx(payload: any, f: Follower?, wild: Wild?, color: Color3, mine: boolean): PowerFx.Ctx
	local ext = if wild then wild.Model:GetExtentsSize() else Vector3.one
	local team = {}
	for model, member in followers do
		if model:GetAttribute("OwnerUserId") == payload.UserId then
			table.insert(team, { Pos = member.Pos, Height = member.Height })
		end
	end
	return {
		Creature = if f then f.Model else nil,
		Height = if f then f.Height else 2,
		Ground = if f then f.Pos else nil,
		From = if f then f.Model:GetPivot().Position + Vector3.yAxis * (f.Height * 0.55) else nil,
		Wild = if wild then wild.Model else nil,
		Base = if wild then wild.Base.Position else nil,
		Radius = if wild then wild.Radius else 3,
		Target = if wild then aimPoint(wild) else nil,
		TargetHeight = ext.Y,
		Color = color,
		Mine = mine,
		Follower = function(id: string): (Vector3?, number)
			local member = followerById(id)
			if member then
				return member.Pos, member.Height
			end
			return nil, 0
		end,
		Team = team,
	}
end

local function playSkill(payload: any, launch: boolean)
	local wild = wildBySpawn[payload.SpawnId]
	local f = followerById(payload.CreatureId)
	local mine = payload.UserId == localPlayer.UserId
	local color = creatureColor(if f then f.Model else nil, payload.Species)
	local def = Config.Skills.ById[payload.Skill]
	local skill = payload.VfxAs or (payload.Heavy and HEAVY_VFX[payload.Kind]) or KIND_VFX[payload.Kind]
	local weight = Kit.weight(payload.Slot)
	local from = if f then f.Model:GetPivot().Position + Vector3.yAxis * (f.Height * 0.55) else nil
	local ext = if wild then wild.Model:GetExtentsSize() else Vector3.one
	local tpos = if wild then aimPoint(wild) else nil
	if launch then
		endCast(f, mine)
		if mine and payload.Slot == 0 and tpos and def then
			EntranceFx.launch(def,tpos,payload.Travel,color)
		end
		if mine and payload.Slot ~= Config.Skills.AwakeningSlot then Juice.fovPunch(-4*weight, 0.3) end
		if payload.Slot == Config.Skills.AwakeningSlot and f and f.Model.Parent then
			local gold = Theme.Gold
			f.Ready = false
			clearAura(f)
			flashModel(f.Model,gold,.68,.32)
			if mine then
				SwapBanner.show(payload.Species,payload.Skill,gold,f.Model:GetAttribute("Stage"),true)
				PowerFx.awaken(payload,powerCtx(payload,f,wild,color,true),Config.CombatStyles.species(payload.Species).Shot)
				Audio.playAt("EggReveal",f.Pos,{volume=.62,pitch=1.08})
				Juice.fovPunch(-9,.38)
			else
				Juice.burst(f.Pos,gold,6,"star",.85)
			end
		end
		if mine and payload.Slot == 0 and payload.Shield then
			shieldBubble(payload, color)
		end
		-- Entregas novas (raio, erupção, maldição, chuva, zona, invocação, cura no tempo).
		if payload.Kind == "Area" and tpos and wild and mine and payload.Slot ~= 0 then
			-- O círculo converge na posição do contato durante a viagem.
			local part = wild.Model.PrimaryPart
			if part then Particles.focus(part,color,weight*3,payload.Travel) end
		end
		if not mine and payload.Kind ~= "Projectile" and payload.Kind ~= "Dash" then
			if from then
				local tint = if payload.Kind=="Heal" or payload.Kind=="Regen" then Color3.fromRGB(83,255,164)
					elseif def and def.Fortify then Config.Classes.Effects.Fortify.Color else color
				Juice.burst(from,tint,4,"energy",.65)
			end
			return
		end
		if mine and payload.Slot ~= 0 and PowerFx.launch(payload, powerCtx(payload, f, wild, color, mine)) then
			if f and payload.Kind ~= "Beam" then
				f.JumpT, f.JumpH = 0, if payload.Heavy then 2 else 1
			end
			return
		end
		if payload.Kind == "Projectile" and from and tpos then
			if f then f.JumpT, f.JumpH = 0, 1 end
			-- Poder compartilhado: a cara do tiro é a da espécie (pedra, nota, água…, Config.CombatStyles.Shot).
			local style = Config.CombatStyles.BySpecies[payload.Species]
			local shot = if style then style.Shot else nil
			local spread = def and def.Spread == true
			local function fire(index: number)
				if not wild or not wild.Model.Parent or wild.Model:GetAttribute("Stunned") then return end
				local start = if f and f.Model.Parent then f.Model:GetPivot().Position + Vector3.yAxis * (f.Height * 0.55) else from
				if f then f.ShotFired = os.clock() end
				if mine and (not shot or payload.Surface) then Audio.playAt("LassoThrow",start,{volume=.4,pitch=1.3/weight}) end
				if shot and not payload.Surface then
					local size = ShotFx.size(shot,if f then f.Height else 3,payload.Hits>1,weight)
					if f then start = ShotFx.origin(shot,f.Model:GetPivot(),f.Height,tpos) end
					local fan = if spread then (index - (payload.Hits + 1) / 2) * math.max(3,size*1.28) else nil
					ShotFx.launch(shot,start,tpos,payload.Travel,wild.Model,mine and index==1,size,fan,not mine)
				else
					projectile(start, payload.Surface or tpos, color, if payload.Hits > 1 then 1 else 1.4,
						payload.Travel, if payload.Surface then nil else wild.Model, nil, payload.Normal,
						if spread then index else nil)
				end
			end
			fire(1)
			for i = 2, payload.Hits do task.delay((i - 1) * payload.Interval, fire, i) end
		elseif payload.Kind == "Area" and f then
			f.JumpT, f.JumpH, f.JumpDuration = 0, if skill == "Nova" then 5 else 2, payload.Travel
		elseif payload.Kind == "Dash" and f then
			local function dash()
				if not f or not f.Model.Parent or not wild or not wild.Model.Parent or wild.Model:GetAttribute("Stunned") then return end
				local owner = Players:GetPlayerByUserId(payload.UserId)
				if owner and owner:GetAttribute("ActiveCreature") == payload.CreatureId and owner:GetAttribute("BattleTarget") == payload.SpawnId then
					f.DashStart, f.DashTravel = os.clock(), payload.Travel
					if mine then Particles.leap(f.Model,f.Height,color,payload.Travel) end
				end
			end
			dash()
			for i = 2, payload.Hits do task.delay((i - 1) * payload.Interval, dash) end
		elseif skill == "Heal" and f then
			local top = f.Pos + Vector3.new(0, f.Height + 1, 0)
			local green = Color3.fromRGB(83,255,164)
			Particles.heal(f.Pos,f.Height)
			Juice.worldText(top + Vector3.new(0, 1, 0), `+{payload.Healed}`, green, 40)
			Audio.playAt("Sparkle", top, { volume = 0.7, pitch = 1.2 })
		elseif skill == "Shield" then
			-- Escudo com Espinhos ganha a cor dos Espinhos; com cura, partículas e o número.
			if def and def.Thorns then color = Config.Classes.Effects.Thorns.Color
			elseif def and def.Fortify then color = Config.Classes.Effects.Fortify.Color end
			if def and (def.Heal or 0) > 0 and f then
				Particles.heal(f.Pos,f.Height)
				if (payload.Healed or 0)>0 then Juice.worldText(f.Pos+Vector3.yAxis*(f.Height+1),`+{payload.Healed}`,Color3.fromRGB(83,255,164),36) end
			end
			shieldBubble(payload, color)
			if f then
				f.JumpT, f.JumpH = 0, 1
			end
		end
		return
	end
	local function impact(scale: number)
		local progress = (payload.Index-1)/math.max(1,payload.Hits-1)
		local ramp = if def and def.Ramp then .8+.4*progress else 1
		scale *= weight*ramp*(if mine then 1 else .52)
		if not wild or not tpos then
			return
		end
		-- Hit-stop: atacante e alvo congelam um instante para o golpe "pesar".
		local stop = os.clock() + (if payload.Index < payload.Hits then 0.025 else 0.05 + 0.035 * scale)
		wild.HitStop = stop
		if f and not Config.Skills.Persist[payload.Kind] then
			f.HitStop = stop
			if payload.Kind == "Dash" then f.ContactUntil = stop end
			if payload.Kind == "Area" then f.JumpT, f.JumpDuration = 1, nil end
		end
		wild.Impulse = math.max(wild.Impulse, 0.8 * scale)
		wild.Spin += 0.4 * scale
		wild.Pose.HitAt = stop
		local last = payload.Index == payload.Hits
		Kit.contact(if f then f.Model else nil,tpos,color,payload.Kind,weight*ramp*(if last then 1.18 else .62),mine,last)
		flashModel(wild.Model, Color3.new(1, 1, 1), 0.7, 0.2)
		if from then
			local push = Vector3.new(tpos.X - from.X, 0, tpos.Z - from.Z)
			if push.Magnitude > 0.01 then
				wild.Knock += push.Unit * (0.8 * scale)
			end
		end
		if not mine then return end
		if payload.Kind=="Projectile" and f then
			local shot = Config.CombatStyles.species(payload.Species).Shot
			ShotFx.contact(shot,tpos,wild.Base.Position,ShotFx.size(shot,f.Height,payload.Hits>1,weight),last)
		end
		local spread = (payload.Index - (payload.Hits + 1) / 2) * 1.25
		local right = if workspace.CurrentCamera then workspace.CurrentCamera.CFrame.RightVector else Vector3.xAxis
		damageText(tpos + right * spread + Vector3.yAxis * (ext.Y * 0.6 + 1), payload.Damage, payload.Crit, scale >= 2, payload.Element)
		if payload.Crit and payload.Index == 1 then Juice.burst(tpos,Theme.Gold,3,"slash",1) end
		if payload.Index == 1 then
			elementCue(payload.SpawnId, tpos + Vector3.yAxis * (ext.Y * 0.6 + 2.6), payload.Element, mine, payload, true)
		end
		if mine then
			Juice.shake(0.1 * scale)
			if scale >= 1.5 then
				Feedback.pulse(true)
				Juice.fovPunch(-3, 0.26)
				Juice.burst(tpos, color, 5, "comet", .88)
			end
		end
	end
	if not wild or not tpos then return end
	local final = payload.Index == payload.Hits
	if not mine then
		if (payload.Damage or 0)>0 then impact(if final then 1 else .58) end
		return
	end
	if f and (payload.Damage or 0) > 0 and (payload.Index == 1 or final) then
		-- Variante: assinatura do elemento no acerto (brasas, respingo, folhas, pedras, runas...).
		VariantFx.impact(f.Model, tpos, if final then 1.2 else 0.8)
	end
	-- Status, cura do time, dreno, detonar; entregas novas têm contato próprio.
	local ctx = powerCtx(payload, f, wild, color, mine)
	PowerFx.used(payload, ctx)
	local custom = if payload.Slot ~= 0 then PowerFx.contact(payload, ctx) else nil
	if custom or (payload.Damage or 0) <= 0 then
		if custom and (payload.Damage or 0) > 0 then
			impact(custom)
		end
		return
	end
	if payload.Slot == 0 then
		if def then EntranceFx.contact(def,wild.Base.Position,tpos,color,payload.Index,final) end
		impact(if final then 1.85 else .52)
	elseif not final then
		impact(if skill == "Rush" then 0.85 else 0.48)
	elseif skill == "Nova" then
		local ground = wild.Base.Position
		Juice.groundBreak(ground,color,math.min(11,wild.Radius+6))
		Juice.burst(tpos,color,2,"lightning",1.8)
		task.delay(.115,function()
			Juice.shockwave(ground,color:Lerp(Color3.new(1,1,1),.4),wild.Radius+9)
		end)
		impact(2.5)
		Audio.playAt("CollectBig", ground, { volume = 0.8, pitch = 0.7 })
		if mine then Juice.flash(color, 0.35) end
	elseif skill == "Barrage" then
		Juice.shockwave(wild.Base.Position, color, wild.Radius + 10)
		impact(2.2)
		if mine then Juice.flash(color, 0.25) end
	elseif skill == "Rush" or skill == "Burst" then
		Juice.groundBreak(wild.Base.Position, color, wild.Radius + (if skill == "Rush" then 9 else 6))
		impact(if skill == "Rush" then 2.4 else 1.3)
		if mine and skill == "Rush" then Juice.flash(color, 0.3) end
	else
		impact(if skill == "Dash" then 1.2 elseif skill == "Shield" then 0.8 else 1)
	end
end
local function clearSlam(spawnId: string)
	SlamFx.clear(spawnId)
	for i=1,2 do SlamFx.clear(spawnId.."_"..i) end
	local wild = wildBySpawn[spawnId]
	if wild then wild.ChargeUntil = 0 wild.Pose.Cast = "" end
end

local function slamCharge(payload: any)
	clearSlam(payload.SpawnId)
	local remaining = payload.Impact - workspace:GetServerTimeNow()
	if remaining <= 0 then return end
	if payload.OnCreature then
		-- Mirando a criatura em campo: ela finca o pé no círculo (o servidor mirou onde ela está).
		local target = followerById(payload.CreatureId)
		if target then
			target.Pin = { Pos = payload.Position, Until = os.clock() + remaining + 0.2 }
			-- Marcado pela artimanha: este golpe pesa mais; a troca salva.
			if payload.Marked and payload.UserId == localPlayer.UserId then
				Juice.worldText(target.Pos + Vector3.yAxis * (target.Height + 2.6), Locale.t("trick.marked"), Config.WildTricks.FoeColor.Mark, 34)
			end
		end
	end
	local mine = payload.UserId == localPlayer.UserId
	local ring = SlamFx.start(payload, mine)
	for i,p in payload.Branches or {} do
		local branch = table.clone(payload)
		branch.Position, branch.SpawnId = p, payload.SpawnId.."_"..i
		SlamFx.start(branch, false)
	end
	local color = ring.Color
	local wild = wildBySpawn[payload.SpawnId]
	if wild then
		-- Carregando: agacha, treme e pisca vermelho até soltar o golpe.
		wild.ChargeUntil = os.clock() + remaining
		wild.Pose.Cast = payload.Move or ""
		wild.Pose.Contact = wild.ChargeUntil
		wild.Pose.Duration = payload.Delay
		local model = wild.Model
		task.spawn(function()
			local stop = os.clock() + remaining
			while os.clock() < stop and model.Parent and ring.Parent do
				flashModel(model, color, 0.55, 0.25)
				Juice.burst(wild.Base.Position + Vector3.new(0, 1, 0), color, 3, "energy", 0.7)
				task.wait(0.28)
			end
		end)
		Audio.playAt("Roar", wild.Base.Position, { volume = 0.5, pitch = if payload.Heavy then 1.05 else 1.6 })
		-- Arremesso: perto do fim da carga ele lança uma bola de energia que cai no círculo na hora do dano.
		if payload.Move then return end
		local FLIGHT = math.min(0.45, remaining)
		task.delay(math.max(0, remaining - FLIGHT), function()
			if not model.Parent or not ring.Parent then
				return
			end
			local _, ext = model:GetBoundingBox()
			local from = wild.Base.Position + Vector3.new(0, ext.Y * 0.8, 0)
			wild.Impulse = math.max(wild.Impulse, 1.2)
			Juice.burst(from, color, 1, "energy", 1.2)
			Audio.playAt("LassoThrow", from, { volume = 0.6, pitch = 0.7 })
			projectile(from, payload.Position + Vector3.new(0, 0.5, 0), color, if payload.Heavy then 2.6 else 1.8, math.max(0.01, payload.Impact - workspace:GetServerTimeNow()), nil, ring)
		end)
	end
	if mine and remaining > 0.38 then
		Audio.play("Notify", { pitch = 0.7, volume = 0.6 })
	end
end

local function hurtFollower(payload: any, heavy: boolean)
	local f = followerById(payload.CreatureId)
	if not f or not f.Model.Parent then return end
	local pos = f.Model:GetPivot().Position + Vector3.yAxis * (f.Height * 0.55)
	f.Knock = if heavy then 1 else 0.64
	f.HitStop = os.clock() + (if heavy then 0.085 else 0.045)
	f.Pose.HitAt = f.HitStop
	flashModel(f.Model, Theme.Bad, 0.6, 0.2)
	Juice.impact(pos, Color3.fromRGB(255, 115, 80), if heavy then 0.95 else 0.65)
	Audio.playAt("Hit", pos, { volume = 0.55, pitch = if heavy then 0.64 else 0.86 })
	if payload.UserId == localPlayer.UserId and payload.Damage > 0 then
		Juice.worldText(pos + Vector3.yAxis * (f.Height * 0.55 + 0.6), `-{payload.Damage}`, Theme.Bad, if heavy then 40 else 31)
	end
end

local function slamImpact(payload: any)
	clearSlam(payload.SpawnId)
	local pos: Vector3 = payload.Position
	local wild = wildBySpawn[payload.SpawnId]
	if wild then
		-- Golpe solto: ele se estica para frente (a bola de energia já caiu no círculo).
		wild.ChargeUntil = 0
		wild.Pose.Cast = payload.Move or ""
		wild.Pose.Contact = os.clock()
		wild.Impulse = if payload.Move then 0 else math.max(wild.Impulse, 0.8)
	end
	local heavy = payload.Heavy == true
	if payload.Move then
		EntranceFx.roots(payload.Move,pos,payload.Radius)
		for _,p in payload.Branches or {} do EntranceFx.roots(payload.Move,p,payload.Radius) end
	end
	local color = SlamFx.color(heavy)
	if heavy and not payload.Move then SlamFx.crown(pos, payload.Radius, color) end
	Juice.groundBreak(pos, color, payload.Radius + 2)
	Juice.impact(pos + Vector3.new(0, 1, 0), color, if heavy then 1.5 else 1.1)
	Audio.playAt("Hit", pos, { volume = 0.8, pitch = if heavy then 0.43 else 0.55 })
	local mine = payload.UserId == localPlayer.UserId
	local target = followerById(payload.CreatureId)
	if target then target.Pin = nil end
	if payload.Hit then
		if payload.PetHit and payload.Damage > 0 then
			hurtFollower(payload, true)
			local hurt = followerById(payload.CreatureId)
			if hurt then
				elementCue(payload.CreatureId, hurt.Pos + Vector3.yAxis * (hurt.Height + 2.2), payload.Element, payload.UserId == localPlayer.UserId, payload, false)
			end
		end
		if mine then
			Feedback.pulse(payload.TamerHit == true)
			if not payload.TamerHit then
				Juice.shake(0.2)
				Audio.play("CaptureMiss", { volume = 0.5, pitch = 0.75 })
			end
		end
		if mine and payload.Dodged then
			local hrp = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if hrp then
				Juice.worldText(hrp.Position + Vector3.new(0, 4, 0), Locale.t("battle.counter"), Theme.Gold, 42)
				Juice.burst(hrp.Position, Theme.Energy, 18, "star", 1.1)
				Audio.play("Sparkle", { volume = 0.5, pitch = 1.8 })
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
		Feedback.pulse(false)
		local owner = localPlayer.Character
		local hrp = owner and owner:FindFirstChild("HumanoidRootPart") :: BasePart?
		if payload.Dodged and hrp then
			-- Esquiva no último instante (dentro do círculo, salvo pela invencibilidade): recompensa maior.
			Juice.worldText(hrp.Position + Vector3.new(0, 4, 0), Locale.t("battle.counter"), Theme.Gold, 42)
			Juice.shockwave(hrp.Position - Vector3.yAxis * 2.7, Theme.Gold, 5)
			Juice.burst(hrp.Position, Theme.Energy, 18, "star", 1.1)
			Juice.flash(Theme.Energy, 0.15)
			Audio.play("Sparkle", { volume = 0.5, pitch = 1.8 })
		else
			Juice.worldText(pos + Vector3.yAxis * 3, Locale.t(if payload.Saved then "battle.saved" else "battle.dodge"), Theme.Energy, 34)
			if payload.Saved then
				for model, fl in followers do
					if model:GetAttribute("OwnerUserId") == payload.UserId and model:GetAttribute("CreatureId") ~= payload.CreatureId then
						fl.NextCheer = os.clock() + .12 * ((model:GetAttribute("Index") :: number?) or 1)
					end
				end
			end
		end
	end
end


local trickHints: { [string]: boolean } = {} -- dica de cada efeito de artimanha já mostrada nesta sessão
local function onFx(name: string, payload: any)
	if name == "TamerMagic" then
		local wild = wildBySpawn[payload.SpawnId]
		local pet=followerById(payload.CreatureId)
		local allies: {Vector3} = {}
		local def=Config.Spells.Defs[payload.Id]
		if def and def.Kind=="Heal" and payload.Phase=="Cast" and Config.Spells.form(payload.Mastery or 1,payload.Id,"Team",false) then
			for model,member in followers do
				if member~=pet and model.Parent and model:GetAttribute("OwnerUserId")==payload.UserId then
					table.insert(allies,member.Pos)
				end
			end
		end
		SpellFx.show(payload, wild and wild.Model, pet, allies, spellStars(payload, payload.Id))
	elseif name == "CaptureSuccess" then
		if not payload.Position then
			return
		end
		local color = Config.Rarities[payload.Rarity].Color
		-- Todos veem a criatura domada pular feliz e virar luz até o Domador (TameFx).
		local wild = payload.SpawnId and wildBySpawn[payload.SpawnId]
		if wild and wild.Model.Parent then
			setStars(wild, false)
			removeWild(wild.Model)
			table.insert(flights, tameFx(wild.Model, color, payload.UserId))
		end
		Juice.shockwave(payload.Position, color, 8)
		if payload.UserId ~= localPlayer.UserId then
			-- O próprio jogador já tem a celebração na tela (CaptureController).
			Juice.burst(payload.Position + Vector3.new(0, 2, 0), color, 24, "star")
			Audio.playAt("CaptureSuccess", payload.Position, { volume = 0.5 })
		end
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
			if payload.Ambush then
				-- Emboscada: o selvagem começou a luta.
				local _, ext = wild.Model:GetBoundingBox()
				Juice.worldText(pos + Vector3.yAxis * (ext.Y + 3), Locale.t("battle.ambush"), Color3.fromRGB(255, 90, 80), 48)
				Juice.flash(Color3.fromRGB(255, 60, 60), 0.18)
				Juice.shake(0.25)
			end
		end
	elseif name == "CounterStart" then
		local wild = wildBySpawn[payload.SpawnId]
		local f = followerById(payload.CreatureId)
		if wild and f then
			wild.Lunge = { Start = os.clock(), Follower = f }
		end
	elseif name == "CounterHit" then
		local wild = wildBySpawn[payload.SpawnId]
		if wild and wild.Lunge then
			wild.Lunge.Start = os.clock() - Config.Combat.CounterWindup
			wild.HitStop = nil
		end
		hurtFollower(payload, false)
		local hurt = followerById(payload.CreatureId)
		if hurt then
			elementCue(payload.CreatureId, hurt.Pos + Vector3.yAxis * (hurt.Height + 2.2), payload.Element, payload.UserId == localPlayer.UserId, payload, false)
		end
	elseif name == "BattleHit" then
		local wild = wildBySpawn[payload.SpawnId]
		if not wild or not wild.Model.Parent then return end
		local f = followerById(payload.CreatureId)
		local crit = payload.Crit == true
		local color = if crit then Theme.Gold elseif f then creatureColor(f.Model) else Theme.Energy
		local height = wild.Model:GetExtentsSize().Y
		local center = aimPoint(wild)
		local point = center
		local rhythm = Config.CombatStyles.rhythm(if f then f.Pose.Name else nil)
		local stop = os.clock() + (if crit then 0.085 else 0.04)*rhythm
		local shot = payload.Kind == "Shot" -- tiro do estilo à distância/híbrido (Lib/ShotFx): sem bote
		if f and f.Model.Parent then
			local from = f.Model:GetPivot().Position + Vector3.yAxis * (f.Height * 0.5)
			local delta = (center - from) * Vector3.new(1, 0, 1)
			if delta.Magnitude > 0.01 then
				local depth = math.min(delta.Magnitude * 0.75, wild.Radius * (if shot then 0.4 else 0.58))
				point = center - delta.Unit * depth
				wild.Knock += delta.Unit * (if crit then 0.72 else 0.35)
			end
			if not shot then
				f.ContactUntil = stop
			end
		end
		wild.HitStop = stop
		wild.Impulse = math.max(wild.Impulse, if crit then 0.9 else 0.4)
		wild.Pose.HitAt = stop
		Kit.contact(if f then f.Model else nil,point,color,payload.Kind or "Melee",
			rhythm*(if crit then 1.19 else .81),payload.UserId == localPlayer.UserId,true)
		flashModel(wild.Model, if crit then Theme.Gold else Color3.new(1, 1, 1), 0.6, 0.15)
		if payload.UserId == localPlayer.UserId then
			if shot and f then
				local kind = Config.CombatStyles.species(f.Pose.Name).Shot
				ShotFx.contact(kind,center,wild.Base.Position,ShotFx.size(kind,f.Height),true)
			end
			damageText(center + Vector3.yAxis * (height * 0.5 + 0.7), payload.Damage, crit, nil, payload.Element)
			elementCue(payload.SpawnId, center + Vector3.yAxis * (height * 0.5 + 2.3), payload.Element, true, payload, true)
			if crit then
				Juice.burst(point,Theme.Gold,3,"slash",.86)
				Juice.shake(0.12)
			end
		end
	elseif name == "SpellConfirmed" then
		local wild = wildBySpawn[payload.SpawnId]
		if not wild or not wild.Model.Parent then return end
		local charged = payload.Charged == true
		local mine = payload.UserId == localPlayer.UserId
		local at = wild.Model:GetPivot().Position + Vector3.yAxis * (wild.Model:GetExtentsSize().Y * 0.46)
		local ARCANE = if payload.Finishing then Theme.Gold elseif charged then Color3.fromRGB(255,248,225) else Config.Spells.Pulse
		Particles.spell(at, ARCANE, charged)
		if charged then Juice.shockwave(wild.Base.Position, ARCANE, wild.Radius + 4) end
		Audio.playAt("Sparkle", at, { volume = .42, pitch = if charged then 1.45 else 1.12 })
		flashModel(wild.Model, ARCANE, 0.75, 0.25)
		wild.Impulse = math.max(wild.Impulse, if charged then 1.6 else 0.8)
		Audio.playAt("CaptureHit", at, { volume = 0.8, pitch = if charged then 1.3 else 1.05 })
		Audio.playAt("Hit", at, { volume = 0.5, pitch = if charged then 0.72 else 1.2 })
		if mine then
			Feedback.confirm(charged)
			Juice.shake(if charged then 0.3 else 0.15)
			if charged then Juice.fovPunch(-3, 0.26) end
			local top = at + Vector3.yAxis * (wild.Model:GetExtentsSize().Y * 0.54 + 1)
			if payload.Damage > 0 then
				Juice.worldText(top, if charged then `✦ {payload.Damage}!` else `✦ {payload.Damage}`,
					ARCANE, if charged then 52 else 38)
			end
		end
	elseif name == "SpellCast" then
		-- A curva é visual. A mira e o tempo até o impacto vêm do servidor.
		-- Acertou (servidor decidiu): explode no monstro. Errou: some no fim do alcance ou no chão.
		local caster = Players:GetPlayerByUserId(payload.UserId)
		local char = caster and caster.Character
		local hand = char and (char:FindFirstChild("RightHand") or char:FindFirstChild("Right Arm")) :: BasePart?
		local dir: Vector3 = payload.Dir
		local origin: Vector3 = if hand then hand.Position + dir * 0.55 + Vector3.yAxis * 0.22 else payload.Origin
		local wild = wildBySpawn[payload.SpawnId]
		local mine = payload.UserId == localPlayer.UserId
		local charged = payload.Charged == true
		if char and not mine then Feedback.cast(char, dir, false, charged) end
		local ARCANE = if payload.Finishing then Theme.Gold elseif charged then Color3.fromRGB(255,248,225) else Config.Spells.Pulse
		local distance = payload.Distance or 80
		local endPoint = payload.Origin + dir * distance
		if payload.Hit and wild and wild.Model.Parent then
			endPoint = wild.Model:GetPivot().Position + Vector3.yAxis * wild.Model:GetExtentsSize().Y * 0.46
		end
		Juice.burst(origin, ARCANE, 1, "energy", 0.7)
		Juice.burst(origin, Color3.new(1, 1, 1), 1, "flash", 0.5)
		Audio.playAt("LassoThrow", origin, { volume = 0.6, pitch = if charged then 1.05 else 1.6 })
		Audio.playAt("Sparkle", origin, { volume = 0.6, pitch = 0.75 })

		local orb = Instance.new("Part")
		orb.Shape = Enum.PartType.Ball
		orb.Size = Vector3.one * (if charged then 1.35 else 0.85)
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
		if charged then
			local wings = trail:Clone()
			local left, right = a0:Clone(), a1:Clone()
			left.Position, right.Position = -Vector3.xAxis, Vector3.xAxis
			left.Parent, right.Parent = orb, orb
			wings.Attachment0, wings.Attachment1 = left, right
			wings.Color = ColorSequence.new(ARCANE, Config.Spells.Pulse)
			wings.Transparency = NumberSequence.new(0.28, 1)
			wings.Parent = orb
		end
		local light = Instance.new("PointLight")
		light.Color = ARCANE
		light.Range = 12
		light.Brightness = 3
		light.Parent = orb
		orb.Parent = Juice.folder()
		local mastery=payload.Mastery or (if mine then Config.Spells.levelOf(StateController.data and StateController.data.Grimoire,"Pulse") else 1)
		local stars = spellStars(payload, "Pulse")
		local rings = SpellFx.pulse(orb,charged,mastery,stars)
		local stopPlasma = Particles.coat(orb,ARCANE,if charged then 1.6 else 1)
		local start = os.clock()
		local length = (endPoint - origin).Magnitude
		local duration = payload.Flight
		local arc = if payload.Normal then 0 else math.min(3.6, length * 0.14)
		local side = dir:Cross(Vector3.yAxis)
		table.insert(flights, function(now: number): boolean
			local a = math.clamp((now - start) / duration, 0, 1)
			local u = a * (0.65 + 0.35 * a)
			if payload.Hit and wild and wild.Model.Parent then
				endPoint = wild.Model:GetPivot().Position + Vector3.yAxis * (wild.Model:GetExtentsSize().Y * 0.46)
			end
			local point = origin:Lerp(endPoint, u) + Vector3.yAxis * (4 * u * (1 - u) * arc)
				+ side * (math.sin(u * math.pi * 2) * arc * 0.35)
			orb.CFrame = CFrame.lookAlong(point, dir) * CFrame.Angles(0, 0, a * math.pi * 2)
			rings(a)
			if a < 1 then
				return false
			end
			stopPlasma()
			orb.Transparency = 1
			light.Enabled = false
			task.delay(0.3, function()
				orb:Destroy()
			end)
			if payload.Normal then
				SpellFx.surface(endPoint,payload.Normal,ARCANE,if charged then "Charged" else "Pulse",mine,mastery,stars)
			elseif not payload.Hit then
				-- Sem superfície até o alcance máximo.
				Juice.burst(endPoint, ARCANE, 8, "specs", 0.8)
				Juice.burst(endPoint, Color3.fromRGB(200, 190, 230), 3, "dust", 0.6)
				Audio.playAt("CaptureMiss", endPoint, { volume = 0.35, pitch = 1.4 })
				if mine then
					Juice.worldText(endPoint + Vector3.new(0, 2, 0), Locale.t("battle.miss"), Color3.fromRGB(200, 200, 220), 30)
				end
			end
			return true
		end)
	elseif name == "SkillCast" then
		castSkill(payload)
	elseif name == "SkillFizzled" then
		fizzleSkill(payload)
	elseif name == "SkillLaunch" then
		playSkill(payload, true)
	elseif name == "SkillUsed" then
		playSkill(payload, false)
	elseif name == "ChargeCancelled" then
		clearSlam(payload.SpawnId)
		if payload.Interrupted then
			local wild = wildBySpawn[payload.SpawnId]
			if wild then
				wild.Spin += math.pi
				wild.Impulse = math.max(wild.Impulse, 1.2)
				PowerFx.slamInterrupted(wild.Base.Position)
			end
		end
	elseif name == "SkillInterrupted" then
		local f = followerById(payload.CreatureId)
		if payload.Released then
			PowerFx.beamReleased(payload.CreatureId, if f then f.Pos else nil, if f then f.Height else 2)
			return
		end
		PowerFx.beamBroken(payload.CreatureId, if f then f.Pos else nil, if f then f.Height else 2, payload.UserId == localPlayer.UserId)
	elseif name == "Reaction" or name == "ElementState" then
		local wild = wildBySpawn[payload.SpawnId]
		local mine = payload.UserId == localPlayer.UserId
		if wild and (mine or not wild.Model:GetAttribute("Dummy")) then
			local def = Config.Elements.ById[payload.Element]
			local color = if def then def.Color else Color3.new(1, 1, 1)
			ReactionFx.play(wild.Model, wild.Base.Position, payload, color, mine)
			flashModel(wild.Model, color, 0.4, 0.18)
			if mine and name == "Reaction" and not payload.Resisted then
				wild.HitStop = math.max(wild.HitStop or 0, os.clock() + 0.085)
			end
		end
	elseif name == "TeamBuff" then
		-- Efeito de equipe aplicado (Config/Classes): nome do efeito sobe do Runan, explosão na cor e som.
		local f = followerById(payload.CreatureId)
		local mine = payload.UserId == localPlayer.UserId
		if f and f.Model.Parent then
			local height = f.Model:GetExtentsSize().Y
			for i, effect in payload.Effects or {} do
				local def = Config.Classes.Effects[effect]
				if def then
					task.delay((i - 1) * 0.14, function()
						if not f.Model.Parent then return end
						if mine then Juice.worldText(f.Pos + Vector3.yAxis * (height + 1.6 + (i - 1) * 1.2), Locale.t("fx.pop." .. effect), def.Color, 36) end
						Juice.burst(f.Pos + Vector3.yAxis * height * 0.5, def.Color, if mine then 12 else 4, "specs", 1.1)
					end)
				end
			end
			Audio.playAt("EggShimmer", f.Pos, { volume = if mine then 0.75 else 0.4, pitch = 1.25 })
			local first = Config.Classes.Effects[(payload.Effects or {})[1]]
			if mine and first then
				Juice.flash(first.Color, 0.12)
			end
		end
	elseif name == "Inspired" then
		-- Quem entrou aproveitou o Inspirar: recargas pela metade.
		local f = followerById(payload.CreatureId)
		local color = Config.Classes.Effects.Inspire.Color
		if f and f.Model.Parent then
			local height = f.Model:GetExtentsSize().Y
			local mine = payload.UserId == localPlayer.UserId
			if mine then Juice.worldText(f.Pos + Vector3.yAxis * (height + 2.4), Locale.t("fx.inspired"), color, 34) end
			Juice.burst(f.Pos + Vector3.yAxis * height * 0.5, color, if mine then 14 else 4, "star", 1.2)
			Audio.playAt("Sparkle", f.Pos, { volume = 0.6, pitch = 1.4 })
		end
	elseif name == "AwakenReady" then
		-- Energia Rúnica chegou a 100%: o Runan brilha em dourado (o som e o pop do botão ficam no HUD).
		local f = followerById(payload.CreatureId)
		local gold = Color3.fromRGB(255, 214, 110)
		if f and f.Model.Parent then
			local height = f.Model:GetExtentsSize().Y
			f.Ready = true
			local mine = payload.UserId == Players.LocalPlayer.UserId
			if mine then
				Juice.worldText(f.Pos + Vector3.yAxis * (height + 2.4), Locale.t("fx.awakenReady"), gold, 34)
			end
			Juice.burst(f.Pos + Vector3.yAxis * height * 0.5, gold, if mine then 22 else 10, "star", 1.3)
			flashModel(f.Model, gold, 0.5, 0.25)
		end
	elseif name == "ThornsHit" then
		-- Espinhos devolveram parte do golpe ao selvagem.
		local wild = wildBySpawn[payload.SpawnId]
		local color = Config.Classes.Effects.Thorns.Color
		if wild then
			local cf, ext = wild.Model:GetBoundingBox()
			wild.Pose.HitAt = os.clock()
			local mine = payload.UserId == localPlayer.UserId
			if mine then Juice.worldText(cf.Position + Vector3.yAxis * (ext.Y * 0.5 + 1.4), Locale.t("fx.thornsHit", { n = payload.Damage or 0 }), color, 32) end
			Juice.burst(cf.Position, color, if mine then 10 else 3, "shards", 1)
			flashModel(wild.Model, color, 0.4, 0.15)
			Audio.playAt("CaptureHit", cf.Position, { volume = 0.5, pitch = 1.5 })
		end
	elseif name == "StatusTick" then
		local wild = wildBySpawn[payload.SpawnId]
		if wild then
			local cf, ext = wild.Model:GetBoundingBox()
			if payload.UserId == localPlayer.UserId then PowerFx.statusTick(payload, cf.Position, ext.Y)
			else Juice.burst(cf.Position,Theme.Energy,2,"specs",.5) end
			flashModel(wild.Model, if payload.Kind=="Burn" then Color3.fromRGB(255,120,50) else Color3.fromRGB(150,235,90), 0.45, 0.15)
		end
	elseif name == "WildCharge" then
		slamCharge(payload)
	elseif name == "WildBlocked" then
		if wildBySpawn[payload.SpawnId] then
			Audio.playAt("LassoThrow",payload.Origin,{volume=.5,pitch=.8})
			projectile(payload.Origin,payload.Position,SlamFx.color(payload.Heavy),
				if payload.Heavy then 2.6 else 1.8,payload.Flight,nil,nil,payload.Normal)
		end
	elseif name == "WildImpact" then
		slamImpact(payload)
	elseif name == "WildTrick" then
		-- Artimanha em aviso (Config/WildTricks): medalhão do poder ao lado do selvagem; ele treme carregando.
		local wild = wildBySpawn[payload.SpawnId]
		if wild and wild.Model.Parent then
			wild.Rage = os.clock() + (payload.Delay or 1)
			WildTrickFx.cast(payload, wild.Model)
		end
	elseif name == "WildTrickCancelled" then
		local wild = wildBySpawn[payload.SpawnId]
		if wild then
			wild.Rage = 0
			if payload.Interrupted then
				wild.Pose.HitAt = os.clock() -- tranco de quem foi cortado
			end
		end
		WildTrickFx.cancelled(payload, wild and wild.Model)
	elseif name == "WildTrickUsed" then
		local wild = wildBySpawn[payload.SpawnId]
		if wild and wild.Model.Parent then
			local f = followerById(payload.CreatureId)
			local mine = payload.UserId == localPlayer.UserId
			wild.Rage = 0
			wild.Impulse = math.max(wild.Impulse, 1.3)
			if payload.Self then
				WildTrickFx.watch(wild.Model)
			end
			WildTrickFx.used(payload, wild.Model, f and f.Model, function(from, to, color, size, flight)
				projectile(from, to, color, size, flight)
			end, function()
				hurtFollower(payload, payload.Heavy == true)
			end)
			if payload.Foe and f then
				if payload.Foe == "Root" then
					-- Preso: o Runan finca as patas onde está até soltar (ou trocar).
					f.Pin = { Pos = f.Pos, Until = os.clock() + Config.WildTricks.FoeDuration }
				end
				-- Primeira vez de cada efeito na sessão: uma dica curta de como responder (trocar).
				if mine and not trickHints[payload.Foe] then
					trickHints[payload.Foe] = true
					local value = math.round((Config.WildTricks.Values[payload.Foe] or 0) * 100)
					task.delay(0.5, function()
						local NotifyController = require(script.Parent.NotifyController) :: any
						NotifyController.show(Locale.t("trick.hud." .. payload.Foe, { n = value }), "info")
					end)
				end
			end
		end
	elseif name == "WildHeal" then
		local wild = wildBySpawn[payload.SpawnId]
		if wild and wild.Model.Parent then
			WildTrickFx.heal(payload, wild.Model)
		end
	elseif name == "WildThornsHit" then
		-- Espinhos do selvagem: o golpe do Runan voltou para ele (número já vem no texto dos espinhos).
		local wild = wildBySpawn[payload.SpawnId]
		local f = followerById(payload.CreatureId)
		if wild and wild.Model.Parent then
			WildTrickFx.thorns(payload, wild.Model, f and f.Model)
		end
		hurtFollower({ CreatureId = payload.CreatureId, UserId = payload.UserId, Damage = 0 }, false)
	elseif name == "FoeCleansed" then
		local f = followerById(payload.CreatureId)
		if f and table.find(payload.Effects or {}, "Root") then
			f.Pin = nil
		end
		WildTrickFx.cleansed(payload, f and f.Model)
	elseif name == "TeamXp" then
		-- O time inteiro ganhou XP (vitória ou doma). Quem subiu de nível ganha coluna de luz.
		local mine = payload.UserId == localPlayer.UserId
		local anyUp = false
		local leveled = {}
		for i, g in payload.Gains or {} do
			local f = followerById(g.Id)
			if f then
				local top = f.Pos + Vector3.yAxis * (f.Height + 1.2)
				if mine then
					task.delay((i - 1) * 0.12, function()
						Juice.worldText(top, Locale.t("lvl.xp", { n = payload.Amount }), Color3.fromRGB(255, 226, 120), 26)
					end)
				end
				if (g.Ups or 0) > 0 then
					anyUp = true
					table.insert(leveled, { Name = VariantFx.name(f.Model:GetAttribute("Species") :: string, f.Model:GetAttribute("Variant") :: string?), Level = g.Level })
					task.delay(0.35 + (i - 1) * 0.15, function()
						local pos = f.Pos
						Juice.column(pos, f.Height)
						Juice.shockwave(pos + Vector3.yAxis * 0.2, Theme.Gold, 7)
						Juice.burst(pos + Vector3.yAxis * (f.Height * 0.5), Theme.Gold, 18, "star", 1.1)
						Juice.burst(pos + Vector3.yAxis * 0.4, Color3.fromRGB(255, 240, 190), 12, "spark", 1)
						flashModel(f.Model, Color3.fromRGB(255, 225, 120), 0.75, 0.5)
						f.JumpT, f.JumpH = 0, 1.6
						Juice.worldText(pos + Vector3.yAxis * (f.Height + 2.6), Locale.t("lvl.up", { n = g.Level }), Theme.Gold, 46)
						Audio.playAt("LevelUp", pos, { volume = if mine then 0.9 else 0.45 })
					end)
				end
			end
		end
		if mine and anyUp then
			task.delay(0.5, function()
				Juice.shake(0.25)
				-- Um aviso só: nome de quem subiu, ou "o time" quando foram vários.
				local NotifyController = require(script.Parent.NotifyController) :: any
				if #leveled == 1 then
					NotifyController.show(Locale.t("n.levelUp", { name = leveled[1].Name, n = leveled[1].Level }), "success")
				else
					NotifyController.show(Locale.t("n.teamLevelUp", { n = #leveled }), "success")
				end
			end)
		end
	elseif name == "CreatureFainted" then
		local f = followerById(payload.CreatureId)
		if f then
			f.JumpT, f.JumpH = 0, 1.2
			f.Faint = os.clock()
			f.Ready = false
			clearAura(f)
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
		local mine = payload.UserId == localPlayer.UserId
		if payload.Leap and f then
			-- Troca em luta: quem sai volta para a plateia; quem entra chega do jeito da espécie e ataca.
			local color = creatureColor(f.Model)
			local prev = followerById(payload.PrevId)
			if prev and prev ~= f then
				if prev.Leap then
					endLeap(prev, prev.Leap)
				end
				prev.Leap = nil
				endCast(prev, mine)
				clearAura(prev)
				prev.Pose.PowerAt = -10
				prev.Cast, prev.Pin, prev.DashStart = nil, nil, nil
				local prevColor = creatureColor(prev.Model)
				if not payload.Auto then
					prev.Return = { Start=os.clock(), Dur=payload.Leap, From=prev.Pos }
					prev.NextCheer = os.clock() + payload.Leap + .45
					prev.JumpT = 1
					-- Saída visível: brilho, rastro e um "puf" de luz na cor de quem sai.
					flashModel(prev.Model, Color3.new(1, 1, 1), 0.8, 0.4)
					if mine then Particles.leap(prev.Model, prev.Height, prevColor, payload.Leap) end
					Juice.burst(prev.Pos + Vector3.yAxis * (prev.Height * 0.5), prevColor, 12, "spark", 1)
				end
				Juice.burst(prev.Pos + Vector3.yAxis * 0.4, Color3.fromRGB(205, 185, 150), 8, "dust", 1)
				Juice.burst(prev.Pos + Vector3.yAxis * 1.5, Color3.fromRGB(235, 235, 245), 6, "smoke")
				Audio.playAt("DodgeWhoosh", prev.Pos, { volume = 0.5, pitch = 1.15 })
			end
			if f.Leap then
				endLeap(f, f.Leap)
			end
			f.Return, f.Seat = nil, nil
			-- Quem entra estava na reserva como orbe: estoura do orbe ao lado do Domador e salta dali.
			local fromOrb = BenchOrbs.burst(f.Model)
			if fromOrb then
				f.Pos = Vector3.new(fromOrb.X, groundY(fromOrb) or f.Pos.Y, fromOrb.Z)
				f.Motion.Velocity = Vector3.zero
			end
			local entry = payload.Entry or "Slam"
			local latency = math.clamp(workspace:GetServerTimeNow() + payload.Leap - payload.LandAt, 0, payload.Leap * .65)
			if mine and (entry == "Slam" or entry == "Dash" or entry == "Meteor") then
				Particles.leap(f.Model,f.Height,color,payload.Leap-latency)
			end
			f.Leap = {
				Start = os.clock() - latency, Dur = payload.Leap, From = f.Pos, Height = 7 + f.Height * 0.8,
				Mine = mine, Color = color, Entry = entry, Shell = nil, NextPuff = 0, Stage = 0, Pose = nil,
			}
			f.Pin = nil
			f.JumpT, f.JumpDuration = 1, nil
			Juice.burst(f.Pos + Vector3.yAxis * 0.5, color, if mine then 14 else 4, "spark")
			if mine then Juice.shockwave(f.Pos, color, 5) end
			Audio.playAt("Roar", f.Pos, { volume = 0.8, pitch = 1.2 })
			flashModel(f.Model, color, 0.7, 0.35)
			if mine then
				Audio.play("Equip", { volume = 0.6, pitch = 0.85 })
				Audio.play("CaptureStart", { volume = 0.45, pitch = 1.3 })
				Juice.fovPunch(5, 0.35)
				SwapBanner.show(payload.Species or (f.Model:GetAttribute("Species") :: string?) or "?", payload.Entrance or "GrandEntrance", color, f.Model:GetAttribute("Stage") :: number?)
			end
		elseif f then
			f.JumpT, f.JumpH = 0, 2
			Juice.burst(f.Pos + Vector3.new(0, 2, 0), Theme.Gold, 16, "spark")
			Juice.shockwave(f.Pos, Theme.Gold, 5)
		end
	elseif name == "WildNotice" then
		local wild = wildBySpawn[payload.SpawnId]
		if wild and payload.UserId == localPlayer.UserId then
			Signals.show(wild.Model, "Notice", payload.Duration)
			wild.Impulse = math.max(wild.Impulse, 0.55)
		end
	elseif name == "WildAlert" then
		-- Agressivo viu o Domador: "!" vermelho, ruge, treme de raiva e avança no fim do aviso.
		local wild = wildBySpawn[payload.SpawnId]
		if not wild then
			return
		end
		Signals.show(wild.Model, "Danger", payload.Duration or 0.75)
		wild.Impulse = math.max(wild.Impulse, 1.6)
		wild.Rage = os.clock() + (payload.Duration or 0.75)
		flashModel(wild.Model, Color3.fromRGB(255, 60, 60), 0.6, 0.35)
		Audio.playAt("Roar", wild.Base.Position, { volume = 0.8, pitch = 0.9 })
		if payload.UserId == localPlayer.UserId then
			Audio.play("Notify", { volume = 0.6, pitch = 0.6 })
			Juice.shake(0.1)
		end
	elseif name == "WildFlee" then
		-- Passivo assustado: "!" com gota, pulinho de susto e sai correndo.
		local wild = wildBySpawn[payload.SpawnId]
		if not wild then
			return
		end
		Signals.show(wild.Model, "Flee", 1.05)
		wild.Impulse = math.max(wild.Impulse, 2.2)
		Juice.burst(wild.Base.Position + Vector3.yAxis * 0.4, Color3.fromRGB(205, 185, 150), 8, "dust", 0.9)
		Audio.playAt("UiHover", wild.Base.Position, { volume = 0.7, pitch = 1.9 })
		Audio.playAt("DodgeWhoosh", wild.Base.Position, { volume = 0.35, pitch = 1.3 })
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
		if wild then wild.Lunge = nil end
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
		local wild = wildBySpawn[payload.SpawnId]
		local color = if Config.Rarities[payload.Rarity] then Config.Rarities[payload.Rarity].Color else Theme.Energy
		local mine = payload.UserId == localPlayer.UserId
		local HudController = require(script.Parent.HudController) :: any
		-- Contador da Essência sobe ao vivo, uma bolinha de cada vez (só para quem venceu).
		local onAbsorb: ((number) -> ())? = nil
		if mine then
			HudController.holdGold(payload.Amount)
			local paid, last = 0, false
			onAbsorb = function(f: number)
				if last then return end
				paid += f
				local amount = payload.Amount * f
				if paid >= 0.999 then
					last = true
					amount = payload.Amount * (1 - paid + f)
					local root = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
					Audio.play("CollectBig")
					Juice.worldText((if root then root.Position else pos) + Vector3.new(0, 4, 0), `+{Format.number(payload.Amount)} {Locale.t("hud.gold")}`, Theme.Essence, 52)
					if HudController.GoldTarget then
						Build.pop(HudController.GoldTarget, 0.35)
					end
				end
				HudController.releaseGold(amount)
			end
		end
		if wild and wild.Model.Parent then
			setStars(wild, false)
			removeWild(wild.Model)
			-- Execução: o Runan vira essência na cor do elemento e voa para quem venceu.
			local variant = wild.Model:GetAttribute("Variant") :: string?
			local sp = Config.Species.ById[wild.Model:GetAttribute("Species") :: string]
			local el = sp and Config.Elements.ById[sp.Element]
			local essence = if variant then VariantFx.color(variant) elseif el then el.Color else color
			table.insert(flights, essenceFx(wild.Model, pos, essence, payload.UserId, onAbsorb,wild.Pose.Style.Profile.Fall))
		elseif onAbsorb then
			onAbsorb(1)
		end
		-- Vitória: o time do dono comemora pulando e soltando estrelas, um depois do outro.
		local n = 0
		for model, fl in followers do
			if mine and model:GetAttribute("OwnerUserId") == payload.UserId then
				n += 1
				task.delay(0.75 + 0.15 * n, function()
					fl.JumpT, fl.JumpH = 0, 3.5
					Juice.burst(fl.Pos + Vector3.new(0, fl.Height + 1, 0), Theme.Gold, 10, "star", 0.8)
				end)
			end
		end
		if mine then
			Juice.shake(0.35)
		else
			Audio.playAt("Collect", pos, { volume = 0.5 })
		end
	elseif name == "EssenceHeal" then
		-- Eco Vital: a essência absorvida cura o time (brilho verde e "+N" em cada companheiro).
		local green = Color3.fromRGB(120, 255, 160)
		for model, fl in followers do
			local amount = model:GetAttribute("OwnerUserId") == payload.UserId and payload.Healed[model:GetAttribute("CreatureId")]
			if amount then
				local top = fl.Pos + Vector3.yAxis * (fl.Height + 1)
				Juice.burst(top, green, 10, "spark", 0.8)
				Juice.column(fl.Pos, 3, green, 1)
				Juice.worldText(top, `+{amount}`, green, 36)
			end
		end
		if payload.UserId == localPlayer.UserId then
			Audio.play("Sparkle", { pitch = 1.3, volume = 0.6 })
		end
	elseif name == "BattleEnded" then
		clearSlam(payload.SpawnId)
		if payload.Reason == "Leash" then
			local NotifyController = require(script.Parent.NotifyController) :: any
			NotifyController.show(Locale.t("n.leash"), "error")
		end
	elseif name == "RareCatch" then
		local rarity = Config.Rarities[payload.Rarity]
		local variant = payload.Variant :: string?
		local color = if variant then VariantFx.color(variant) elseif rarity then rarity.Color else Theme.Gold
		local mine = payload.UserId == localPlayer.UserId
		local bits = { VariantFx.name(payload.Species, variant), Locale.t(`rarity.{payload.Rarity}`) }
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
	task.spawn(Particles.preload)
	require(script.Parent.Parent.Lib.TeamBuffFx).start() -- efeitos de equipe no Runan em campo (Config/Classes)
	WildTrickFx.start() -- artimanhas dos selvagens: auras no selvagem e no Runan em campo (Config/WildTricks)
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
	Net.event("BattleState").OnClientEvent:Connect(function(state: any)
		for model,f in followers do
			if model:GetAttribute("OwnerUserId")==localPlayer.UserId then
				local energy = state.Energy and state.Energy[model:GetAttribute("CreatureId")]
				f.Ready = (energy or 0)>=Config.Combat.Awakening.Max
			end
		end
	end)
	Net.event("Fx").OnClientEvent:Connect(onFx)
end

return WorldFxController
