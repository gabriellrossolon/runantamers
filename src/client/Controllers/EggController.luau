--!strict
-- Incubadoras Rúnicas + cena de eclosão (Rework dos Ovos, 22/12/2026). Só visual: o EggService decide.
--  * As 4 incubadoras são modelos do mapa (tag Incubator, atributos Slot e SeatY) no Incubatório
--    Rúnico, atrás do Jardim dos Ovos. Todos veem as mesmas; cada um vê só os PRÓPRIOS ovos nelas.
--  * Por incubadora: placa com estado (trancada / livre / contagem / PRONTO!), ovo no berço girando,
--    luz e faíscas; prompt muda conforme o estado (Liberar / Incubar ovo / Chocar segurando).
--  * Chocar: cena com câmera de cinema; o ovo treme no berço, racha, vaza a luz da raridade e explode;
--    a luz salta para a frente da incubadora e o Runan nasce ali. Curta (com Pular) por padrão;
--    completa no 1º ovo de cada tipo, no ovo inicial e para Épico+ (o servidor manda Full/Reveal).
--  * Ovos achados (ninho, chefe, drop) saltam do lugar, voam até o jogador e entram na bolsa do HUD.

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
local Format = require(Shared.Util.Format)
local CreatureVisual = require(script.Parent.Parent.Lib.CreatureVisual)
local Theme = require(script.Parent.Parent.UI.Theme)
local Build = require(script.Parent.Parent.UI.Build)
local Art = require(script.Parent.Parent.UI.Art)
local EggView = require(script.Parent.Parent.UI.EggView)
local Audio = require(script.Parent.Parent.Lib.Audio)
local Juice = require(script.Parent.Parent.Lib.Juice)
local Commands = require(script.Parent.Parent.Lib.Commands)
local StateController = require(script.Parent.StateController)
local MusicController = require(script.Parent.MusicController)
local HudController = require(script.Parent.HudController)
local NotifyController = require(script.Parent.NotifyController)
local EggBagController = require(script.Parent.EggBagController)

local EggController = {}

local Eggs = Config.Eggs
local localPlayer = Players.LocalPlayer
local camera = workspace.CurrentCamera
local rng = Random.new()

local ROMAN = { "I", "II", "III", "IV", "V", "VI" }
local EGG_SCALE = 0.85 -- ovo no berço (o berço tem ~2,5 de raio)
-- Quantos raios de luz vazam das rachaduras, por raridade (mais raro = mais luz).
local RAYS = { Common = 4, Uncommon = 5, Rare = 7, Epic = 9, Legendary = 12, Secret = 12 }

local playing = false
local cinemaSlot: number? = nil

local function rarityColor(rarity: string): Color3
	local def = Config.Rarities[rarity]
	return if def then def.Color else Color3.new(1, 1, 1)
end

local function eggColor(typeId: string): Color3
	local def = Eggs.Types[typeId]
	return if def then def.Color else Color3.fromRGB(170, 230, 255)
end

local function eggName(typeId: string): string
	return Locale.t(`egg.type.{typeId}`)
end

local function shellColors(typeId: string): { Color3 }
	local c = eggColor(typeId)
	return { c:Lerp(Color3.new(1, 1, 1), 0.65), c:Lerp(Color3.new(1, 1, 1), 0.3), c, c:Lerp(Color3.new(0, 0, 0), 0.25) }
end

local function now(): number
	return workspace:GetServerTimeNow()
end

local function rootPart(): BasePart?
	local character = localPlayer.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- Incubadora física do slot (nil se o mapa ainda não chegou).
local function incubatorModel(slot: number): Model?
	for _, inst in CollectionService:GetTagged(Eggs.Incubators.Tag) do
		if inst:IsA("Model") and inst:GetAttribute("Slot") == slot and inst:IsDescendantOf(workspace) then
			return inst
		end
	end
	return nil
end

-- Berço (onde o ovo apoia) e o "palco": chão na frente da incubadora, virado para o centro.
local function seatOf(model: Model): CFrame
	local seatY = (model:GetAttribute("SeatY") :: number?) or 3.27
	return model:GetPivot() * CFrame.new(0, seatY, 0)
end

local function stageOf(model: Model): CFrame
	local pivot = model:GetPivot()
	local look = pivot.LookVector * Vector3.new(1, 0, 1)
	look = if look.Magnitude > 0.05 then look.Unit else Vector3.new(0, 0, 1)
	local point = pivot.Position + look * 6
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = { model, Juice.folder() }
	if localPlayer.Character then
		table.insert(ignore, localPlayer.Character)
	end
	params.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(point + Vector3.new(0, 6, 0), Vector3.new(0, -20, 0), params)
	local y = if hit then hit.Position.Y else pivot.Position.Y
	return CFrame.lookAt(Vector3.new(point.X, y, point.Z), Vector3.new(point.X, y, point.Z) + look)
end

-- Disco fino com decal virado para cima (círculo mágico, anéis).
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

local function sparkles(parent: Instance, color: Color3, rate: number): ParticleEmitter
	local glint = Instance.new("ParticleEmitter")
	glint.Texture = Juice.PFX.sparkle
	glint.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.35))
	glint.LightEmission = 1
	glint.Rate = rate
	glint.Lifetime = NumberRange.new(0.8, 1.3)
	glint.Speed = NumberRange.new(0.5, 1.5)
	glint.SpreadAngle = Vector2.new(180, 180)
	glint.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.4, 0.45), NumberSequenceKeypoint.new(1, 0) })
	glint.Parent = parent
	return glint
end

---------------------------------------------------------------------------------------------------
-- Incubadoras (estações)
---------------------------------------------------------------------------------------------------

type Station = {
	Slot: number,
	Model: Model,
	Anchor: BasePart,
	Prompt: ProximityPrompt,
	Board: BillboardGui,
	Title: TextLabel,
	Sub: TextLabel,
	Bar: Frame,
	Fill: Frame,
	Cost: Frame,
	CostLabel: TextLabel,
	Light: PointLight,
	Glint: ParticleEmitter,
	Egg: Model?,
	EggType: string?,
	State: string,
	Ends: number,
	Holding: boolean,
	HoldStart: number,
	Charge: number,
	NextTick: number,
	ArriveAt: number, -- ovo voando para o berço: só aparece ao pousar
	Waiting: number, -- pediu ao servidor (prompt volta se não houver resposta)
}
local stations: { [number]: Station } = {}
local readyNotified: { [number]: number } = {}
local firstSync = true

local function clearEgg(st: Station)
	if st.Egg then
		st.Egg:Destroy()
		st.Egg = nil
		st.EggType = nil
	end
end

local function placeEgg(st: Station, typeId: string)
	if st.Egg and st.EggType == typeId then
		return
	end
	clearEgg(st)
	local egg = EggView.clone(typeId)
	if not egg then
		return
	end
	egg:ScaleTo(EGG_SCALE)
	egg:PivotTo(seatOf(st.Model))
	egg.Parent = Juice.folder()
	st.Egg = egg
	st.EggType = typeId
end

local function slotEntry(slot: number): any
	local data = StateController.data
	return data and data.Eggs and data.Eggs.Slots[tostring(slot)]
end

local function stationState(st: Station): (string, any)
	local data = StateController.data
	if not data or not data.Eggs then
		return "Hidden", nil
	end
	local eggs = data.Eggs
	if st.Slot > eggs.Unlocked then
		return if st.Slot == eggs.Unlocked + 1 then "Next" else "Locked", nil
	end
	local entry = eggs.Slots[tostring(st.Slot)]
	if not entry then
		return "Empty", nil
	end
	return if now() >= entry.Ends then "Ready" else "Busy", entry
