--!strict
-- NPCs da vila (tag "NPC", atributos NpcKind e LocKey): o mundo no lugar do HUD.
--   Mercadora (Market) abre o Mercado; Tratador (Stable) abre o Estábulo (montar o time);
--   Ancião (Guide) conversa (tutorial).
-- Vida: animação de parado, aceno quando você chega perto, vira o rosto para você, placa com nome e
-- ícone balançando, "!" quando tem algo útil (ex.: sem comida). Só visual; o servidor não muda nada.
-- Personalidade (dono, 20/12/2026: "cada um bem característico e único"):
--   Mel (Market): animada, joga uma maçã para cima e pega; voz aguda.
--   Bento (Stable): calmo, um Mossy dorme do lado dele soltando "Zzz" (acorda e pula quando você chega).
--   Lyra (Mentor): levita de leve sobre um círculo mágico, com runas orbitando; voz misteriosa.
--   Oren (Guide): uma runa-cristal (RuneCrystal) gira em volta dele como um bichinho; voz grave.
-- Todos: piscam, sorriem quando você chega e soltam falas em balão sobre a cabeça (com a boca mexendo).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Locale = require(Shared.Locale)
local Theme = require(script.Parent.Parent.UI.Theme)
local Build = require(script.Parent.Parent.UI.Build)
local Art = require(script.Parent.Parent.UI.Art)
local Audio = require(script.Parent.Parent.Lib.Audio)
local Juice = require(script.Parent.Parent.Lib.Juice)
local CreatureVisual = require(script.Parent.Parent.Lib.CreatureVisual)

local NpcController = {}

local localPlayer = Players.LocalPlayer
local IDLE = "rbxassetid://507766388" -- R15 parado (Roblox)
local WAVE = "rbxassetid://507770239" -- R15 aceno (Roblox)
-- Ícones da arte do lote 2 (Config/UiArt).
local ICON = { Market = "Bag", Stable = "Barn", Mentor = "Book", Guide = "Spell" }
local COLOR = { Guide = Color3.fromRGB(98, 226, 255), Mentor = Color3.fromRGB(196,167,255), Market = Color3.fromRGB(255, 180, 80), Stable = Color3.fromRGB(130, 220, 140) }

-- Voz (tom das falas), quantas falas soltas (npc.bark.<Kind>.<n>) e a mania de cada um.
local PERSONA = {
	Market = { Voice = 1.32, Barks = 5, Ink = Color3.fromRGB(150, 60, 30) },
	Stable = { Voice = 0.62, Barks = 5, Ink = Color3.fromRGB(70, 90, 40) },
	Mentor = { Voice = 1.02, Barks = 5, Ink = Color3.fromRGB(90, 50, 150) },
	Guide = { Voice = 0.78, Barks = 5, Ink = Color3.fromRGB(30, 70, 120) },
}
local BARK_GAP = 25 -- segundos entre falas soltas do mesmo NPC

type Npc = { Model: Model, Kind: string, Root: BasePart, Base: CFrame, Wave: AnimationTrack?, Near: boolean, Sign: BillboardGui,
	Icon: ImageLabel, LastWave: number, Face: FaceControls?, NextBlink: number, Smile: number, Talk: number, LastBark: number,
	NextQuirk: number, Pet: Model?, PetBase: CFrame?, Crystal: BasePart?, Runes: { BasePart }, Bubble: BillboardGui?, Ring: BasePart? }
local localFolder: Folder? = nil
local function fxRoot(): Folder
	if not localFolder or not localFolder.Parent then
		localFolder = Instance.new("Folder")
		localFolder.Name = "NpcLocal"
		localFolder.Parent = workspace
	end
	return localFolder :: Folder
end

-- Chão embaixo de um ponto (ignora NPCs e efeitos).
local function groundY(at: Vector3, ignore: { Instance }): number?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(at + Vector3.new(0, 4, 0), Vector3.new(0, -20, 0), params)
	return hit and hit.Position.Y
end

