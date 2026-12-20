--!strict
-- Tutorial curto (GDD §19; dono, 19/12/2026): o Ancião Oren explica quem você é e dá o ovo →
-- levar o ovo ao Jardim e chocar → vencer o primeiro Runan (domar ou finalizar).
-- Passo derivado do estado do servidor (Starter/Stats). Só cliente; nunca altera economia.
-- Onboarding: conversa com retrato (DialogueController), banner com o objetivo, seta 3D com distância,
-- trilha brilhante no chão até o alvo e balões do Ancião na luta (dicas na hora certa, sem pausar).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Locale = require(Shared.Locale)
local Theme = require(script.Parent.Parent.UI.Theme)
local Build = require(script.Parent.Parent.UI.Build)
local HudLayout = require(script.Parent.Parent.UI.HudLayout)
local Input = game:GetService("UserInputService")
local Art = require(script.Parent.Parent.UI.Art)
local Audio = require(script.Parent.Parent.Lib.Audio)
local Juice = require(script.Parent.Parent.Lib.Juice)
local StateController = require(script.Parent.StateController)
local HudController = require(script.Parent.HudController)
local DialogueController = require(script.Parent.DialogueController)
local Commands = require(script.Parent.Parent.Lib.Commands)

local TutorialController = {}

local RESOLVE_INTERVAL = 0.2
local ARRIVED_DISTANCE = 7
local TRAIL_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"
local ELDER_TALK_DISTANCE = 13 -- chega perto do Ancião e a conversa começa sozinha (primeira vez)
local SPEAKER = "npc.title.Guide"

local localPlayer = Players.LocalPlayer
local banner: Frame
local bannerText: TextLabel
local stepLabel: TextLabel
local marker: BillboardGui
local markerDist: TextLabel
local markerTarget: BasePart? = nil
local trail: Beam
local trailFrom: Attachment
local trailTo: Attachment
local currentStep = -1
local bannerKey = ""
local talking = false
local autoTalked = false
local saidFight = false
local saidStunned = false
local lastResult = "" -- "Tamed" | "Defeated": fala final do Ancião

-- Passos (tutorial curto, dono 19/12/2026):
--   1 GIFT  falar com o Ancião (ele explica quem você é e dá o ovo)
--   2 EGG   levar o ovo ao Jardim, pôr no pedestal e chocar
--   3 FIGHT vencer o primeiro Runan (domar OU finalizar)
local GIFT, EGG, FIGHT = 1, 2, 3
local STEPS = 3
-- Tutorial opcional (dono, 20/12/2026): domou com o time cheio → convite para aprender a montar o
-- time. Aceitou: trilha até o Bento, ele explica e abre o Estábulo com o guia. Visto/recusado fica
-- salvo em Settings.TipTeam e não volta.
local TEAM = 4
local BENTO_TALK_DISTANCE = 11
local teamQuest: string? = nil -- id do Runan novo que o guia vai mostrar
local bentoTalked = false
local offer: Frame
local offering = false
local apply: (step: number, data: any, previous: any) -> () -- definida mais abaixo
local function stepKey(step: number): string
	return if step == GIFT then "tut.elder" elseif step == EGG then "tut.egg" elseif step == TEAM then "tut.team" else "tut.1"
end
local function stepFor(data: any): number
	if data.Starter == "Gift" then
		return GIFT
	elseif data.Starter == "Egg" then
		return EGG
	elseif (data.Stats.Captures or 0) == 0 and (data.Stats.Defeats or 0) == 0 then
		return FIGHT
	end
	return if teamQuest then TEAM else 0
end

local function elder(): Model?
	local hub = workspace:FindFirstChild("World") and workspace.World:FindFirstChild("Hub")
	local npcs = hub and hub:FindFirstChild("NPCs")
	local m = npcs and npcs:FindFirstChild("Anciao")
	return if m and m:IsA("Model") then m else nil
end

local function forest(): Instance?
	return workspace.World.Biomes:FindFirstChild("Forest")
end

local function inForest(position: Vector3): boolean
	local f = forest()
	local ground = f and f:FindFirstChild("Ground") :: BasePart?
	if not ground then
		return false
	end
	local p = ground.CFrame:PointToObjectSpace(position)
	return math.abs(p.X) < ground.Size.X / 2 and math.abs(p.Z) < ground.Size.Z / 2
end