end

-- Atualiza placa, prompt, ovo e luz da incubadora (a cada 0,25 s e a cada estado novo).
local function refreshStation(st: Station)
	if cinemaSlot then
		st.Board.Enabled = false
		st.Prompt.Enabled = false
		return
	end
	local state, entry = stationState(st)
	local rule = Eggs.Incubators.Unlock[st.Slot]
	local changed = state ~= st.State
	st.State = state
	st.Board.Enabled = state ~= "Hidden"
	if state == "Hidden" then
		clearEgg(st)
		st.Prompt.Enabled = false
		st.Light.Enabled = false
		st.Glint.Enabled = false
		return
	end
	st.Cost.Visible = state == "Next"
	st.Bar.Visible = state == "Busy"
	st.Title.Text = Locale.t("egg.inc.object", { N = ROMAN[st.Slot] or tostring(st.Slot) })
	if state == "Locked" or state == "Next" then
		clearEgg(st)
		st.Sub.Text = "🔒 " .. Locale.t("egg.inc.locked", { Level = rule.Level })
		st.Sub.TextColor3 = Theme.Locked:Lerp(Color3.new(1, 1, 1), 0.35)
		st.CostLabel.Text = Format.number(rule.Cost)
		st.Prompt.Enabled = state == "Next" and os.clock() > st.Waiting
		st.Prompt.ActionText = Locale.t("egg.inc.unlock")
		st.Prompt.HoldDuration = 0.5
		st.Light.Enabled = false
		st.Glint.Enabled = false
	elseif state == "Empty" then
		clearEgg(st)
		st.Sub.Text = Locale.t("egg.inc.empty")
		st.Sub.TextColor3 = Theme.Energy
		st.Prompt.Enabled = os.clock() > st.Waiting
		st.Prompt.ActionText = Locale.t("egg.inc.incubate")
		st.Prompt.HoldDuration = 0
		st.Light.Enabled = true
		st.Light.Color = Color3.fromRGB(150, 210, 255)
		st.Light.Brightness = 0.6
		st.Light.Range = 8
		st.Glint.Enabled = false
	else
		st.Title.Text = eggName(entry.Type)
		if os.clock() >= st.ArriveAt then
			placeEgg(st, entry.Type)
		end
		local color = eggColor(entry.Type)
		st.Light.Enabled = true
		st.Light.Color = color
		st.Glint.Enabled = st.Egg ~= nil
		st.Glint.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.35))
		if state == "Busy" then
			local total = Eggs.Types[entry.Type].Incubation
			local left = entry.Ends - now()
			st.Sub.Text = "⏳ " .. Format.countdown(left)
			st.Sub.TextColor3 = Theme.Text
			st.Fill.Size = UDim2.fromScale(math.clamp(1 - left / total, 0.03, 1), 1)
			st.Fill.BackgroundColor3 = color
			st.Prompt.Enabled = false
			st.Glint.Rate = 3
			st.Light.Range = 10
		else
			st.Sub.Text = Locale.t("egg.inc.ready")
			st.Sub.TextColor3 = Theme.Good
			st.Prompt.Enabled = os.clock() > st.Waiting
			st.Prompt.ActionText = Locale.t("egg.inc.hatch")
			st.Prompt.HoldDuration = Eggs.HoldTime
			st.Glint.Rate = 10
			st.Light.Range = 14
			if changed and st.Egg then
				-- Ficou pronto agora: estalo de luz no berço.
				local p = st.Egg:GetPivot().Position + Vector3.new(0, 1.4, 0)
				Juice.burst(p, color, 16, "star", 1)
				Audio.playAt("EggShimmer", p, { volume = 0.7, pitch = 1.15 })
			end
		end
	end
	st.Prompt.ObjectText = Locale.t("egg.inc.object", { N = ROMAN[st.Slot] or tostring(st.Slot) })
end

local function buildStation(model: Model, slot: number): Station
	local pivot = model:GetPivot()
	local anchor = Instance.new("Part")
	anchor.Name = `IncubatorFx_{slot}`
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(1, 1, 1)
	anchor.CFrame = seatOf(model) * CFrame.new(0, 1.4, 0)
	anchor.Parent = Juice.folder()

	local light = Instance.new("PointLight")
	light.Range = 10
	light.Brightness = 1
	light.Shadows = false
	light.Parent = anchor
	local glint = sparkles(anchor, Color3.fromRGB(170, 230, 255), 3)

	local prompt = Instance.new("ProximityPrompt")
	prompt.MaxActivationDistance = Eggs.Incubators.Range - 3
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.Enabled = false
	prompt:SetAttribute("Kind", "Egg")
	prompt.Parent = anchor

	-- Placa acima da gaiola.
	local board = Instance.new("BillboardGui")
	board.Name = "IncubatorBoard"
	board.Size = UDim2.fromOffset(210, 78)
	board.StudsOffsetWorldSpace = Vector3.new(0, 8.6 - (model:GetAttribute("SeatY") :: number? or 3.27) + 0.4, 0)
	board.LightInfluence = 0
	board.MaxDistance = 75
	board.Adornee = anchor
	board.Parent = anchor
	local title = Build.text({ Name = "Title", Size = UDim2.new(1, 0, 0, 26), Text = "", TextColor3 = Theme.Gold, MaxTextSize = 24, TextStrokeTransparency = 0.25, Parent = board })
	title.TextStrokeColor3 = Color3.fromRGB(50, 35, 10)
	local sub = Build.text({ Name = "Sub", Position = UDim2.fromOffset(0, 26), Size = UDim2.new(1, 0, 0, 24), Text = "", MaxTextSize = 22, TextStrokeTransparency = 0.2, Parent = board })
	local bar = Build.new("Frame", {
		Name = "Bar", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 54), Size = UDim2.fromOffset(150, 10),
		BackgroundColor3 = Theme.BgDark, BackgroundTransparency = 0.15, Visible = false, Parent = board,
	}, { Build.corner(UDim.new(1, 0)), Build.stroke(Color3.new(1, 1, 1), 1.5, 0.3) })
	local fill = Build.new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Theme.Energy, Parent = bar }, { Build.corner(UDim.new(1, 0)) })
	local cost = Build.new("Frame", {
		Name = "Cost", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 52), Size = UDim2.fromOffset(110, 24),
		BackgroundTransparency = 1, Visible = false, Parent = board,
	})
	Art.icon("Essence", { Size = UDim2.fromOffset(22, 22), Position = UDim2.fromOffset(4, 1), Parent = cost })
	local costLabel = Build.text({ Position = UDim2.fromOffset(30, 0), Size = UDim2.new(1, -30, 1, 0), Text = "", TextColor3 = Theme.Essence, MaxTextSize = 20, TextXAlignment = Enum.TextXAlignment.Left, TextStrokeTransparency = 0.2, Parent = cost })

	local st: Station = {
		Slot = slot, Model = model, Anchor = anchor, Prompt = prompt, Board = board, Title = title, Sub = sub,
		Bar = bar, Fill = fill, Cost = cost, CostLabel = costLabel, Light = light, Glint = glint,
		Egg = nil, EggType = nil, State = "", Ends = 0, Holding = false, HoldStart = 0, Charge = 0, NextTick = 0,
		ArriveAt = 0, Waiting = 0,
	}

	local lastHint = 0
	prompt.PromptButtonHoldBegan:Connect(function()
		if st.State ~= "Ready" or playing then
			return
		end
		st.Holding = true
		st.HoldStart = os.clock()
		st.NextTick = 0
		Audio.play("EggShimmer", { volume = 0.35, pitch = 1.2 })
		if st.Egg then
			Juice.burst(st.Egg:GetPivot().Position + Vector3.new(0, 1.2, 0), eggColor(st.EggType or "Forest"), 8, "spark", 0.7)
		end
	end)
	prompt.PromptButtonHoldEnded:Connect(function()
		if not st.Holding then
			return
		end
		st.Holding = false
		if playing or os.clock() < st.Waiting then
			return -- completou: o Triggered cuida
		end
		Audio.play("UiHover", { pitch = 0.8, volume = 0.5 })
		if st.Egg and os.clock() - lastHint > 1.2 then
			lastHint = os.clock()
			local p = st.Egg:GetPivot().Position
			Juice.burst(p + Vector3.new(0, 0.3, 0), Color3.fromRGB(200, 220, 240), 6, "dust", 0.6)
			Juice.worldText(p + Vector3.new(0, 3.6, 0), Locale.t("egg.hold"), Theme.Gold, 34)
		end
	end)
	prompt.Triggered:Connect(function()
		st.Holding = false
		if playing then
			return
		end
		st.Waiting = os.clock() + 3
		prompt.Enabled = false
		Audio.play("UiClick")
		if st.State == "Next" then
			Commands.unlockIncubator(slot)
		elseif st.State == "Empty" then
			st.Waiting = 0
			EggBagController.open(slot)
		elseif st.State == "Ready" then
			-- Completou: estouro de luz na hora, antes da resposta do servidor abrir a cena.
			st.Charge = 1
			local color = eggColor(st.EggType or "Forest")
			local p = seatOf(model).Position + Vector3.new(0, 1.4, 0)
			Juice.burst(p, color:Lerp(Color3.new(1, 1, 1), 0.4), 26, "star", 1.2)
			Juice.shockwave(pivot.Position, color, 9)
			Juice.flash(color:Lerp(Color3.new(1, 1, 1), 0.6), 0.18)
			Audio.play("EggCrack", { volume = 1, pitch = 1.1 })
			Commands.hatchEgg(slot)
		end
		-- Sem resposta (longe demais, por exemplo): o prompt volta sozinho.
		task.delay(3.05, function()
			refreshStation(st)
		end)
	end)
	return st