-- Balão de fala sobre a cabeça, com digitação e boca mexendo.
local function bark(npc: Npc, key: string)
	if npc.Bubble then npc.Bubble:Destroy() end
	local persona = PERSONA[npc.Kind] or PERSONA.Market
	local bubble = Build.new("BillboardGui", {
		Name = "NpcBark", Size = UDim2.fromOffset(250, 74), StudsOffsetWorldSpace = Vector3.new(0, 6.6, 0),
		LightInfluence = 0, MaxDistance = 70, AlwaysOnTop = false, Adornee = npc.Root, Parent = npc.Model,
	})
	local box = Build.new("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -12),
		Size = UDim2.new(1, 0, 1, -12), BackgroundColor3 = Color3.fromRGB(255, 250, 238), Parent = bubble },
		{ Build.corner(UDim.new(0, 14)), Build.stroke(COLOR[npc.Kind] or Theme.Gold, 2.5, 0), Build.padding(8) })
	-- Rabinho do balão.
	Build.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 1, -12), Size = UDim2.fromOffset(16, 16),
		Rotation = 45, BackgroundColor3 = Color3.fromRGB(255, 250, 238), ZIndex = 0, Parent = bubble },
		{ Build.stroke(COLOR[npc.Kind] or Theme.Gold, 2.5, 0) })
	local text = Build.text({ Size = UDim2.fromScale(1, 1), Text = "", TextColor3 = persona.Ink, TextStrokeTransparency = 1,
		Font = Theme.FontBody, MaxTextSize = 17, TextWrapped = true, Parent = box })
	npc.Bubble = bubble
	local s = Build.scaleOf(box)
	s.Scale = 0.3
	TweenService:Create(s, Theme.Ease.Pop, { Scale = 1 }):Play()
	local full = Locale.t(key)
	task.spawn(function()
		local n = utf8.len(full) or #full
		for i = 1, n do
			if bubble.Parent == nil then return end
			local cut = utf8.offset(full, i + 1)
			text.Text = if cut then string.sub(full, 1, cut - 1) else full
			npc.Talk = os.clock() + 0.12
			local char = string.sub(text.Text, -1)
			if i % 2 == 1 and string.match(char, "[%w\128-\255]") then
				Audio.playAt("Voice", npc.Root.Position, { volume = 0.6, pitch = persona.Voice + (math.random() * 2 - 1) * 0.15 })
			end
			task.wait(0.028)
		end
		task.wait(3.2)
		if bubble.Parent then
			local out = TweenService:Create(s, Theme.Ease.In, { Scale = 0 })
			out.Completed:Once(function() bubble:Destroy() end)
			out:Play()
		end
	end)
end

-- Mel: joga uma maçã para cima e pega.
local function tossApple(npc: Npc)
	local hand = npc.Model:FindFirstChild("RightHand") :: BasePart?
	local from = (hand and hand.Position or npc.Root.Position + Vector3.new(0, 1, 0))
	local apple = Instance.new("Part")
	apple.Shape = Enum.PartType.Ball
	apple.Size = Vector3.new(0.5, 0.5, 0.5)
	apple.Color = Color3.fromRGB(225, 45, 45)
	apple.Material = Enum.Material.SmoothPlastic
	apple.Anchored, apple.CanCollide, apple.CanQuery, apple.CastShadow = true, false, false, false
	local leaf = Instance.new("Part")
	leaf.Size = Vector3.new(0.08, 0.18, 0.08)
	leaf.Color = Color3.fromRGB(90, 170, 60)
	leaf.Anchored, leaf.CanCollide, leaf.CanQuery = true, false, false
	apple.Parent, leaf.Parent = fxRoot(), fxRoot()
	local start = os.clock()
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local a = math.clamp((os.clock() - start) / 0.95, 0, 1)
		local h = hand and hand.Position or from
		local p = h + Vector3.new(0, 0.3 + math.sin(math.pi * a) * 3.2, 0)
		apple.CFrame = CFrame.new(p) * CFrame.Angles(a * 9, a * 4, 0)
		leaf.CFrame = apple.CFrame * CFrame.new(0, 0.3, 0)
		if a >= 1 then
			conn:Disconnect()
			apple:Destroy()
			leaf:Destroy()
			Audio.playAt("Chomp", h, { volume = 0.25, pitch = 1.7 })
		end
	end)
end