local function nearestFreeCreature(position: Vector3): BasePart?
	local best: BasePart? = nil
	local bestDist = math.huge
	for _, model in CollectionService:GetTagged("WildCreature") do
		if model:IsA("Model") and model.PrimaryPart and model:GetAttribute("ReservedBy") == nil and model:IsDescendantOf(workspace)
			and not model:GetAttribute("Dummy") then
			local d = (model.PrimaryPart.Position - position).Magnitude
			if d < bestDist then
				bestDist = d
				best = model.PrimaryPart
			end
		end
	end
	return best
end

local function portalBack(): BasePart?
	local portal = workspace.World:FindFirstChild("Portal_Hub", true)
	return portal and portal:FindFirstChild("Gate") :: BasePart?
end

-- Alvo do passo atual + chave do texto do banner.
local function resolve(step: number, position: Vector3): (BasePart?, string)
	if (step == GIFT or step == EGG) and localPlayer:GetAttribute("World") ~= "Hub" then
		return portalBack(), "tut.back"
	end
	if step == GIFT then
		local m = elder()
		return m and m:FindFirstChild("HumanoidRootPart") :: BasePart?, "tut.elder"
	elseif step == EGG then
		local hub = workspace.World:FindFirstChild("Hub")
		local altar = hub and hub:FindFirstChild("Altar", true)
		local part = altar and (if altar:IsA("BasePart") then altar else altar:FindFirstChildWhichIsA("BasePart", true))
		return part :: BasePart?, "tut.egg"
	elseif step == FIGHT and localPlayer:GetAttribute("World") ~= "Forest" then
		local portal = workspace.World:FindFirstChild("Portal_Forest", true)
		return portal and portal:FindFirstChild("Gate") :: BasePart?, "tut.0"
	elseif step == FIGHT then
		if inForest(position) then
			local creature = nearestFreeCreature(position)
			if creature then
				return creature, "tut.1b"
			end
		end
		local f = forest()
		return f and f:FindFirstChild("GateTop") :: BasePart?, "tut.1"
	elseif step == TEAM then
		if localPlayer:GetAttribute("World") ~= "Hub" then
			return portalBack(), "tut.back"
		end
		local hub = workspace.World:FindFirstChild("Hub")
		local npcs = hub and hub:FindFirstChild("NPCs")
		local bento = npcs and npcs:FindFirstChild("Tratador")
		return bento and bento:FindFirstChild("HumanoidRootPart") :: BasePart?, "tut.team"
	end
	return nil, stepKey(step)
end

local function setBannerKey(key: string, animate: boolean)
	if key == bannerKey then
		return
	end
	bannerKey = key
	bannerText.Text = Locale.t(key)
	if animate and banner.Visible then
		Build.pop(banner, 0.15)
		Audio.play("Sparkle", { pitch = 1.2 })
	end
end

local function showBanner(step: number)
	banner.Visible = true
	stepLabel.Text = if step == TEAM then "★" else `{step}/{STEPS}`
	local scale = Build.scaleOf(banner)
	scale.Scale = 0.5
	TweenService:Create(scale, Theme.Ease.Pop, { Scale = 1 }):Play()
end

-- O ovo sai do cajado do Ancião, voa até o jogador e entra na bolsa do HUD.
local function giveEggFx()
	local m = elder()
	local crystal = m and m:FindFirstChild("RuneCrystal") :: BasePart?
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local template = game:GetService("ReplicatedStorage"):FindFirstChild("Assets")
		and game:GetService("ReplicatedStorage").Assets:FindFirstChild("StarterEgg")
	if not crystal or not root or not template then
		return
	end
	Juice.burst(crystal.Position, Color3.fromRGB(150, 235, 255), 22, "star", 1.2)
	Audio.play("EggShimmer", { volume = 0.7, pitch = 1.1 })
	local egg = (template :: Model):Clone()
	egg.Parent = Juice.folder()
	local from = crystal.Position
	local start = os.clock()
	local duration = 0.9
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local a = math.clamp((os.clock() - start) / duration, 0, 1)
		local e = 1 - (1 - a) ^ 3
		local to = root.Position + Vector3.new(0, 1.8, 0)
		local p = from:Lerp(to, e) + Vector3.new(0, math.sin(math.pi * a) * 3, 0)
		egg:PivotTo(CFrame.new(p) * CFrame.Angles(0, a * math.pi * 4, 0))
		if a >= 1 then
			conn:Disconnect()
			egg:Destroy()
			Juice.burst(to, Theme.Gold, 18, "spark", 1)
			Audio.play("Sparkle", { pitch = 1.3 })
		end
	end)