end

local function eachStation(fn: (Station) -> ())
	for _, st in stations do
		fn(st)
	end
end

local function scanIncubators()
	for _, inst in CollectionService:GetTagged(Eggs.Incubators.Tag) do
		local slot = inst:GetAttribute("Slot")
		if inst:IsA("Model") and type(slot) == "number" and inst:IsDescendantOf(workspace) and not stations[slot] then
			stations[slot] = buildStation(inst, slot)
			refreshStation(stations[slot])
		end
	end
end

-- Respira e balança (e treme cada vez mais enquanto segura "Chocar").
local function animateStations()
	local t = os.clock()
	for _, st in stations do
		local egg = st.Egg
		if egg and not (playing and cinemaSlot == st.Slot) then
			local seat = seatOf(st.Model)
			local target = if st.Holding then math.clamp((t - st.HoldStart) / Eggs.HoldTime, 0, 1) else 0
			st.Charge = if st.Holding then target else math.max(0, st.Charge - 0.08)
			local c = st.Charge
			if st.Holding and t >= st.NextTick then
				st.NextTick = t + 0.42 - c * 0.3
				local p = egg:GetPivot().Position + Vector3.new(0, 1.3, 0)
				Audio.playAt("EggCrack", p, { volume = 0.25 + c * 0.5, pitch = 0.9 + c * 0.6 })
				Juice.burst(p, eggColor(st.EggType or "Forest"):Lerp(Color3.new(1, 1, 1), c), 3 + math.floor(c * 6), "spark", 0.5 + c * 0.5)
			end
			local ready = st.State == "Ready"
			local period = if ready then 2.2 else 4.5
			local cycle = (t + st.Slot) % period
			local wobble = if cycle < 0.6 then math.sin(cycle / 0.6 * math.pi * 3) * (1 - cycle / 0.6) * (if ready then 0.16 else 0.08) else 0
			local shake = c * c
			wobble += math.sin(t * (18 + c * 22)) * 0.16 * shake
			local tilt = math.cos(t * (15 + c * 20)) * 0.1 * shake
			egg:PivotTo(seat * CFrame.new(0, c * 0.3, 0) * CFrame.Angles(0, t * 0.25 + st.Slot, 0) * CFrame.Angles(tilt, 0, wobble))
			st.Light.Brightness = (if ready then 1.4 + math.sin(t * 4) * 0.5 else 0.9 + math.sin(t * 2) * 0.2) + c * 2.5
			if ready then
				st.Sub.TextColor3 = Theme.Good:Lerp(Color3.new(1, 1, 1), (math.sin(t * 5) + 1) * 0.2)
			end
		elseif st.State == "Empty" then
			st.Light.Brightness = 0.5 + math.sin(t * 1.6 + st.Slot) * 0.25
		end
	end
end