-- Bento: Mossy dormindo do lado dele.
local function makePet(npc: Npc)
	local ok, pet = pcall(CreatureVisual.model, "Mossy")
	if not ok or not pet then return end
	pet:ScaleTo(pet:GetScale() * 0.85)
	for _, d in pet:GetDescendants() do
		if d:IsA("BasePart") then d.Anchored, d.CanCollide, d.CanQuery = true, false, false end
	end
	local spot = npc.Base * CFrame.new(-2.8, 0, -1.2)
	local _, size = pet:GetBoundingBox()
	local y = groundY(spot.Position, { npc.Model, fxRoot() }) or (npc.Base.Position.Y - 3)
	local center = pet:GetBoundingBox()
	local support = pet:GetPivot().Y - center.Y + size.Y / 2
	npc.PetBase = CFrame.new(spot.Position.X, y + support, spot.Position.Z) * (npc.Base - npc.Base.Position) * CFrame.Angles(0, math.rad(-60), 0)
	pet:PivotTo(npc.PetBase :: CFrame)
	pet.Parent = fxRoot()
	npc.Pet = pet
	-- "Zzz" subindo.
	local zzz = Build.new("BillboardGui", { Size = UDim2.fromOffset(60, 60), StudsOffsetWorldSpace = Vector3.new(0.6, size.Y * 0.6, 0),
		LightInfluence = 0, MaxDistance = 60, Adornee = pet.PrimaryPart, Parent = pet })
	task.spawn(function()
		while zzz.Parent do
			if npc.Near and os.clock() - npc.LastWave < 4 then task.wait(0.5) continue end
			local z = Build.text({ Position = UDim2.fromScale(0.2, 0.6), Size = UDim2.fromOffset(22, 22), Text = "z",
				TextColor3 = Color3.fromRGB(200, 230, 255), MaxTextSize = 22, Parent = zzz })
			TweenService:Create(z, TweenInfo.new(1.8, Enum.EasingStyle.Sine), { Position = UDim2.fromScale(0.7, -0.1), TextTransparency = 1, TextStrokeTransparency = 1, Rotation = 20 }):Play()
			task.delay(1.9, function() z:Destroy() end)
			task.wait(0.8)
		end
	end)
end

-- Lyra: círculo mágico embaixo dos pés + runas orbitando.
local function makeMagic(npc: Npc)
	local y = groundY(npc.Base.Position, { npc.Model, fxRoot() }) or (npc.Base.Position.Y - 3)
	local ring = Instance.new("Part")
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.06, 4.2, 4.2)
	ring.CFrame = CFrame.new(npc.Base.Position.X, y + 0.05, npc.Base.Position.Z) * CFrame.Angles(0, 0, math.rad(90))
	ring.Material = Enum.Material.Neon
	ring.Color = Color3.fromRGB(170, 120, 255)
	ring.Transparency = 0.55
	ring.Anchored, ring.CanCollide, ring.CanQuery, ring.CastShadow = true, false, false, false
	ring.Parent = fxRoot()
	npc.Ring = ring
	for i = 1, 3 do
		local rune = Instance.new("Part")
		rune.Size = Vector3.new(0.32, 0.5, 0.08)
		rune.Material = Enum.Material.Neon
		rune.Color = if i == 2 then Color3.fromRGB(255, 220, 120) else Color3.fromRGB(190, 150, 255)
		rune.Anchored, rune.CanCollide, rune.CanQuery, rune.CastShadow = true, false, false, false
		rune.Parent = fxRoot()
		table.insert(npc.Runes, rune)
	end
end

local function setFace(face: FaceControls?, prop: string, value: number)
	if face then pcall(function() (face :: any)[prop] = value end) end
end
local npcs: { [Model]: Npc } = {}