end

-- Conversa com o Ancião (prompt "Conversar" ou chegando perto no passo 1).
function TutorialController.talk()
	if talking then
		return
	end
	local data = StateController.data
	if not data then
		return
	end
	local m = elder()
	talking = true
	if data.Starter == "Gift" then
		autoTalked = true
		DialogueController.play(SPEAKER, { "elder.intro.1", "elder.intro.2", "elder.intro.3", "elder.intro.4" }, m)
		giveEggFx()
		Commands.takeEgg()
	else
		local key = if data.Starter == "Egg" then "elder.intro.4"
			elseif currentStep == FIGHT then "elder.hatched"
			else `elder.chat.{math.random(1, 3)}`
		DialogueController.play(SPEAKER, { key }, m)
	end
	talking = false
end

-- Fim do tutorial do time (concluído no guia do Estábulo).
local function finishTeamQuest()
	teamQuest = nil
	Commands.setSetting("TipTeam", true)
	local data = StateController.data
	if data then apply(stepFor(data), data, nil) end
end

function TutorialController.teamActive(): boolean
	return teamQuest ~= nil
end

-- Chegou no Bento (ou abriu o Estábulo) durante o tutorial do time: ele explica e o guia começa.
function TutorialController.teamGuide()
	local id = teamQuest
	if not id then return end
	local InventoryController = require(script.Parent.InventoryController) :: any
	if InventoryController.guiding() then return end
	if not bentoTalked then
		bentoTalked = true
		local hub = workspace.World:FindFirstChild("Hub")
		local bento = hub and hub:FindFirstChild("NPCs") and hub.NPCs:FindFirstChild("Tratador")
		DialogueController.play("npc.title.Stable", { "tut.team.bento1", "tut.team.bento2" }, bento)
	end
	if teamQuest then
		InventoryController.startGuide(id, finishTeamQuest)
	end
end

local function hideOffer(accepted: boolean, newId: string?)
	if not offering then return end
	offering = false
	local t = TweenService:Create(Build.scaleOf(offer), Theme.Ease.In, { Scale = 0 })
	t.Completed:Once(function() if not offering then offer.Visible = false end end)
	t:Play()
	if accepted and newId then
		teamQuest = newId
		bentoTalked = false
		Audio.play("Sparkle", { pitch = 1.1 })
		local data = StateController.data
		if data then apply(stepFor(data), data, nil) end
	elseif not accepted then
		Commands.setSetting("TipTeam", true) -- "Agora não": não pergunta de novo
	end
end

local function showOffer(newId: string, name: string)
	if offering or teamQuest then return end
	offering = true
	local text = offer:FindFirstChild("Text", true) :: TextLabel
	text.Text = Locale.t("tut.team.offer.text", { name = name })
	offer:SetAttribute("NewId", newId)
	offer.Visible = true
	local s = Build.scaleOf(offer)
	s.Scale = 0.4
	TweenService:Create(s, Theme.Ease.Pop, { Scale = 1 }):Play()
	Audio.play("Notify", { pitch = 1.1 })
	-- Ignorou: some sozinho e pode aparecer na próxima vez.
	task.delay(20, function()
		if offering and offer:GetAttribute("NewId") == newId then
			offering = false
			offer.Visible = false
		end
	end)
end

-- Dicas da luta (o banner some na luta): balão do Ancião na hora certa, uma vez cada.
local function battleHints()
	if currentStep ~= FIGHT then
		return
	end
	local battleId = localPlayer:GetAttribute("BattleTarget") :: string?
	if not battleId or string.sub(battleId,1,6)=="Dummy_" then
		return
	end
	if not saidFight then
		saidFight = true
		DialogueController.bubble(SPEAKER, "elder.fight", elder(), 6)
	end
	if not saidStunned then
		for _, model in CollectionService:GetTagged("WildCreature") do
			if model:IsA("Model") and model:GetAttribute("SpawnId") == battleId and model:GetAttribute("Stunned") then
				saidStunned = true
				DialogueController.bubble(SPEAKER, "elder.stunned", elder(), 9)
				break
			end
		end
	end
end