-- Avisos "pronto para chocar" (no join, junta tudo num só).
local function checkReady()
	local data = StateController.data
	if not data or not data.Eggs or playing then
		return
	end
	local fresh: { string } = {}
	for key, entry in data.Eggs.Slots do
		local slot = tonumber(key) :: number
		if now() >= entry.Ends and readyNotified[slot] ~= entry.Ends then
			readyNotified[slot] = entry.Ends
			table.insert(fresh, entry.Type)
		end
	end
	if #fresh == 0 then
		firstSync = false
		return
	end
	if #fresh > 1 then
		NotifyController.show(Locale.t("egg.n.readyMany", { N = #fresh }), "reward")
	elseif not (firstSync and fresh[1] == "Starter") then
		NotifyController.show(Locale.t("egg.n.ready", { Name = eggName(fresh[1]) }), "reward")
	end
	firstSync = false
	local bag = HudController.EggBag
	if bag and bag.Visible then
		Build.pop(bag, 0.3)
		Build.flash(bag, Theme.Good, 0.4)
	end
end

---------------------------------------------------------------------------------------------------
-- Cena de eclosão
---------------------------------------------------------------------------------------------------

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
	local core: { [Enum.CoreGuiType]: boolean } = {}
	for _, kind in Enum.CoreGuiType:GetEnumItems() do
		if kind ~= Enum.CoreGuiType.All then
			core[kind] = StarterGui:GetCoreGuiEnabled(kind)
		end
	end
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, false)
	end)
	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = rootPart()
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

type Cinema = {
	Gui: ScreenGui,
	Top: Frame,
	Bottom: Frame,
	Caption: TextLabel,
	Card: Frame,
	New: TextLabel,
	Title: TextLabel,
	Name: TextLabel,
	Rarity: TextLabel,
	RarityPill: Frame,
	Stars: TextLabel,
	Subtitle: TextLabel,
	Go: TextButton,
	Skip: TextButton,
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
		Size = UDim2.new(0.8, 0, 0.45, 0), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5),
		Text = "", TextColor3 = Theme.TextDim, TextTransparency = 1, MaxTextSize = 26, Parent = bottom,
	})

	-- Cartão da revelação (parte de baixo da tela, sem tampar a criatura).
	local card = Build.new("Frame", {
		Name = "Card", Size = UDim2.fromOffset(460, 236), Position = UDim2.new(0.5, 0, 0.86, 0), AnchorPoint = Vector2.new(0.5, 1),
		BackgroundTransparency = 1, Visible = false, Parent = gui,
	})
	Build.new("UISizeConstraint", { MaxSize = Vector2.new(460, 236), Parent = card })
	local new = Build.text({ Name = "New", Size = UDim2.new(1, 0, 0, 24), Text = Locale.t("egg.new"), TextColor3 = Color3.fromRGB(255, 240, 150), MaxTextSize = 22, Visible = false, Parent = card })
	new.TextStrokeTransparency = 0.1
	new.TextStrokeColor3 = Color3.fromRGB(110, 60, 0)
	local title = Build.text({ Size = UDim2.new(1, 0, 0, 34), Position = UDim2.fromOffset(0, 24), Text = Locale.t("egg.title"), TextColor3 = Theme.Gold, MaxTextSize = 32, Parent = card })
	title.TextStrokeTransparency = 0.2
	title.TextStrokeColor3 = Color3.fromRGB(80, 50, 10)
	local name = Build.text({ Size = UDim2.new(1, 0, 0, 74), Position = UDim2.fromOffset(0, 54), Text = "", MaxTextSize = 72, Parent = card })
	name.TextStrokeTransparency = 0
	local pill = Build.new("Frame", {
		Size = UDim2.fromOffset(190, 34), Position = UDim2.new(0.5, 0, 0, 132), AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = Theme.BgDark, BackgroundTransparency = 0.1, Parent = card,
	})
	Build.corner(UDim.new(1, 0)).Parent = pill
	local pillStroke = Build.stroke(Color3.new(1, 1, 1), 2.5)
	pillStroke.Parent = pill
	local rarity = Build.text({ Size = UDim2.new(1, -46, 1, -8), Position = UDim2.fromOffset(12, 4), Text = "", MaxTextSize = 24, TextXAlignment = Enum.TextXAlignment.Left, Parent = pill })
	local stars = Build.text({ Size = UDim2.new(0, 34, 1, -6), Position = UDim2.new(1, -40, 0, 3), Text = "★", TextColor3 = Theme.Gold, MaxTextSize = 26, Parent = pill })
	local subtitle = Build.text({ Size = UDim2.new(1, 0, 0, 26), Position = UDim2.fromOffset(0, 172), Text = "", TextColor3 = Theme.Text, MaxTextSize = 22, RichText = true, Parent = card })
	local go = Build.button({
		Name = "Go", Text = Locale.t("egg.go"), Color = Theme.Good, Size = UDim2.fromOffset(170, 50),
		-- No meio da faixa preta de baixo, por cima dela (nunca atrás).
		Position = UDim2.new(0.5, 0, 0.945, 0), AnchorPoint = Vector2.new(0.5, 0.5), Parent = gui,
	})
	go.ZIndex = 10
	go.Visible = false
	local skip = Build.button({
		Name = "Skip", Text = Locale.t("egg.skip"), Color = Theme.Info, TextSize = 18, Size = UDim2.fromOffset(130, 42),
		Position = UDim2.new(1, -24, 0.945, 0), AnchorPoint = Vector2.new(1, 0.5), Parent = gui,
	})
	skip.ZIndex = 10
	skip.Visible = false
	return {
		Gui = gui, Top = top, Bottom = bottom, Caption = caption, Card = card, New = new, Title = title, Name = name,
		Rarity = rarity, RarityPill = pill, Stars = stars, Subtitle = subtitle, Go = go, Skip = skip,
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
local function shellBurst(center: Vector3, color: Color3, colors: { Color3 })
	for i = 1, 16 do
		local piece = Instance.new(if i % 3 == 0 then "WedgePart" else "Part")
		piece.Name = "EggShard"
		piece.Size = Vector3.new(rng:NextNumber(0.35, 0.8), rng:NextNumber(0.12, 0.26), rng:NextNumber(0.45, 0.9))
		piece.Color = colors[rng:NextInteger(1, #colors)]
		piece.Material = Enum.Material.SmoothPlastic
		piece.CanQuery = false
		piece.CanTouch = false
		piece.CFrame = CFrame.new(center + Vector3.new(rng:NextNumber(-0.6, 0.6), rng:NextNumber(0, 1.6), rng:NextNumber(-0.6, 0.6)))
			* CFrame.Angles(rng:NextNumber(0, 6.28), rng:NextNumber(0, 6.28), rng:NextNumber(0, 6.28))
		piece.Parent = Juice.folder()
		local out = Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1))
		out = if out.Magnitude > 0.05 then out.Unit else Vector3.xAxis
		piece.AssemblyLinearVelocity = out * rng:NextNumber(10, 20) + Vector3.new(0, rng:NextNumber(16, 28), 0)
		piece.AssemblyAngularVelocity = Vector3.new(rng:NextNumber(-20, 20), rng:NextNumber(-20, 20), rng:NextNumber(-20, 20))
		task.delay(2.4 + rng:NextNumber(0, 0.6), function()
			local fade = TweenService:Create(piece, TweenInfo.new(0.5), { Transparency = 1 })
			fade.Completed:Once(function()
				piece:Destroy()
			end)
			fade:Play()
		end)
	end
	Juice.burst(center + Vector3.new(0, 1.2, 0), color, 26, "star", 1.6)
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
	-- Contida: raridades claras (Comum é quase branco) estouravam o piso de mármore.
	light.Range = 10 + index * 2
	light.Brightness = 0.8 + index * 0.35
	light.Parent = body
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

-- Linha do card abaixo da raridade: de qual ovo, variante e tamanho.
local function subtitleFor(payload: any): string
	if payload.Egg == "Starter" then
		return Locale.t("egg.first")
	end
	local parts = { Locale.t("egg.from", { Name = eggName(payload.Egg) }) }
	local species = Config.Species.ById[payload.Species]
	if payload.Element and (not species or species.Element ~= payload.Element) then
		local el = Config.Elements.ById[payload.Element]
		local c = if el then el.Color else Theme.Gold
		table.insert(parts, `<font color="#{c:ToHex()}">{Locale.t("egg.variant", { Element = Locale.t(`el.{payload.Element}`) })}</font>`)
	end
	if payload.Size and payload.Size ~= "Normal" then
		table.insert(parts, Locale.t(`size.{payload.Size}`))
	end
	return table.concat(parts, " · ")
end

local function playHatch(payload: any)
	if playing then
		return
	end
	local slot: number = payload.Slot
	local model = incubatorModel(slot)
	if not model then
		return
	end
	playing = true
	cinemaSlot = slot
	eachStation(refreshStation)
	local trove = Trove.new()
	local rarity: string = payload.Rarity
	local color = rarityColor(rarity)
	local index = (Config.Rarities[rarity] and Config.Rarities[rarity].Index) or 1
	local reveal: number = payload.Reveal or Eggs.Reveal
	local full = payload.Full == true
	local k = if full then 1 else 0.42 -- curta: a mesma cena, comprimida
	local typeId: string = payload.Egg or "Forest"
	local tint = eggColor(typeId)
	local colors = shellColors(typeId)

	local seat = seatOf(model)
	local stage = stageOf(model)
	local focus = seat.Position + Vector3.new(0, 1.4, 0)

	-- O ovo da cena: assume o lugar do ovo da estação.
	local st = stations[slot]
	if st then
		clearEgg(st)
		st.Light.Enabled = false
		st.Glint.Enabled = false
	end
	local egg = EggView.clone(typeId)
	if egg then
		egg:ScaleTo(EGG_SCALE)
		egg:PivotTo(seat)
		egg.Parent = Juice.folder()
		trove:add(egg)
	end
	local eggLight = Instance.new("PointLight")
	eggLight.Color = tint
	eggLight.Range = 12
	eggLight.Brightness = 1.2
	local lightAnchor = Instance.new("Part")
	lightAnchor.Anchored = true
	lightAnchor.CanCollide = false
	lightAnchor.CanQuery = false
	lightAnchor.CanTouch = false
	lightAnchor.Transparency = 1
	lightAnchor.Size = Vector3.one
	lightAnchor.CFrame = CFrame.new(focus)
	lightAnchor.Parent = Juice.folder()
	eggLight.Parent = lightAnchor
	trove:add(lightAnchor)

	local restore = enterCinema()
	local cinema = buildCinema()
	trove:add(cinema.Gui)
	TweenService:Create(cinema.Top, TweenInfo.new(0.7 * k + 0.2, Enum.EasingStyle.Quint), { Position = UDim2.fromScale(0, 0) }):Play()
	TweenService:Create(cinema.Bottom, TweenInfo.new(0.7 * k + 0.2, Enum.EasingStyle.Quint), { Position = UDim2.fromScale(0, 0.89) }):Play()
	caption(cinema, Locale.t("egg.stirring"))

	local grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "EggGrade"
	grade.Parent = Lighting
	trove:add(grade)
	TweenService:Create(grade, TweenInfo.new(1.2 * k), { Brightness = -0.08, Contrast = 0.12, Saturation = 0.15 }):Play()

	-- Círculo mágico no chão, na frente da incubadora (onde o Runan vai nascer).
	local circle = flatDecal(Juice.PFX.ritual, stage.Position, 9, tint, 0.6)
	trove:add(circle)

	-- Câmera: do lado de dentro do santuário, num arco na frente da incubadora (nunca atrás da parede).
	local facing = stage.LookVector
	local baseAngle = math.atan2(facing.Z, facing.X)
	local root = rootPart()
	local fromDir = if root then (root.Position - seat.Position) * Vector3.new(1, 0, 1) else facing
	fromDir = if fromDir.Magnitude > 0.1 then fromDir.Unit else facing
	local rel = math.atan2(fromDir.Z, fromDir.X) - baseAngle
	rel = math.atan2(math.sin(rel), math.cos(rel))
	local startAngle = baseAngle + math.clamp(rel, -0.6, 0.6)
	local sweep = if rel >= 0 then -1 else 1
	local startCam = camera.CFrame
	camera.CameraType = Enum.CameraType.Scriptable
	local t0 = os.clock()
	local BURST = 7 * k
	local shake = 0
	local lift = 0
	local spin = 0
	local wobbleAt = -10
	local wobbleAmp = 0
	local camTarget = focus
	local camGoal = focus
	local orbitRadius = 11
	local radiusGoal = 11
	local rays: { BasePart } = {}
	local burstDone = false
	local creature: Model? = nil
	local rayFolder = Instance.new("Folder")
	rayFolder.Name = "EggRays"
	rayFolder.Parent = Juice.folder()
	trove:add(rayFolder)

	local function wobble(strength: number, pitch: number)
		wobbleAt = os.clock()
		wobbleAmp = strength
		shake = math.max(shake, strength * 0.6)
		Audio.playAt("EggCrack", focus, { volume = 0.5 + strength, pitch = pitch })
		Juice.burst(focus + Vector3.new(0, 0.4, 0), colors[rng:NextInteger(1, #colors)], math.floor(3 + strength * 8), "shards", 0.5)
		eggLight.Brightness += 2 * strength
	end

	-- Só o ovo e a criatura em cena: esconde (localmente) o próprio boneco e o seguidor novo.
	-- As incubadoras vizinhas ficam no lugar; só somem enquanto estiverem NA FRENTE da câmera.
	local hiddenParts: { [Instance]: boolean } = {}
	local function hideLocally(target: Instance?)
		if not target then
			return
		end
		for _, d in target:GetDescendants() do
			if d:IsA("BasePart") or d:IsA("Decal") then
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
	type Neighbor = { Model: Model, Base: Vector3, Height: number, Hidden: boolean }
	local neighbors: { [number]: Neighbor } = {}
	for other, ost in stations do
		if other ~= slot then
			local _, size = ost.Model:GetBoundingBox()
			neighbors[other] = { Model = ost.Model, Base = ost.Model:GetPivot().Position, Height = size.Y, Hidden = false }
		end
	end
	local function setLocal(target: Instance?, value: number)
		if not target then
			return
		end
		for _, d in target:GetDescendants() do
			if d:IsA("BasePart") or d:IsA("Decal") then
				hiddenParts[d] = true
				d.LocalTransparencyModifier = value
			end
		end
	end
	-- A vizinha tampa a cena se o segmento câmera → alvo passa pela gaiola dela (raio ~3).
	local function blocks(n: Neighbor, from: Vector3, to: Vector3): boolean
		for i = 1, 9 do
			local p = from:Lerp(to, i / 10)
			local flat = Vector3.new(p.X - n.Base.X, 0, p.Z - n.Base.Z)
			if flat.Magnitude < 3.2 and p.Y > n.Base.Y - 0.5 and p.Y < n.Base.Y + n.Height + 0.5 then
				return true
			end
		end
		return false
	end
	RunService:BindToRenderStep("EggCinemaCam", Enum.RenderPriority.Camera.Value, function(dt)
		local t = os.clock() - t0
		hideLocally(localPlayer.Character)
		for _, follower in CollectionService:GetTagged("FollowerCreature") do
			if follower:GetAttribute("OwnerUserId") == localPlayer.UserId then
				hideLocally(follower)
			end
		end
		local eye = camera.CFrame.Position
		for other, n in neighbors do
			local hide = blocks(n, eye, camTarget) or (creature ~= nil and blocks(n, eye, stage.Position + Vector3.new(0, 1.5, 0)))
			if hide ~= n.Hidden then
				n.Hidden = hide
				setLocal(n.Model, if hide then 1 else 0)
				local ost = stations[other]
				setLocal(ost and ost.Egg, if hide then 1 else 0)
			end
		end
		-- Ovo: tremida da última rachadura + tremor contínuo + pequena subida (a gaiola é baixa).
		if egg and egg.Parent then
			local since = os.clock() - wobbleAt
			local w = if since < 0.5 then math.sin(since * 38) * wobbleAmp * 0.3 * (1 - since / 0.5) else 0
			local jitter = math.clamp((t - 4 * k) / (3 * k), 0, 1) * 0.05
			spin += dt * (0.3 + math.clamp((t - 5 * k) / (2 * k), 0, 1) * 9)
			egg:PivotTo(seat * CFrame.new(rng:NextNumber(-jitter, jitter), lift, rng:NextNumber(-jitter, jitter)) * CFrame.Angles(0, spin, 0) * CFrame.Angles(w, 0, w * 0.6))
		end
		if not burstDone then
			eggLight.Brightness = math.min(math.max(1 + t / k * 0.5, eggLight.Brightness - dt * 4), 6)
		end
		for i, ray in rays do
			local dir = ray:GetAttribute("Dir") :: Vector3
			local len = math.clamp((os.clock() - (ray:GetAttribute("Born") :: number)) * 10, 0, 3 + index * 0.45) * (1 + math.sin(t * 9 + i) * 0.08)
			local d = CFrame.Angles(0, spin, 0):VectorToWorldSpace(dir)
			local center = focus + Vector3.new(0, lift, 0)
			ray.Size = Vector3.new(0.08 + len * 0.015, 0.08 + len * 0.015, len)
			ray.CFrame = CFrame.lookAt(center + d * (len / 2 + 0.5), center + d * (len + 0.5))
		end
		circle.CFrame = CFrame.new(circle.Position) * CFrame.Angles(0, t * (0.3 + math.clamp(t / math.max(BURST, 0.1), 0, 1) * 2.5), 0)
		shake = math.max(0, shake - dt * 2.2)
		local follow = 1 - math.exp(-dt * 3)
		camTarget = camTarget:Lerp(camGoal, follow)
		orbitRadius += (radiusGoal - orbitRadius) * follow
		local a = math.clamp(t / (1.1 * k + 0.25), 0, 1)
		local ease = TweenService:GetValue(a, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
		local angle = startAngle + sweep * (math.min(t, BURST) / math.max(k, 0.1) * 0.09 + math.max(0, t - BURST) * 0.03)
		local pos = camTarget + Vector3.new(math.cos(angle) * orbitRadius, 1.6 + orbitRadius * 0.14, math.sin(angle) * orbitRadius)
		local cam = startCam:Lerp(CFrame.lookAt(pos, camTarget), ease)
		local s = shake * shake
		camera.CFrame = cam * CFrame.Angles(rng:NextNumber(-s, s) * 0.05, rng:NextNumber(-s, s) * 0.05, 0)
	end)
	Juice.fovHold(60)
	trove:add(function()
		RunService:UnbindFromRenderStep("EggCinemaCam")
		camera.CameraType = Enum.CameraType.Custom
		Juice.fovHold(nil)
	end)

	local cancelled = false
	local function at(seconds: number, fn: () -> ())
		task.delay(seconds, function()
			if playing and not cancelled then
				fn()
			end
		end)
	end
	-- Antes da explosão: se o jogador pulou, o que faltava da carga não roda mais.
	local function before(seconds: number, fn: () -> ())
		at(seconds, function()
			if not burstDone then
				fn()
			end
		end)
	end

	Audio.play("EggShimmer", { volume = 0.8 })
	TweenService:Create(decalOf(circle), TweenInfo.new(1 * k), { Transparency = 0.1 }):Play()
	task.spawn(function()
		while playing and not burstDone and os.clock() - t0 < BURST do
			radiusGoal = 11 - math.clamp((os.clock() - t0) / BURST, 0, 1) * 3
			task.wait()
		end
	end)
	local wobbles = { { 1.3, 0.35, 1 }, { 2.4, 0.45, 1.05 }, { 3.3, 0.6, 1.1 }, { 4.1, 0.75, 1.15 }, { 4.75, 0.85, 1.22 }, { 5.3, 1, 1.3 }, { 5.75, 1, 1.4 }, { 6.15, 1.1, 1.5 } }
	for i, w in wobbles do
		before(w[1] * k, function()
			wobble(w[2], w[3])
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
				TweenService:Create(eggLight, TweenInfo.new(0.4), { Color = color, Range = 16 + index * 2 }):Play()
				TweenService:Create(decalOf(circle), TweenInfo.new(0.6), { Color3 = color }):Play()
				TweenService:Create(grade, TweenInfo.new(1.2 * k), { TintColor = Color3.new(1, 1, 1):Lerp(color, 0.1) }):Play()
				Juice.burst(focus, color, 10 + index * 4, "spark", 1.2)
				if index >= 3 then
					Audio.play("RareReveal", { volume = 0.5, pitch = 1.1 })
				end
			end
		end)
	end
	before(3 * k, function()
		Audio.play("EggRise", { volume = 0.9, pitch = if full then 1 else 1.35 })
	end)
	before(5.6 * k, function()
		caption(cinema, "")
		local start = os.clock()
		local dur = 1.4 * k
		task.spawn(function()
			while playing and os.clock() - start < dur do
				lift = TweenService:GetValue((os.clock() - start) / dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out) * 0.6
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
		orb.Size = Vector3.one * 12
		orb.Transparency = 1
		orb.Anchored = true
		orb.CanCollide = false
		orb.CanQuery = false
		orb.CanTouch = false
		orb.CFrame = CFrame.new(focus)
		pull.Parent = orb
		orb.Parent = rayFolder
		Juice.fovHold(54)
		TweenService:Create(grade, TweenInfo.new(1.3 * k), { Brightness = -0.18 }):Play()
	end)

	-- EXPLOSÃO no berço; a luz salta para o palco e o Runan nasce ali.
	local function burst()
		if burstDone then
			return
		end
		burstDone = true
		Juice.fovHold(58)
		rayFolder:ClearAllChildren()
		table.clear(rays)
		local center = seat.Position + Vector3.new(0, lift, 0)
		if egg then
			egg:Destroy()
		end
		lift = 0
		shake = 1.4
		Juice.flash(Color3.new(1, 1, 1), 0.9)
		Juice.shake(0.7)
		Juice.fovPunch(-12, 0.5)
		shellBurst(center, color, colors)
		Juice.impact(center + Vector3.new(0, 1.2, 0), color, 3)
		Audio.playAt("EggCrack", center, { volume = 1.2, pitch = 0.7 })
		Audio.play("CollectBig", { volume = 0.9, pitch = 0.8 })
		Audio.play("EggReveal", { volume = 0.9 })
		if index >= 5 then
			Audio.play("Fanfare", { volume = 0.7 })
		elseif index >= 3 then
			Audio.play("LevelUp", { volume = 0.6 })
		end
		TweenService:Create(grade, TweenInfo.new(1.5), { Brightness = 0, Contrast = 0.05, Saturation = 0.2 }):Play()
		TweenService:Create(eggLight, TweenInfo.new(0.6), { Brightness = 0 }):Play()

		-- Orbe de luz: do berço até o palco, em arco.
		local spark = Instance.new("Part")
		spark.Shape = Enum.PartType.Ball
		spark.Material = Enum.Material.Neon
		spark.Color = color:Lerp(Color3.new(1, 1, 1), 0.3)
		spark.Size = Vector3.one * 1.4
		spark.Anchored = true
		spark.CanCollide = false
		spark.CanQuery = false
		spark.CanTouch = false
		spark.CastShadow = false
		spark.Parent = rayFolder
		sparkles(spark, color, 60)
		local from = center + Vector3.new(0, 1.4, 0)
		local to = stage.Position + Vector3.new(0, 1, 0)
		local start = os.clock()
		local hop: RBXScriptConnection
		hop = RunService.RenderStepped:Connect(function()
			local a = math.clamp((os.clock() - start) / 0.35, 0, 1)
			spark.CFrame = CFrame.new(from:Lerp(to, a) + Vector3.new(0, math.sin(a * math.pi) * 2.5, 0))
			if a >= 1 then
				hop:Disconnect()
				spark:Destroy()
			end
		end)
		trove:add(hop)
		task.delay(0.35, function()
			if not playing then
				return
			end
			Juice.shockwave(stage.Position, color, 16)
			Juice.shockwave(stage.Position, Color3.new(1, 1, 1), 9)
			Juice.burst(stage.Position + Vector3.new(0, 1.5, 0), color, 20, "star", 1.3)
			if index >= 3 then
				Juice.pillar(stage.Position, color)
			end
			if index >= 4 then
				Juice.burst(stage.Position + Vector3.new(0, 3, 0), color, 60, "confetti")
			end
			Audio.playAt("CollectBig", stage.Position, { volume = 0.6, pitch = 1.2 })

			-- A criatura: cresce com elástico, dá duas voltas e para de frente para a câmera.
			local ok, m = pcall(CreatureVisual.model, payload.Species)
			if not ok or not m then
				return
			end
			pcall(CreatureVisual.applyVariants, m, payload.Species, payload.Element, payload.Size or "Normal", true)
			for _, d in m:GetDescendants() do
				if d:IsA("BasePart") then
					d.Anchored = true
					d.CanCollide = false
					d.CanQuery = false
				end
			end
			local base = stage.Position
			local function facingCamera(): CFrame
				local eye = camera.CFrame.Position
				return CFrame.lookAt(base, Vector3.new(eye.X, base.Y, eye.Z))
			end
			local creatureBase = facingCamera()
			m:PivotTo(creatureBase)
			-- Pé no chão: a base da caixa encosta no palco (nada enterrado nem flutuando).
			local box, size = m:GetBoundingBox()
			local dy = base.Y - (box.Position.Y - size.Y / 2)
			base += Vector3.new(0, dy, 0)
			creatureBase = facingCamera()
			m:PivotTo(creatureBase)
			local finalScale = m:GetScale()
			m:ScaleTo(finalScale * 0.2)
			m.Parent = workspace
			trove:add(m)
			creature = m
			revealAura(m, color, rarity, trove)
			camGoal = stage.Position + Vector3.new(0, size.Y * 0.08, 0) -- Runan na metade de cima; o cartão fica embaixo
			radiusGoal = math.clamp(size.Y * 3.2, 9, 13)
			local born = os.clock()
			trove:add(RunService.RenderStepped:Connect(function()
				local kk = os.clock() - born
				local grow = math.clamp(kk / 0.6, 0, 1)
				local s = 0.2 + 0.8 * TweenService:GetValue(grow, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
				pcall(function()
					m:ScaleTo(finalScale * math.max(0.05, s))
				end)
				local turn = (1 - TweenService:GetValue(math.clamp(kk / 1.1, 0, 1), Enum.EasingStyle.Quart, Enum.EasingDirection.Out)) * math.pi * 4
				local hopY = math.abs(math.sin(kk * 3)) * 0.25 * math.clamp((kk - 1.1) / 0.3, 0, 1)
				-- Escala a partir do pivô, que fica na base do modelo: os pés ficam no chão.
				creatureBase = creatureBase:Lerp(facingCamera(), 0.1)
				m:PivotTo(creatureBase * CFrame.new(0, hopY, 0) * CFrame.Angles(0, turn, 0))
			end))
		end)

		-- Cartão.
		task.delay(0.8, function()
			if not playing then
				return
			end
			cinema.Skip.Visible = false
			cinema.Card.Visible = true
			cinema.Name.Text = string.upper(payload.Species)
			cinema.Name.TextColor3 = Color3.new(1, 1, 1):Lerp(color, 0.35)
			cinema.Name.TextStrokeColor3 = Color3.new(color.R * 0.3, color.G * 0.3, color.B * 0.3)
			cinema.Rarity.Text = string.upper(Locale.t(`rarity.{rarity}`))
			cinema.Rarity.TextColor3 = color
			local stroke = cinema.RarityPill:FindFirstChildOfClass("UIStroke")
			if stroke then
				stroke.Color = color
			end
			cinema.Subtitle.Text = subtitleFor(payload)
			cinema.New.Visible = payload.New == true
			local items: { GuiObject } = { cinema.Title, cinema.Name, cinema.RarityPill, cinema.Subtitle }
			if payload.New then
				table.insert(items, 1, cinema.New)
			end
			for i, item in items do
				local scale = Build.scaleOf(item)
				scale.Scale = 0
				task.delay((i - 1) * 0.16, function()
					TweenService:Create(scale, TweenInfo.new(0.5, Enum.EasingStyle.Back), { Scale = 1 }):Play()
					Audio.play("Sparkle", { pitch = 0.9 + i * 0.12 })
				end)
			end
		end)
	end
	at(BURST, burst)

	-- "Bora!": só depois de o Runan entrar no time no servidor.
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
		cancelled = true
		Audio.play("Fanfare", { volume = 0.5, pitch = 1.1 })
		if creature then
			Juice.burst(creature:GetPivot().Position + Vector3.new(0, 1.5, 0), color, 16, "star", 1.2)
		end
		TweenService:Create(cinema.Top, TweenInfo.new(0.5, Enum.EasingStyle.Quint), { Position = UDim2.fromScale(0, -0.11) }):Play()
		TweenService:Create(cinema.Bottom, TweenInfo.new(0.5, Enum.EasingStyle.Quint), { Position = UDim2.fromScale(0, 1) }):Play()
		TweenService:Create(grade, TweenInfo.new(0.6), { Brightness = 0, Contrast = 0, Saturation = 0, TintColor = Color3.new(1, 1, 1) }):Play()
		cinema.Card.Visible = false
		cinema.Go.Visible = false
		cinema.Skip.Visible = false
		task.wait(0.5)
		playing = false
		cinemaSlot = nil
		trove:clean()
		restore()
		eachStation(refreshStation)
	end
	cinema.Go.Activated:Connect(finish)

	-- Pular (só na curta): vai direto para a explosão e o cartão; o "Bora!" segue o servidor.
	if not full then
		task.delay(0.5, function()
			if playing and not burstDone then
				cinema.Skip.Visible = true
				Build.pop(cinema.Skip, 0.3)
			end
		end)
		cinema.Skip.Activated:Connect(function()
			if burstDone then
				return
			end
			cinema.Skip.Visible = false
			caption(cinema, "")
			burst()
		end)
	end
	task.delay(reveal + 25, function()
		if playing and not finished then
			finish()
		end
	end)
end

-- Outros jogadores: só a explosão e a luz na incubadora (o ovo de outro não aparece para você).
local function otherHatch(payload: any)
	local model = incubatorModel(payload.Slot)
	if not model then
		return
	end
	local p = seatOf(model).Position + Vector3.new(0, 1.4, 0)
	local color = rarityColor(payload.Rarity)
	local delay = (if payload.Full then 7 else 2.9)
	task.delay(delay, function()
		Juice.impact(p, color, 1.6)
		Juice.shockwave(model:GetPivot().Position, color, 10)
		Audio.playAt("EggCrack", p, { volume = 0.6, pitch = 0.8 })
		if Config.Rarities[payload.Rarity] and Config.Rarities[payload.Rarity].Index >= 3 then
			Juice.pillar(stageOf(model).Position, color)
		end
	end)
end

---------------------------------------------------------------------------------------------------
-- Ovos chegando e saindo da bolsa
---------------------------------------------------------------------------------------------------

-- Ovo voa da posição até o jogador e entra na bolsa do HUD.
local function flyToBag(typeId: string, from: Vector3?)
	local root = rootPart()
	local egg = EggView.clone(typeId)
	local color = eggColor(typeId)
	local function toHud(screen: Vector2?)
		local bag = HudController.EggBag
		if bag and screen then
			task.delay(0.15, function()
				if bag.Visible then
					Juice.flyToGui(screen, bag, 5, color, function(i)
						if i == 1 then
							Build.pop(bag, 0.3)
							Audio.play("Sparkle", { pitch = 1.3 })
						end
					end)
				end
			end)
		end
	end
	if not egg or not root then
		toHud(Juice.toScreen((root and root.Position) or camera.CFrame.Position + camera.CFrame.LookVector * 10))
		return
	end
	egg.Parent = Juice.folder()
	local origin = from or (root.Position + root.CFrame.LookVector * 4)
	local pop = 0.55
	local fly = 0.5
	local start = os.clock()
	local glint = sparkles(egg.PrimaryPart :: BasePart, color, 25)
	local _ = glint
	Juice.burst(origin + Vector3.new(0, 1, 0), color, 14, "star", 1)
	Audio.playAt("EggShimmer", origin, { volume = 0.8, pitch = 1.2 })
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - start
		local hand = root.Position + Vector3.new(0, 1.5, 0)
		if t < pop then
			-- Salta do chão com elástico.
			local a = t / pop
			local s = 0.2 + 0.8 * TweenService:GetValue(a, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
			pcall(function()
				egg:ScaleTo(math.max(0.05, s * 0.8))
			end)
			egg:PivotTo(CFrame.new(origin + Vector3.new(0, a * 2.2, 0)) * CFrame.Angles(0, t * 6, 0))
		else
			local a = math.clamp((t - pop) / fly, 0, 1)
			local e = a * a
			local p = (origin + Vector3.new(0, 2.2, 0)):Lerp(hand, e) + Vector3.new(0, math.sin(math.pi * a) * 2, 0)
			pcall(function()
				egg:ScaleTo(math.max(0.05, 0.8 * (1 - a * 0.7)))
			end)
			egg:PivotTo(CFrame.new(p) * CFrame.Angles(0, t * 9, 0))
			if a >= 1 then
				conn:Disconnect()
				egg:Destroy()
				Juice.burst(hand, Theme.Gold, 14, "spark", 1)
				Audio.play("CollectBig", { volume = 0.6, pitch = 1.3 })
				toHud(Juice.toScreen(hand))
			end
		end
	end)
end

local FOUND_KEYS = { Nest = "egg.n.found", Boss = "egg.n.boss", Drop = "egg.n.drop", Dev = "egg.n.found" }

local function onFound(payload: any)
	local typeId = payload.Type
	if not Eggs.Types[typeId] or payload.Source == "Elder" or payload.Source == "Shop" then
		return
	end
	flyToBag(typeId, payload.Position)
	local key = FOUND_KEYS[payload.Source] or "egg.n.found"
	NotifyController.show(Locale.t(key, { Name = eggName(typeId) }), "reward")
end

-- Ovo sai do jogador e voa em arco até o berço; pousa com poeira e anel.
local function onIncubated(payload: any)
	local st = stations[payload.Slot]
	if not st then
		return
	end
	st.Waiting = 0
	local root = rootPart()
	local egg = EggView.clone(payload.Type)
	local seat = seatOf(st.Model)
	local color = eggColor(payload.Type)
	Audio.play("EggShimmer", { volume = 0.6, pitch = 1.3 })
	if not egg or not root then
		refreshStation(st)
		return
	end
	local duration = 0.8
	st.ArriveAt = os.clock() + duration
	refreshStation(st)
	egg:ScaleTo(EGG_SCALE * 0.8)
	egg.Parent = Juice.folder()
	local from = root.Position + Vector3.new(0, 1.5, 0)
	local to = seat.Position
	local start = os.clock()
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local a = math.clamp((os.clock() - start) / duration, 0, 1)
		local e = 1 - (1 - a) ^ 2
		pcall(function()
			egg:ScaleTo(EGG_SCALE * (0.8 + 0.2 * a))
		end)
		egg:PivotTo(CFrame.new(from:Lerp(to, e) + Vector3.new(0, math.sin(math.pi * a) * 6, 0)) * CFrame.Angles(0, a * math.pi * 3, math.sin(a * math.pi) * 0.4))
		if a >= 1 then
			conn:Disconnect()
			egg:Destroy()
			Juice.burst(to + Vector3.new(0, 0.6, 0), color, 16, "star", 1)
			Juice.shockwave(st.Model:GetPivot().Position, color, 7)
			Audio.playAt("EggCrack", to, { volume = 0.5, pitch = 1.4 })
			Audio.play("Sparkle", { pitch = 1.1 })
			st.ArriveAt = 0
			refreshStation(st)
		end
	end)
end

local function onUnlocked(payload: any)
	local st = stations[payload.Slot]
	NotifyController.show(Locale.t("egg.n.unlocked", { N = ROMAN[payload.Slot] or tostring(payload.Slot) }), "success")
	Audio.play("LevelUp", { volume = 0.7 })
	if st then
		st.Waiting = 0
		local p = st.Model:GetPivot().Position
		Juice.pillar(p, Theme.Energy)
		Juice.shockwave(p, Theme.Energy, 12)
		Juice.burst(seatOf(st.Model).Position + Vector3.new(0, 2, 0), Theme.Energy, 30, "star", 1.4)
		Build.pop(st.Title, 0.3)
	end
end

local function onRefused(payload: any)
	local st = stations[payload.Slot]
	Audio.play("Error", { volume = 0.6 })
	if st then
		st.Waiting = 0
		st.Charge = 0
		if st.Egg then
			local p = st.Egg:GetPivot().Position
			Juice.burst(p + Vector3.new(0, 0.3, 0), Color3.fromRGB(200, 220, 240), 6, "dust", 0.6)
		end
		refreshStation(st)
	end
end

---------------------------------------------------------------------------------------------------
-- Cristais flutuantes do Incubatório (tag FloatingCrystal): sobem, descem e giram (só cliente).
---------------------------------------------------------------------------------------------------

local crystals: { [BasePart]: CFrame } = {}
local function trackCrystal(inst: Instance)
	if inst:IsA("BasePart") and inst:IsDescendantOf(workspace) and not crystals[inst] then
		crystals[inst] = inst.CFrame
		inst.Destroying:Connect(function()
			crystals[inst] = nil
		end)
	end
end

local function animateCrystals()
	local t = os.clock()
	for part, base in crystals do
		local raw = part:GetAttribute("Float")
		local amp = if type(raw) == "number" then raw else 0.4
		local phase = base.Position.X * 0.37 + base.Position.Z * 0.21
		part.CFrame = CFrame.new(base.Position + Vector3.new(0, math.sin(t * 1.4 + phase) * amp, 0)) * CFrame.Angles(0, t * 0.8 + phase, 0) * base.Rotation
	end
end

function EggController.Start()
	scanIncubators()
	CollectionService:GetInstanceAddedSignal(Eggs.Incubators.Tag):Connect(function()
		task.defer(scanIncubators)
	end)
	for _, inst in CollectionService:GetTagged("FloatingCrystal") do
		trackCrystal(inst)
	end
	CollectionService:GetInstanceAddedSignal("FloatingCrystal"):Connect(trackCrystal)

	Net.event("Fx").OnClientEvent:Connect(function(name: string, payload: any)
		if type(payload) ~= "table" then
			return
		end
		if name == "EggHatch" then
			if payload.UserId == localPlayer.UserId then
				task.spawn(playHatch, payload)
			else
				otherHatch(payload)
			end
		elseif name == "EggFound" then
			onFound(payload)
		elseif name == "EggIncubated" then
			onIncubated(payload)
		elseif name == "IncubatorUnlocked" then
			onUnlocked(payload)
		elseif name == "EggRefused" then
			onRefused(payload)
		end
	end)
	StateController.Changed:Connect(function()
		eachStation(refreshStation)
		checkReady()
	end)
	Locale.Changed:Connect(function()
		eachStation(refreshStation)
	end)
	RunService.RenderStepped:Connect(function()
		animateStations()
		animateCrystals()
	end)
	task.spawn(function()
		StateController.await()
		while true do
			eachStation(refreshStation)
			checkReady()
			task.wait(0.25)
		end
	end)
end

return EggController