local function add(model: Instance)
	if not model:IsA("Model") or npcs[model] then
		return
	end
	local kind = (model:GetAttribute("NpcKind") :: string?) or "Market"
	-- Com StreamingEnabled o corpo pode chegar depois do modelo: espera um pouco.
	local root = model:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	local humanoid = model:WaitForChild("Humanoid", 10) :: Humanoid?
	if not root or not humanoid or npcs[model] then
		return
	end
	local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator", humanoid)
	local function load(id: string): AnimationTrack?
		local a = Instance.new("Animation")
		a.AnimationId = id
		local ok, track = pcall(function()
			return (animator :: Animator):LoadAnimation(a)
		end)
		return if ok then track else nil
	end
	local idle = load(IDLE)
	if idle then
		idle.Looped = true
		idle:Play()
	end
	local wave = load(WAVE)
	-- Placa: ícone + nome, flutuando acima da cabeça.
	local sign = Build.new("BillboardGui", {
		Name = "NpcSign",
		Size = UDim2.fromScale(9, 3),
		StudsOffsetWorldSpace = Vector3.new(0, 4.2, 0),
		LightInfluence = 0,
		MaxDistance = 90,
		Adornee = root,
		Parent = model,
	})
	local pill = Build.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.62),
		Size = UDim2.fromScale(1, 0.55),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Parent = sign,
	}, { Build.corner(UDim.new(1, 0)), Build.gradient(Theme.BgLight, Theme.BgDark), Build.stroke(COLOR[kind] or Theme.Gold, 2) })
	Build.text({ Size = UDim2.new(1, -10, 1, -4), Position = UDim2.fromOffset(5, 2), Text = Locale.t(`npc.title.{kind}`), TextColor3 = COLOR[kind] or Theme.Gold, MaxTextSize = 40, Parent = pill })
	local icon = Art.icon(ICON[kind] or "Sign", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 0.38), Size = UDim2.fromScale(0.3, 0.5), Parent = sign })
	local head = model:FindFirstChild("Head")
	local npc: Npc = { Model = model, Kind = kind, Root = root, Base = root.CFrame, Wave = wave, Near = false, Sign = sign, Icon = icon,
		LastWave = 0, Face = head and head:FindFirstChildOfClass("FaceControls"), NextBlink = os.clock() + math.random() * 3,
		Smile = 0, Talk = 0, LastBark = -BARK_GAP, NextQuirk = os.clock() + 2 + math.random() * 3, Runes = {},
		-- Só a runa "solta" (atributo Familiar) orbita; o cristal preso ao cajado antigo fica onde está.
		Crystal = (function()
			local c = model:FindFirstChild("RuneCrystal")
			return if c and c:IsA("BasePart") and c:GetAttribute("Familiar") then c else nil
		end)() }
	npcs[model] = npc
	if kind == "Stable" then makePet(npc) elseif kind == "Mentor" then makeMagic(npc) end
end