function apply(step: number, data: any, previous: any)
	if step == currentStep then
		return
	end
	local before = currentStep
	currentStep = step
	markerTarget = nil -- resolvido no loop (streaming/atributos podem chegar depois)
	bannerKey = ""

	if step == 0 then
		if before == TEAM then
			-- Fim do tutorial do time: comemoração própria (sem a fala final do Ancião).
			Audio.play("Fanfare")
			Juice.burst((localPlayer.Character and localPlayer.Character:GetPivot().Position or Vector3.zero) + Vector3.new(0, 4, 0), Theme.Gold, 30, "confetti")
			local NotifyController = require(script.Parent.NotifyController) :: any
			NotifyController.show(Locale.t("n.teamTutDone"), "reward")
		elseif before > 0 then
			Audio.play("Fanfare")
			Juice.burst((localPlayer.Character and localPlayer.Character:GetPivot().Position or Vector3.zero) + Vector3.new(0, 4, 0), Theme.Gold, 40, "confetti")
			local NotifyController = require(script.Parent.NotifyController) :: any
			NotifyController.show(Locale.t("n.tutorialDone"), "reward")
			local tamed = previous and (data.Stats.Captures or 0) > (previous.Stats.Captures or 0)
			lastResult = if tamed then "Tamed" else "Defeated"
			-- Fala final depois da comemoração da vitória.
			task.delay(4, function()
				DialogueController.bubble(SPEAKER, if lastResult == "Tamed" then "elder.tamed" else "elder.defeated", elder(), 10)
			end)
		end
		if banner.Visible then
			local t = TweenService:Create(Build.scaleOf(banner), Theme.Ease.In, { Scale = 0 })
			t.Completed:Once(function()
				if currentStep == 0 then
					banner.Visible = false
				end
			end)
			t:Play()
		end
		return
	end

	if step == GIFT and before ~= GIFT then
		autoTalked = false -- perfil novo (ou reset no Studio): o Ancião recebe de novo
	end
	if step == FIGHT and before ~= FIGHT then
		saidFight, saidStunned = false, false
	end
	setBannerKey(stepKey(step), false)
	showBanner(step)
	if before > 0 then
		Audio.play("Sparkle")
	end
	-- Chocou: o Ancião manda para a Floresta (depois da cena do ovo).
	if step == FIGHT and before == EGG then
		task.spawn(function()
			-- Espera a cena do ovo acabar (ela esconde a UI) e fala logo depois.
			repeat
				task.wait(0.25)
			until not localPlayer:GetAttribute("Cinema") or currentStep ~= FIGHT
			task.wait(0.9)
			if currentStep == FIGHT then
				DialogueController.bubble(SPEAKER, "elder.hatched", elder(), 8)
			end
		end)
	end
end

function TutorialController.Init()
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local gui = Build.new("ScreenGui", {
		Name = "Tutorial",
		ResetOnSpawn = false,
		DisplayOrder = 4,
		Parent = playerGui,
	})
	banner = Build.new("Frame", {
		Name = "Banner",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -22),
		Size = UDim2.new(0.55, 0, 0, 52),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = gui,
	}, {
		Build.new("UISizeConstraint", { MaxSize = Vector2.new(500, 52) }),
	})
	Art.frame("Panel", { Name = "Skin", ZIndex = 0, Parent = banner }, 0.15)
	-- Passo numa medalha dourada presa na ponta esquerda.
	local medal = Art.icon("Medal", {
		Name = "Medal", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, 8, 0.5, 0),
		Size = UDim2.fromOffset(58, 58), ZIndex = 3, Parent = banner,
	})
	stepLabel = Build.text({
		Name = "Step",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.47),
		Size = UDim2.fromScale(0.62, 0.36),
		TextColor3 = Color3.fromRGB(110, 62, 14),
		TextStrokeTransparency = 1,
		MaxTextSize = 16,
		ZIndex = 4,
		Parent = medal,
	})
	bannerText = Build.text({
		Name = "Text",
		Size = UDim2.new(1, -66, 1, -16),
		Position = UDim2.fromOffset(46, 8),
		TextColor3 = Theme.Text,
		TextStrokeTransparency = 1,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		MaxTextSize = 17,
		Parent = banner,
	})

	-- Convite do tutorial do time (topo da tela, fora do caminho da luta).
	offer = Build.new("Frame", {
		Name = "TeamOffer", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 86),
		Size = UDim2.fromOffset(440, 150), BackgroundTransparency = 1, Visible = false, Parent = gui,
	})
	Art.frame("Panel", { Name = "Skin", ZIndex = 0, Parent = offer }, 0.2)
	Art.icon("Barn", { Position = UDim2.fromOffset(16, 18), Size = UDim2.fromOffset(62, 62), ZIndex = 2, Parent = offer })
	Build.text({ Name = "Title", Position = UDim2.fromOffset(88, 14), Size = UDim2.new(1, -104, 0, 28),
		Text = Locale.t("tut.team.offer.title"), TextColor3 = Theme.Gold, MaxTextSize = 24,
		TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 2, Parent = offer })
	Build.text({ Name = "Text", Position = UDim2.fromOffset(88, 42), Size = UDim2.new(1, -104, 0, 44), Text = "",
		TextColor3 = Theme.Text, MaxTextSize = 16, TextWrapped = true, Font = Theme.FontBody,
		TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 2, Parent = offer })
	local yes = Build.button({ Name = "Yes", Size = UDim2.fromOffset(190, 46), Position = UDim2.new(0.5, -196, 1, -58),
		Text = Locale.t("tut.team.yes"), Color = Theme.Good, TextSize = 20, Parent = offer }, function()
		hideOffer(true, offer:GetAttribute("NewId"))
	end)
	local no = Build.button({ Name = "No", Size = UDim2.fromOffset(170, 46), Position = UDim2.new(0.5, 6, 1, -58),
		Text = Locale.t("tut.team.no"), Color = Theme.Locked, TextSize = 18, Parent = offer }, function()
		hideOffer(false)
	end)
	yes.ZIndex, no.ZIndex = 3, 3

	marker = Build.new("BillboardGui", {
		Name = "TutorialMarker",
		Size = UDim2.fromOffset(90, 110),
		StudsOffset = Vector3.new(0, 6, 0),
		AlwaysOnTop = true,
		LightInfluence = 0,
		Enabled = false,
		ResetOnSpawn = false,
		Parent = playerGui,
	})
	local arrow = Build.text({ Name = "Arrow", Size = UDim2.new(1, 0, 0, 70), Text = "⬇", TextColor3 = Theme.Gold, TextStrokeTransparency = 0, MaxTextSize = 70, Parent = marker })
	markerDist = Build.text({ Name = "Dist", Position = UDim2.fromOffset(0, 72), Size = UDim2.new(1, 0, 0, 30), MaxTextSize = 24, Parent = marker })

	-- Trilha: Beam com brilhos correndo do pé do jogador até o alvo.
	trailTo = Build.new("Attachment", { Name = "TutorialTrailTo", Parent = workspace.Terrain })
	trailFrom = Build.new("Attachment", { Name = "TutorialTrailFrom", Parent = workspace.Terrain })
	trail = Build.new("Beam", {
		Name = "TutorialTrail",
		Attachment0 = trailFrom,
		Attachment1 = trailTo,
		Texture = TRAIL_TEXTURE,
		TextureMode = Enum.TextureMode.Static,
		TextureLength = 3,
		TextureSpeed = 1.2,
		Width0 = 1.8,
		Width1 = 1.8,
		FaceCamera = true,
		LightEmission = 1,
		LightInfluence = 0,
		Segments = 40,
		Color = ColorSequence.new(Theme.Gold, Color3.fromRGB(255, 250, 200)),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.9),
			NumberSequenceKeypoint.new(0.12, 0.15),
			NumberSequenceKeypoint.new(1, 0.1),
		}),
		Enabled = false,
		Parent = workspace.Terrain,
	})

	local function arrange()
		gui.Enabled = localPlayer:GetAttribute("BattleTarget") == nil
		local size = gui.AbsoluteSize
		local touch = Input.PreferredInput == Enum.PreferredInput.Touch
		local dock = HudLayout.actions(size,touch)
		local left = if touch then math.min(133,size.X*.19) else (if size.X<840 or size.Y<510 then 36 else 232)
		local right = dock.PlayerLeft-12
		local width = math.min(500,right-left)
		local x = math.min(math.max(size.X/2,left+width/2),right-width/2)
		local bottom = dock.Bottom+12
		if dock.Stacked then
			width = math.min(310,size.X-104)
			x = size.X/2-18
			bottom = dock.Bottom+124
		elseif width < 190 then
			width = math.max(150, width)
			x = right-width/2
		end
		banner.Size = UDim2.fromOffset(width,52)
		banner.Position = UDim2.new(0,x,1,-bottom)
		medal.Size = UDim2.fromOffset(if width<290 then 40 else 52,if width<290 then 40 else 52)
		local inset = if width<290 then 31 else 40
		bannerText.Position = UDim2.fromOffset(inset,7)
		bannerText.Size = UDim2.new(1,-inset-10,1,-14)
	end
	localPlayer:GetAttributeChangedSignal("BattleTarget"):Connect(arrange)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(arrange)
	Input:GetPropertyChangedSignal("PreferredInput"):Connect(arrange)
	arrange()

	local accumulator = RESOLVE_INTERVAL
	RunService.PreRender:Connect(function(dt)
		local character = localPlayer.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		-- Banner some durante a conversa (a caixa de diálogo ocupa a parte de baixo).
		gui.Enabled = localPlayer:GetAttribute("BattleTarget") == nil and not DialogueController.isOpen()
			and playerGui.HUD.Enabled
		if currentStep <= 0 or DialogueController.isOpen() or not root or localPlayer:GetAttribute("Cinema") then
			marker.Enabled = false
			trail.Enabled = false
			return
		end
		battleHints()
		-- Passo 1: chegou perto do Ancião, a conversa começa sozinha (uma vez por sessão).
		if currentStep == GIFT and not autoTalked and not talking then
			local m = elder()
			local hrp = m and m:FindFirstChild("HumanoidRootPart") :: BasePart?
			if hrp and (hrp.Position - root.Position).Magnitude < ELDER_TALK_DISTANCE then
				autoTalked = true
				task.spawn(TutorialController.talk)
			end
		end

		-- Tutorial do time: chegou perto do Bento → ele fala e abre o Estábulo com o guia.
		if currentStep == TEAM and not bentoTalked and markerTarget and markerTarget.Parent
			and markerTarget.Parent.Name == "Tratador"
			and (markerTarget.Position - root.Position).Magnitude < BENTO_TALK_DISTANCE then
			task.spawn(TutorialController.teamGuide)
		end

		accumulator += dt
		if accumulator >= RESOLVE_INTERVAL or (markerTarget and not markerTarget:IsDescendantOf(workspace)) then
			accumulator = 0
			local target, key = resolve(currentStep, root.Position)
			if target ~= markerTarget then
				markerTarget = target
				marker.Adornee = target
				if target then
					Build.pop(arrow, 0.4)
				end
			end
			setBannerKey(key, true)
		end

		local target = markerTarget
		marker.Enabled = target ~= nil
		if not target then
			trail.Enabled = false
			return
		end
		local t = os.clock()
		arrow.Position = UDim2.fromOffset(0, math.abs(math.sin(t * 4)) * -14)
		local d = (root.Position - target.Position).Magnitude
		markerDist.Text = `{math.floor(d)}m`

		-- Trilha rente ao chão (altura do pé), some quando o jogador chega.
		local foot = root.Position - Vector3.new(0, 2.6, 0)
		trailFrom.WorldPosition = foot
		trailTo.WorldPosition = Vector3.new(target.Position.X, foot.Y, target.Position.Z)
		trail.Enabled = d > ARRIVED_DISTANCE
		-- Pulso suave de largura para a trilha "respirar".
		local w = 1.6 + math.sin(t * 5) * 0.25
		trail.Width0 = w
		trail.Width1 = w
	end)

	Locale.Changed:Connect(function()
		if bannerKey ~= "" then
			bannerText.Text = Locale.t(bannerKey)
		end
	end)
end

function TutorialController.Start()
	StateController.Changed:Connect(function(data, previous)
		apply(stepFor(data), data, previous)
		-- Domou com o time cheio (o novo não entrou no time) e ainda não viu o tutorial do time.
		if not previous or data.Settings.TipTeam or teamQuest or offering or stepFor(data) ~= 0 then return end
		if (data.Stats.Captures or 0) <= (previous.Stats.Captures or 0) then return end
		for id, rec in data.Creatures do
			if not previous.Creatures[id] and not table.find(data.Equipped, id) then
				local name = require(script.Parent.Parent.Lib.VariantFx).name(rec.Species, rec.Element)
				task.spawn(function()
					-- Depois da revelação da captura e do toast.
					repeat task.wait(0.3) until not localPlayer:GetAttribute("Cinema") and not localPlayer:GetAttribute("BattleTarget")
					task.wait(3.5)
					showOffer(id, name)
				end)
				break
			end
		end
	end)
end

return TutorialController