function NpcController.Start()
	for _, m in CollectionService:GetTagged("NPC") do
		task.spawn(add, m)
	end
	CollectionService:GetInstanceAddedSignal("NPC"):Connect(function(m)
		task.spawn(add, m)
	end)
	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		local kind = prompt:GetAttribute("Kind")
		local model = prompt:FindFirstAncestorOfClass("Model")
		local npc = model and npcs[model]
		if npc then
			Build.pop(npc.Icon, 0.5)
			Juice.burst(npc.Root.Position + Vector3.new(0, 3, 0), COLOR[npc.Kind] or Theme.Gold, 10, "star", 0.6)
			Audio.play("Notify", { pitch = 1.3, volume = 0.5 })
		end
		if kind == "Guide" then
			-- Ancião do tutorial: conversa (o TutorialController decide as falas).
			local TutorialController = require(script.Parent.TutorialController) :: any
			TutorialController.talk()
		elseif kind == "Mentor" then
			require(script.Parent.GrimoireController).open(true)
		elseif kind == "Market" then
			local ShopController = require(script.Parent.ShopController) :: any
			ShopController.open()
		elseif kind == "Stable" then
			local TutorialController = require(script.Parent.TutorialController) :: any
			if TutorialController.teamActive() then
				TutorialController.teamGuide() -- tutorial do time: o Bento explica e abre com o guia
				return
			end
			local InventoryController = require(script.Parent.InventoryController) :: any
			InventoryController.open()
		end
	end)
	RunService.PreRender:Connect(function()
		local t = os.clock()
		local hrp = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		for model, npc in npcs do
			if not model.Parent then
				npcs[model] = nil
				continue
			end
			npc.Icon.Position = UDim2.fromScale(0.5, 0.38 + math.sin(t * 2.5) * 0.04)
			npc.Icon.Rotation = math.sin(t * 1.8) * 8
			local d = if hrp then (hrp.Position - npc.Root.Position).Magnitude else math.huge
			if d > 140 then continue end -- longe: nada roda
			local near = d < 22
			if near and not npc.Near then
				if t - npc.LastWave > 8 and npc.Wave then
					npc.LastWave = t
					npc.Wave:Play(0.2)
					Audio.playAt("UiHover", npc.Root.Position, { volume = 0.5, pitch = 1.4 })
					-- Bento: o Mossy acorda num pulinho.
					if npc.Pet then
						task.spawn(function()
							local pet, base = npc.Pet :: Model, npc.PetBase :: CFrame
							for i = 0, 1, 1 / 14 do
								if pet.Parent then pet:PivotTo(base * CFrame.new(0, math.sin(math.pi * i) * 1.2, 0)) end
								task.wait()
							end
							Audio.playAt("Chomp", base.Position, { volume = 0.3, pitch = 1.9 })
						end)
					end
				end
				if t - npc.LastBark > BARK_GAP and not localPlayer:GetAttribute("Cinema") then
					npc.LastBark = t
					local persona = PERSONA[npc.Kind] or PERSONA.Market
					task.delay(0.6, bark, npc, `npc.bark.{npc.Kind}.{math.random(1, persona.Barks)}`)
				end
			end
			npc.Near = near
			-- Vira o rosto para você quando está perto (só o eixo Y, suave). Lyra levita.
			local base = npc.Base
			if npc.Kind == "Mentor" then
				base += Vector3.new(0, 0.3 + math.sin(t * 1.6) * 0.15, 0)
			end
			local goal = if near and hrp
				then CFrame.lookAt(base.Position, Vector3.new(hrp.Position.X, base.Position.Y, hrp.Position.Z))
				else base
			npc.Root.CFrame = npc.Root.CFrame:Lerp(goal, 0.08)

			-- Rosto: pisca, sorri quando você chega, mexe a boca falando.
			if t >= npc.NextBlink then
				npc.NextBlink = t + 2.5 + math.random() * 3
				setFace(npc.Face, "LeftEyeClosed", 1)
				setFace(npc.Face, "RightEyeClosed", 1)
				task.delay(0.12, function()
					setFace(npc.Face, "LeftEyeClosed", 0)
					setFace(npc.Face, "RightEyeClosed", 0)
				end)
			end
			npc.Smile += ((if near then 0.7 else 0.15) - npc.Smile) * 0.08
			setFace(npc.Face, "LeftLipCornerPuller", npc.Smile)
			setFace(npc.Face, "RightLipCornerPuller", npc.Smile)
			setFace(npc.Face, "JawDrop", if t < npc.Talk then 0.25 + math.abs(math.sin(t * 22)) * 0.35 else 0)

			-- Manias.
			if npc.Kind == "Market" and t >= npc.NextQuirk then
				npc.NextQuirk = t + 4.5 + math.random() * 3
				tossApple(npc)
			elseif npc.Kind == "Stable" and npc.Pet and npc.PetBase and npc.Pet.Parent and t - npc.LastWave > 1.2 then
				-- Respira dormindo.
				npc.Pet:PivotTo((npc.PetBase :: CFrame) * CFrame.new(0, math.sin(t * 1.4) * 0.05, 0) * CFrame.Angles(math.sin(t * 1.4) * 0.03, 0, 0))
			elseif npc.Kind == "Mentor" then
				if npc.Ring then npc.Ring.Transparency = 0.5 + math.sin(t * 2) * 0.15 end
				for i, rune in npc.Runes do
					local a = t * 0.9 + i * (math.pi * 2 / 3)
					rune.CFrame = CFrame.new(npc.Base.Position + Vector3.new(math.cos(a) * 2.2, 0.8 + math.sin(t * 2 + i) * 0.5, math.sin(a) * 2.2))
						* CFrame.Angles(0, -a, math.sin(t * 3 + i) * 0.4)
				end
				if t >= npc.NextQuirk then
					npc.NextQuirk = t + 3 + math.random() * 2
					Juice.burst(npc.Root.Position + Vector3.new(0, 1, 0), COLOR.Mentor, 6, "star", 0.5)
				end
			elseif npc.Kind == "Guide" and npc.Crystal then
				-- A runa-cristal gira em volta do Ancião, como um bichinho.
				local a = t * 0.8
				npc.Crystal.CFrame = CFrame.new(npc.Base.Position + Vector3.new(math.cos(a) * 1.9, 1.9 + math.sin(t * 2.2) * 0.3, math.sin(a) * 1.9))
					* CFrame.Angles(0, t * 1.5, 0.4)
				if t >= npc.NextQuirk then
					npc.NextQuirk = t + 4 + math.random() * 2
					Juice.burst(npc.Crystal.Position, COLOR.Guide, 8, "spark", 0.5)
				end
			end
		end
	end)
	local _ = TweenService
end

return NpcController
