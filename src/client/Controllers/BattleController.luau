--!strict
-- A luta usa o estado do servidor. CombatDeck organiza os comandos por personagem.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Net = require(Shared.Net)
local Commands = require(script.Parent.Parent.Lib.Commands)
local Locale = require(Shared.Locale)
local Format = require(Shared.Util.Format)
local CreatureVisual = require(script.Parent.Parent.Lib.CreatureVisual)
local FormFx = require(script.Parent.Parent.Lib.FormFx)
local Theme = require(script.Parent.Parent.UI.Theme)
local Build = require(script.Parent.Parent.UI.Build)
local HudLayout = require(script.Parent.Parent.UI.HudLayout)
local Audio = require(script.Parent.Parent.Lib.Audio)

local Feedback = require(script.Parent.Parent.Lib.CombatFeedback)

local freeAim = require(Shared.Util.FreeAim)
local CameraController = require(script.Parent.CameraController)
local CollectionService = game:GetService("CollectionService")
local WorldFx = require(script.Parent.WorldFxController)
local LeashRing = require(script.Parent.Parent.Lib.LeashRing)
local lastLeashSecond: number? = nil
local Prompts = require(script.Parent.PromptController)
local Tamer = require(script.Parent.TamerController)
local BattleController = {}

local localPlayer = Players.LocalPlayer

local Glyph = require(script.Parent.Parent.UI.SkillGlyph)
local VariantFx = require(script.Parent.Parent.Lib.VariantFx)
local StarFx = require(script.Parent.Parent.Lib.StarFx)
local ElementBadge = require(script.Parent.Parent.UI.ElementBadge)
local Art = require(script.Parent.Parent.UI.Art)
local ClassBadge = require(script.Parent.Parent.UI.ClassBadge)
local EnemyPlate = require(script.Parent.Parent.UI.EnemyPlate)
-- Tinta da moldura do painel do inimigo comum (o dourado puro fica para o chefe).
local ENEMY_TINT = Color3.fromRGB(255, 170, 160)

type Card = {
	Frame: TextButton,
	Name: TextLabel,
	Class: ImageLabel, -- brasão da classe (Config/Classes)
	Fill: GuiObject,
	Skin: ImageLabel, -- moldura de carta (UiArt "Card"), tingida conforme o estado
	HpText: TextLabel,
	Leader: TextLabel,
	Viewport: ViewportFrame,
	Model: Model?,
	Height: number?,
	Species: string?,
	LastHp: number?,
	WasActive: boolean,
	SwapTime: TextLabel,
	Signal: UIStroke,
	Element: Frame, -- ícone do elemento no retrato
	Edge: Frame, -- seta de vantagem/desvantagem contra o selvagem da luta
	Level: TextLabel, -- "Nv. X" (Config/Levels)
	Xp: Frame, -- barra fina de XP até o próximo nível
	XpText: TextLabel, -- "XP a/b" (o número da vida fica dentro da barra verde)
	LastLevel: number?,
	LastId: string?,
	Stars: TextLabel,
	Energy: UIStroke, -- anel da Energia Rúnica (Despertar)
	EnergyRing: Frame,
	LastEnergy: number,
}
local Deck = require(script.Parent.Parent.UI.CombatDeck)
local Dodge = require(script.Parent.DodgeController)
type ActionButton = Deck.Action
local deck: Deck.View
local fit: () -> ()
local enemyClock: TextLabel

local gui: ScreenGui
local root: Frame
local teamFrame: Frame
local bossFight = false
local regalia: Frame
local enemyBar: Frame
local enemyName: TextLabel
local enemyElement: Frame
local enemyFill: Frame
local teamCount = -1
local enemyGhost: Frame
local enemyHp: TextLabel
local enemyTimer: Frame
local cue: TextLabel
-- Âncora do aviso de combate: embaixo da barra do chefe ou sozinha no topo (selvagem comum usa a
-- placa em cima da cabeça, EnemyPlate).
local cueAnchor: Frame
local timer: Frame
local cards: { Card } = {}
-- Selo "PWR do Time" sobre as cartas (soma do PWR de cada Runan, o requisito dos portais).
local teamPwr: { Frame: Frame, Value: TextLabel, Shown: number?, Tween: Tween? } = nil :: any
local buttons: { [string]: ActionButton } = {}
local inputContext: InputContext
local teamContext: InputContext
local awakenContext: InputContext
local shownBattle: boolean? = nil
local state: any = nil
local enemyConn: RBXScriptConnection? = nil
local enemyElementConn: RBXScriptConnection? = nil
local enemySpawn: string? = nil

local function serverNow(): number
	return workspace:GetServerTimeNow()
end

local function activeRecord(): any
	if not state then
		return nil
	end
	for _, member in state.Team do
		if member.Id == state.Active then
			return member
		end
	end
	return nil
end

local function press(b: ActionButton?): boolean
	if not b then
		return false
	end
	Build.pop(b.Root, if b.Ready then 0.18 else -0.08)
	if not b.Ready then
		Audio.play("Error", { volume = 0.3 })
	end
	return b.Ready
end

-- Raio da criatura: canaliza enquanto o botão fica pressionado (soltar corta e a recarga começa).
local heldBeam: number? = nil
local function isBeam(slot: number): boolean
	local rec = activeRecord()
	local id = rec and Config.Skills.forSpecies(rec.Species)[slot]
	local skill = id and Config.Skills.ById[id]
	return skill ~= nil and skill.Kind == "Beam"
end
local function releaseSkill(slot: number)
	if heldBeam ~= slot then return end
	heldBeam = nil
	Commands.releaseSkill()
end

local function useSkill(slot: number)
	if not gui.Enabled or not state or not state.InBattle or state.Stunned then
		return
	end
	-- Um poder por vez: durante a carga os botões não respondem.
	if (state.Casting or 0) > serverNow() then
		Build.shake(buttons[`Skill{slot}`].Root, 3)
		return
	end
	if press(buttons[`Skill{slot}`]) then
		Audio.play("UiClick", { pitch = if slot == 4 then 0.65 elseif slot == 3 then 0.8 elseif slot == 2 then 0.95 else 1.1 })
		Commands.castSkill(slot)
		heldBeam = if isBeam(slot) then slot else nil
	end
end

-- Ponto do mundo sob a mira (câmera em terceira pessoa): a linha sai da câmera, pula o que está
-- entre a câmera e o Domador e para no primeiro chão/parede. Sem nada, segue até o alcance contado
-- a partir do Domador. A magia vai da mão até ESTE ponto (convergência), não na direção da câmera:
-- assim ela sai alinhada com a mira mesmo com a câmera acima e atrás do ombro.
local aimParams = RaycastParams.new()
aimParams.FilterType = Enum.RaycastFilterType.Exclude
aimParams.RespectCanCollide = true
local targetParams = RaycastParams.new()
targetParams.FilterType = Enum.RaycastFilterType.Include
targetParams.RespectCanCollide = false
local function crosshairPoint(ray: Ray, origin: Vector3): Vector3
	local ignore: { Instance } = {}
	if localPlayer.Character then table.insert(ignore, localPlayer.Character) end
	for _, tag in { "WildCreature", "FollowerCreature" } do
		for _, m in CollectionService:GetTagged(tag) do table.insert(ignore, m) end
	end
	for _, plr in Players:GetPlayers() do
		if plr.Character then table.insert(ignore, plr.Character) end
	end
	local fx = workspace:FindFirstChild("ClientFx")
	if fx then table.insert(ignore, fx) end
	aimParams.FilterDescendantsInstances = ignore
	local skip = math.max(0, (origin - ray.Origin):Dot(ray.Direction))
	local start = ray.Origin + ray.Direction * skip
	local range = Config.Combat.Spell.Range
	local hit = workspace:Raycast(start, ray.Direction * range, aimParams)
	-- A mira em cima de uma criatura (inclusive a da própria luta e o boneco) converge NELA,
	-- e não no chão atrás dela; senão o raio sai da mão e passa por baixo do alvo.
	local wild = CollectionService:GetTagged("WildCreature")
	if #wild > 0 then
		targetParams.FilterDescendantsInstances = wild
		local onCreature = workspace:Raycast(start, ray.Direction * range, targetParams)
		if onCreature and (not hit or onCreature.Distance < hit.Distance) then hit = onCreature end
	end
	return if hit then hit.Position else start + ray.Direction * range
end

-- Ajuda de mira (Config.Combat.Spell.AimAssist): se o ponto da tela está na zona em volta do bicho
-- (silhueta + margem), devolve um ponto na beirada do corpo, do lado de onde a mira está
-- (em cheio: o ponto da mira no plano do bicho). score < 1 = dentro da zona; nil = longe demais.
local function assistPoint(camera: Camera, ray: Ray, screen: Vector2, center: Vector3, size: Vector3, touch: boolean): (Vector3?, number)
	local cfg = Config.Combat.Spell.AimAssist
	local sp = camera:WorldToViewportPoint(center)
	if sp.Z <= 0 then return nil, math.huge end
	local r = size.Magnitude * 0.35 + Config.Combat.Spell.HitPadding
	local edge = camera:WorldToViewportPoint(center + camera.CFrame.RightVector * r)
	local pxR = (Vector2.new(edge.X, edge.Y) - Vector2.new(sp.X, sp.Y)).Magnitude
	local scale = camera.ViewportSize.Y / 1080
	local zone = pxR + math.min(pxR * cfg.SilhouetteMul, cfg.MaxSilhouette * scale) + cfg.Pixels * scale * (if touch then cfg.TouchMul else 1)
	local d = (screen - Vector2.new(sp.X, sp.Y)).Magnitude
	if d > zone then return nil, math.huge end
	local depth = (center - ray.Origin):Dot(ray.Direction)
	local offset = (ray.Origin + ray.Direction * depth) - center
	if d <= pxR * 0.6 then return center + offset, d / zone end -- já acerta em cheio: só converge no plano dele
	local pull = if offset.Magnitude > 0.01 then offset.Unit * math.min(offset.Magnitude, r * cfg.Edge) else Vector3.zero
	return center + pull, d / zone
end

-- Direção da mira: centro da tela (câmera presa, controle) ou ponteiro do mouse (cursor livre).
-- assist = puxa levemente para o alvo da luta (celular), sem acertar sozinho.
local function aimDirection(useMouse: boolean, assist: boolean, drag: Vector2?): (Vector3?, Vector2?, boolean)
	local camera = workspace.CurrentCamera
	local hrp = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local model = state and state.SpawnId and WorldFx.wildModel(state.SpawnId)
	if not camera or not hrp then
		return nil, nil, false
	end
	local screen = if useMouse then UserInputService:GetMouseLocation() else camera.ViewportSize / 2
	if drag then
		screen = Vector2.new(math.clamp(screen.X + drag.X, 0, camera.ViewportSize.X),
			math.clamp(screen.Y + drag.Y, 0, camera.ViewportSize.Y))
	end
	local ray = camera:ViewportPointToRay(screen.X, screen.Y)
	local origin = hrp.Position + Vector3.yAxis * 1.5
	if not model then
		local range = Config.Combat.Spell.Range
		local point = crosshairPoint(ray, origin)
		-- Bicho mais perto da mira (na tela) dentro da zona de ajuda: a magia entorta até a beirada dele.
		local best = math.huge
		for _, candidate in CollectionService:GetTagged("WildCreature") do
			if not candidate:IsA("Model") or not candidate.Parent or candidate:GetAttribute("ReservedBy") then continue end
			local pos = candidate:GetPivot().Position
			if (pos - origin).Magnitude > range + 10 then continue end
			local size = candidate:GetExtentsSize()
			local center = pos + Vector3.yAxis * size.Y * 0.45
			local pulled, score = assistPoint(camera, ray, screen, center, size, assist)
			if score < best then
				best = score
				if pulled then point = pulled end
			end
		end
		local delta = point - origin
		local direction = if delta.Magnitude > 0.01 then delta.Unit else ray.Direction
		local character = localPlayer.Character
		local found = character and freeAim(character, origin, direction)
		return direction, screen, found ~= nil
	end
	local size = model:GetExtentsSize()
	local base = (model:GetAttribute("Base") :: CFrame?) or model:GetPivot()
	-- Projeta no plano do alvo para corrigir a diferença entre câmera e mão, inclusive durante o bote.
	local visible = model:GetPivot().Position + Vector3.yAxis * size.Y * 0.45
	local depth = (visible - ray.Origin):Dot(ray.Direction)
	local point = ray.Origin + ray.Direction * math.max(1, depth)
	local offset = point - visible
	local onTarget = depth > 0 and offset.Magnitude <= size.Magnitude * 0.35 + Config.Combat.Spell.HitPadding
	-- Só a diferença horizontal entre a base lógica e o modelo visível (o bote) entra; a altura não
	-- (no boneco a base fica no pé e o pivô no meio: somar a altura jogava o raio para baixo da mira).
	local lunge = (base.Position - model:GetPivot().Position) * Vector3.new(1, 0, 1)
	local aim = if onTarget then point + lunge else crosshairPoint(ray, origin)
	if not onTarget then
		local pulled = assistPoint(camera, ray, screen, visible, size, assist)
		if pulled then aim = pulled + lunge end
	end
	local dir = (aim - origin).Unit
	local found = freeAim(localPlayer.Character :: Model, origin, dir, model)
	return dir, screen, found ~= nil
end

local function aimMode(): (boolean, boolean)
	local mouse = UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
	return mouse and UserInputService.MouseBehavior ~= Enum.MouseBehavior.LockCenter, not mouse
end

local ArcaneCharge = require(script.Parent.Parent.Lib.ArcaneCharge)
type ChargeFx = typeof(ArcaneCharge.begin(nil :: any))
type Channel = {
	slot:number, input: InputObject?, started: number, mouse: boolean, assist: boolean,
	fx: ChargeFx, startPos: Vector3,
}
local channel: Channel? = nil
local heldSpecial: {slot:number,input:InputObject?,beam:boolean?,fx:ChargeFx,id:string?}? = nil
-- Início da mira de uma magia de elemento: o anel do retículo (o mesmo do Pulso) fecha e fica na cor do elemento.
local aimStarted: number? = nil
local AIM_RING_TIME = 0.32
local spell = Config.Combat.Spell
local Specials = require(script.Parent.Parent.UI.SpecialDeck)
local nextAim = 0
local pendingSpecial = 0
local beamButtonAim = false
local function pulseSlot():number?
	if Specials.slot(1)=="Pulse" then return 1 end
	if Specials.slot(2)=="Pulse" then return 2 end
	return nil
end
local function spellButton(slot:number?)
	return if slot and slot>0 then buttons["Slot"..slot] else buttons.Spell
end
local function charged(): boolean
	return (state.SpellCharge or 0) >= spell.ChargeHits
end

local function showCharge()
	local slot=pulseSlot()
	if not slot then return end
	local b = spellButton(slot)
	local full = charged()
	b.Name.Text = Locale.t(if full then "battle.charged" else "battle.spell")
	b.Name.TextColor3 = if full then Theme.Gold else Theme.Text
	b.Ring.Color = if full then Theme.Gold else b.Accent
end

local function currentAim(): (Vector3?, Vector2?, boolean)
	local c = channel
	if not c then return aimDirection(aimMode()) end
	local drag: Vector2? = nil
	if c.input and c.input.UserInputType == Enum.UserInputType.Touch then
		local delta = c.input.Position - c.startPos
		drag = Vector2.new(delta.X, delta.Y) * 1.6
	end
	return aimDirection(c.mouse, c.assist, drag)
end

local function castSpecial(slot:number,button:boolean): boolean
	if not gui.Enabled or not state or state.Stunned or channel or Specials.busy()
		or Dodge.isActive() or os.clock()<pendingSpecial or UserInputService:GetFocusedTextBox() then return false end
	local id=Specials.slot(slot)
	if id=="" or id=="Pulse" or (localPlayer:GetAttribute("Ready"..id) or 0)>serverNow() then return false end
	local dir=if button then aimDirection(false,true) else currentAim()
	if not dir then return false end
	if Config.Spells.Defs[id] and Config.Spells.Defs[id].Kind=="Stream" then beamButtonAim=button end
	local def=Config.Spells.Defs[id]
	if def and (def.Kind=="Projectile" or def.Kind=="Stream") then
		Feedback.tint(def.Color)
		aimStarted=aimStarted or os.clock()
	end
	-- Como no Pulso: usar a magia leva a câmera para o ombro (o Raio segura enquanto dura).
	local hold=if def and def.Kind=="Stream" then Specials.duration(id)+.4 else 1.4
	CameraController.aimUntil=math.max(CameraController.aimUntil,os.clock()+hold)
	pendingSpecial=os.clock()+.28
	Commands.special(slot,dir)
	return true
end

-- Raio do Domador (magia canalizada): segurar canaliza, soltar corta.
local function beamSpell(slot:number): boolean
	local def=Config.Spells.Defs[Specials.slot(slot)]
	return def~=nil and def.Kind=="Stream"
end
local function releaseBeamSpell()
	heldSpecial=nil
	-- Sempre avisa: se o pedido do raio ainda está a caminho, o corte chega depois dele (ordem garantida).
	Commands.special(-1,nil)
	CameraController.aimUntil=os.clock()+.6
end

local function finishSpell(release: boolean)
	local c = channel
	if not c then return end
	local age = os.clock() - c.started
	local dir = if release and age >= spell.ChargeTime and age <= spell.MaxHold
		and gui.Enabled and state and not Dodge.isActive()
		then currentAim() else nil
	channel = nil
	CameraController.channeling = false
	if c.fx then c.fx.finish(dir ~= nil) end
	showCharge()
	local char = localPlayer.Character
	if dir and char then
		Feedback.cast(char, dir, true, charged())
		Commands.castSpell(dir)
		Build.pop(spellButton(c.slot).Root, 0.14)
	else
		Commands.channelSpell(false)
		if release then
			Audio.play("UiHover", { pitch = 0.68, volume = 0.38 })
			Build.shake(spellButton(c.slot).Root, 3)
		end
	end
end

local function endSpecialAim(release: boolean)
	local held = heldSpecial
	if not held or held.beam then return end
	heldSpecial = nil
	CameraController.aimUntil = 0
	local sent = release and Specials.slot(held.slot) == held.id and castSpecial(held.slot, false)
	if held.fx then held.fx.finish(sent) end
end

local function beginSpell(slot:number,input: InputObject?, fromButton: boolean)
	if heldSpecial and not heldSpecial.beam then return end
	if channel or Specials.busy() or os.clock()<pendingSpecial or not gui.Enabled or not state or Dodge.isActive() or localPlayer:GetAttribute("TamerDown")
		or localPlayer:GetAttribute("Cinema") or UserInputService:GetFocusedTextBox() then return end
	if (slot==0) ~= (state.Stunned==true) then return end
	if slot==0 then
		-- Execução: um toque e pronto (o Runan vira Essência; efeito em Lib/EssenceFx).
		Commands.execute()
		Build.pop(buttons.Spell.Root,.3)
		Audio.play("CaptureHit",{pitch=.8,volume=.7})
		return
	end
	if slot>0 and Specials.slot(slot)~="Pulse" then
		-- Magia de mira no mouse (projéteis e raios): segurar mira no ombro
		-- com o retículo na cor do elemento; soltar dispara (como o Pulso). Cura/buff seguem na hora.
		local id=Specials.slot(slot)
		local def=Config.Spells.Defs[id]
		if def and def.Kind=="Stream" then
			-- Raio (Torrente): começa ao apertar e canaliza enquanto segura; soltar corta e a recarga começa.
			if (localPlayer:GetAttribute("Ready"..id) or 0)>serverNow() then
				Build.shake(spellButton(slot).Root,3)
				return
			end
			if castSpecial(slot,fromButton) then
				heldSpecial={slot=slot,input=input,beam=true}
			end
			return
		end
		if def and def.Kind=="Projectile" and input and not fromButton then
			if (localPlayer:GetAttribute("Ready"..id) or 0)>serverNow() then
				Build.shake(spellButton(slot).Root,3)
				return
			end
			local char = localPlayer.Character
			heldSpecial={slot=slot,input=input,id=id,fx=if char then ArcaneCharge.begin(char,def.Color) else nil}
			CameraController.aimUntil=math.huge
			Feedback.tint(def.Color)
			aimStarted=os.clock()
			Audio.play("UiHover",{pitch=1.25,volume=.5})
			return
		end
		castSpecial(slot,fromButton)
		return
	end
	local char = localPlayer.Character
	if not char or state.Spell > serverNow() or not press(spellButton(slot)) then return end
	local mouse, assist = aimMode()
	local fx = ArcaneCharge.begin(char)
	if not fx then return end
	channel = {
		slot = slot, input = input, started = os.clock(), mouse = not fromButton and mouse,
		assist = fromButton or assist, fx = fx, startPos = if input then input.Position else Vector3.zero,
	}
	CameraController.channeling = true
	Commands.channelSpell(true,slot==0)
end

local function swapTo(index: number)
	if not state then
		return
	end
	local member = state.Team[index]
	local card = cards[index]
	if not member or member.Id == state.Active or member.Hp <= 0 or (state.InBattle and state.Swap > serverNow()) then
		if card then
			Build.shake(card.Frame, 4)
		end
		return
	end
	if card then
		Build.pop(card.Frame, 0.15)
	end
	Audio.play("Equip", { pitch = 1.2, volume = 0.5 })
	Commands.switchCreature(index)
end

-- Retrato 3D da criatura na carta.
local function setPortrait(card: Card, species: string, variant: string?, stage: number?)
	local key = `{species}_{variant or ""}_{stage or 1}`
	if card.Species == key then
		return
	end
	card.Species = key
	if card.Model then
		card.Model:Destroy()
		card.Model = nil
	end
	local ok, model = pcall(CreatureVisual.model, species, stage)
	if not ok or not model then
		return
	end
	if variant then
		pcall(CreatureVisual.applyVariants, model, species, variant, "Normal", false)
	end
	local _, size = model:GetBoundingBox()
	model:PivotTo(CFrame.new(0, -size.Y / 2, 0))
	model.Parent = card.Viewport
	FormFx.preview(model)
	local cam = card.Viewport.CurrentCamera or Instance.new("Camera")
	cam.FieldOfView = 35
	local r = size.Magnitude / 2
	cam.CFrame = CFrame.lookAt(Vector3.new(0, r * 0.25, -r * 2.7), Vector3.new(0, 0, 0))
	cam.Parent = card.Viewport
	card.Viewport.CurrentCamera = cam
	card.Model = model
	card.Height = size.Y
end

local function makeCard(index: number): Card
	local frame = Build.new("TextButton", {
		Name = `Card{index}`,
		Size = UDim2.fromOffset(176, 64),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Text = "",
		LayoutOrder = index,
		Parent = teamFrame,
	})
	-- Moldura de carta (arte do lote 1); a cor dela marca ativo / caído.
	local skin = Art.frame("Card", { Name = "Skin", ZIndex = 0, Parent = frame }, 0.15)
	local portraitBg = Build.new("Frame", {
		Name = "PortraitBg",
		Position = UDim2.fromOffset(7, 7),
		Size = UDim2.fromOffset(50, 50),
		BackgroundColor3 = Color3.fromRGB(24, 40, 66),
		Parent = frame,
	}, { Build.corner(UDim.new(1, 0)), Build.gradient(Color3.fromRGB(70, 118, 150), Color3.fromRGB(22, 36, 60)) })
	local viewport = Build.new("ViewportFrame", {
		Name = "Portrait",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(210, 210, 220),
		LightColor = Color3.new(1, 1, 1),
		LightDirection = Vector3.new(-1, -1, 1),
		Parent = portraitBg,
	}, { Build.corner(UDim.new(1, 0)) })
	local key = Build.new("Frame", {
		Name = "KeyChip",
		Position = UDim2.fromOffset(2, 41),
		Size = UDim2.fromOffset(20, 20),
		BackgroundColor3 = Theme.BgDark,
		ZIndex = 4,
		Parent = frame,
	}, { Build.corner(UDim.new(1, 0)), Build.stroke(Color3.new(1, 1, 1), 1.5) })
	Build.text({ Size = UDim2.fromScale(1, 1), Text = tostring(index), MaxTextSize = 14, ZIndex = 5, Parent = key })
	local name = Build.text({
		Name = "Species",
		Size = UDim2.new(1, -133, 0, 18), -- 6 px de folga antes do selo de estrelas
		Position = UDim2.fromOffset(82, 6),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
		MaxTextSize = 18,
		Parent = frame,
	})
	-- Brasão da classe antes do nome (só na carta grande; a compacta não tem nome).
	local class = Art.icon(nil, { Name = "ClassIcon", Position = UDim2.fromOffset(60, 3), Size = UDim2.fromOffset(21, 21), ZIndex = 4, Parent = frame })
	local back = Build.new("Frame", {
		Name = "HpBack",
		Size = UDim2.new(1, -72, 0, 13),
		Position = UDim2.fromOffset(60, 25),
		BackgroundTransparency = 1,
		Parent = frame,
	})
	local fill = Art.bar(back, Color3.fromRGB(110, 230, 120), 0.14)
	local hpText = Build.text({
		Name = "Hp",
		Size = UDim2.fromScale(1, 1),
		Text = "",
		TextStrokeTransparency = 0.35,
		MaxTextSize = 11,
		ZIndex = 5,
		Parent = back,
	})
	local xpText = Build.text({
		Name = "XpText",
		Size = UDim2.new(1, -120, 0, 13),
		Position = UDim2.fromOffset(63, 39),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
		TextColor3 = Color3.fromRGB(255, 214, 120),
		MaxTextSize = 12,
		Parent = frame,
	})
	-- Estrelas do Runan (Config.Stars): selo "★3" dourado; no máximo, brilha mais.
	-- A fonte não tem "★": selo com o ícone da arte à esquerda e o número à direita.
	local chip = Build.new("Frame", {
		Name = "StarChip",
		AnchorPoint = Vector2.new(1, 0),
		Size = UDim2.fromOffset(34, 16),
		Position = UDim2.new(1, -11, 0, 6),
		BackgroundColor3 = Theme.BgDark,
		BackgroundTransparency = 0.25,
		ZIndex = 6,
		Parent = frame,
	}, { Build.corner(UDim.new(1, 0)), Build.stroke(Color3.fromRGB(255, 214, 90), 1.2, 0.35) })
	Art.icon("XpStar", { Name = "Icon", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, -3, 0.5, 0),
		Size = UDim2.fromOffset(19, 19), ZIndex = 7, Parent = chip })
	local stars = Build.text({
		Name = "Stars",
		AnchorPoint = Vector2.new(1, 0.5),
		Size = UDim2.new(1, -17, 1, -2),
		Position = UDim2.new(1, -3, 0.5, 0),
		Text = "",
		TextColor3 = Color3.fromRGB(255, 214, 90),
		TextStrokeTransparency = 0.4,
		MaxTextSize = 13,
		ZIndex = 7,
		Parent = chip,
	})
	local level = Build.text({
		Name = "Level",
		AnchorPoint = Vector2.new(1, 0),
		Size = UDim2.fromOffset(56, 13),
		Position = UDim2.new(1, -13, 0, 39),
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "",
		TextColor3 = Theme.Gold,
		MaxTextSize = 13,
		Parent = frame,
	})
	local xpBack = Build.new("Frame", {
		Name = "XpBack",
		Size = UDim2.new(1, -76, 0, 4),
		Position = UDim2.fromOffset(63, 53),
		BackgroundColor3 = Color3.fromRGB(10, 14, 30),
		Parent = frame,
	}, { Build.corner(UDim.new(1, 0)) })
	local xp = Build.new("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Parent = xpBack,
	}, { Build.corner(UDim.new(1, 0)), Build.gradient(Color3.fromRGB(255, 236, 140), Color3.fromRGB(255, 170, 60)) })
	local leader = Build.text({
		Name = "Leader",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(.22, 0, 0, 0),
		Size = UDim2.fromOffset(60, 16),
		Text = Locale.t("battle.leader"),
		TextColor3 = Theme.BgDark,
		BackgroundColor3 = Color3.fromRGB(107,237,203),
		BackgroundTransparency = 0,
		TextStrokeTransparency = 1,
		MaxTextSize = 14,
		Visible = false,
		ZIndex = 6,
		Parent = frame,
	})
	Build.corner(UDim.new(1, 0)).Parent = leader
	frame.Activated:Connect(function()
		swapTo(index)
	end)
	frame.MouseEnter:Connect(function()
		TweenService:Create(Build.scaleOf(frame), Theme.Ease.Quick, { Scale = 1.05 }):Play()
	end)
	frame.MouseLeave:Connect(function()
		TweenService:Create(Build.scaleOf(frame), Theme.Ease.Quick, { Scale = 1 }):Play()
	end)
	local swapTime = Build.text({
		Name="SwapTime", Size=UDim2.fromScale(1,1), BackgroundColor3=Theme.BgDark, BackgroundTransparency=.28,
		Text="", Visible=false, ZIndex=3, MaxTextSize=17, Parent=portraitBg,
	})
	Build.corner(UDim.new(1,0)).Parent=swapTime
	local signal = Build.stroke(Theme.Gold, 3)
	signal.Enabled = false
	signal.Parent = portraitBg
	-- Energia Rúnica deste Runan (Despertar): anel dourado em volta do retrato, enche de baixo para cima.
	local energyRing = Build.new("Frame", {
		Name = "EnergyRing", Position = UDim2.fromOffset(4, 4), Size = UDim2.fromOffset(56, 56),
		BackgroundTransparency = 1, Visible = false, ZIndex = 2, Parent = frame,
	}, { Build.corner(UDim.new(1, 0)) })
	local energy = Build.stroke(Color3.fromRGB(255, 214, 110), 2.5)
	energy.Parent = energyRing
	Build.new("UIGradient", { Rotation = -90, Parent = energy })
	local element = ElementBadge.new(portraitBg, 24, { Position = UDim2.new(1, -17, 1, -17), ZIndex = 5 })
	local edge = ElementBadge.arrow(portraitBg, 22, { Position = UDim2.new(1, -14, 0, -8), ZIndex = 6 })
	return { Energy = energy, EnergyRing = energyRing, LastEnergy = -1, Frame = frame, Skin = skin, Signal=signal, SwapTime=swapTime, Name = name, Class = class, Fill = fill, HpText = hpText, Leader = leader, Viewport = viewport, Model = nil, Species = nil, LastHp = nil, WasActive = false, Element = element, Edge = edge, Level = level, Xp = xp, XpText = xpText, LastLevel = nil, LastId = nil, Stars = stars }
end

-- Nível + barra de XP da carta. Subir de nível: a barra enche, estoura em dourado
-- e o "NÍVEL!" sobe da carta (só visual; o servidor já decidiu o nível).
local function levelCard(card: Card, member: any)
	local lvl = member.Level or 1
	local frac = math.clamp((member.Xp or 0) / math.max(member.Next or 1, 1), 0, 1)
	local maxed = lvl >= Config.Levels.Max
	card.Level.Text = Locale.t("lvl.short", { n = lvl })
	card.XpText.Text = if maxed then Locale.t("lvl.max") else Locale.t("lvl.card", { a = member.Xp or 0, b = member.Next or 1 })
	if maxed then
		frac = 1
	end
	local fresh = card.LastId ~= member.Id
	local up = not fresh and card.LastLevel ~= nil and lvl > card.LastLevel
	card.LastId = member.Id
	card.LastLevel = lvl
	if fresh then
		card.Xp.Size = UDim2.fromScale(frac, 1)
		return
	end
	if up then
		local fill = TweenService:Create(card.Xp, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = UDim2.fromScale(1, 1) })
		fill:Play()
		fill.Completed:Once(function()
			card.Xp.Size = UDim2.fromScale(0, 1)
			TweenService:Create(card.Xp, TweenInfo.new(0.45, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Size = UDim2.fromScale(frac, 1) }):Play()
		end)
		Build.pop(card.Frame, 0.22)
		Build.flash(card.Frame, Theme.Gold, 0.45)
		Build.pop(card.Level, 0.5)
		local tag = Build.text({
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 0, 2),
			Size = UDim2.fromOffset(150, 26),
			Text = Locale.t("lvl.cardUp", { n = lvl }),
			TextColor3 = Theme.Gold,
			MaxTextSize = 22,
			ZIndex = 8,
			Parent = card.Frame,
		})
		Build.pop(tag, 0.6)
		TweenService:Create(tag, TweenInfo.new(1.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.new(0.5, 0, 0, -26), TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		task.delay(1.35, function()
			tag:Destroy()
		end)
	else
		TweenService:Create(card.Xp, TweenInfo.new(0.45, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Size = UDim2.fromScale(frac, 1) }):Play()
	end
end

local function hpColors(frac: number): (Color3, Color3)
	if frac < 0.3 then
		return Color3.fromRGB(255, 120, 110), Color3.fromRGB(200, 50, 60)
	elseif frac < 0.6 then
		return Color3.fromRGB(255, 210, 100), Color3.fromRGB(230, 140, 40)
	end
	return Color3.fromRGB(140, 255, 140), Color3.fromRGB(60, 190, 90)
end

-- Barra do topo só no chefe; o selvagem comum usa a placa em cima da cabeça (EnemyPlate).
local function showEnemyPanel()
	local inBattle = state ~= nil and state.InBattle == true
	enemyBar.Visible = inBattle and bossFight
	cueAnchor.Visible = inBattle
	if fit then
		fit()
	end
end

-- Barra do inimigo (lê HP/MaxHP dos atributos do modelo selvagem).
local function bindEnemy(spawnId: string?)
	if enemyElementConn then
		enemyElementConn:Disconnect()
		enemyElementConn = nil
	end
	if enemyConn then
		enemyConn:Disconnect()
		enemyConn = nil
	end
	enemySpawn = spawnId
	bossFight = false
	regalia.Visible = false
	local model = if spawnId then WorldFx.wildModel(spawnId) else nil
	if not model then
		EnemyPlate.unbind()
		showEnemyPanel()
		return
	end
	local rarity = Config.Rarities[(model:GetAttribute("Rarity") :: string?) or "Common"]
	local variant = model:GetAttribute("Variant") :: string?
	local stunMark = enemyFill.Parent and enemyFill.Parent:FindFirstChild("StunMark") :: Frame?
	if stunMark then
		stunMark.Position = UDim2.fromScale(Config.Combat.stunThreshold(rarity.Id), 0.5)
	end
	local lvl = model:GetAttribute("Level") :: number?
	local lvlBit = if lvl then `  •  {Locale.t("lvl.short", { n = lvl })}` else ""
	local starBit = `{StarFx.rich(model:GetAttribute("Stars") :: number?)} `
	enemyName.RichText = true
	if model:GetAttribute("Dummy") then
		-- Boneco de treino: inimigo normal, com o nome dele (a vida vem do TrainingController).
		enemyName.Text = `{Locale.t("dummy.name")}  •  {Locale.t("dummy.endless")}`
		enemyName.TextColor3 = Color3.fromRGB(255, 222, 130)
	elseif variant then
		enemyName.Text = `{starBit}{VariantFx.name(model:GetAttribute("Species") :: string, variant)}{lvlBit}  •  {Locale.t("rarity." .. rarity.Id)}`
		enemyName.TextColor3 = VariantFx.color(variant):Lerp(Color3.new(1, 1, 1), 0.3)
	else
		enemyName.Text = `{starBit}{model:GetAttribute("Species")}{lvlBit}  •  {Locale.t("rarity." .. rarity.Id)}`
		enemyName.TextColor3 = rarity.Color
	end
	ElementBadge.set(enemyElement, model:GetAttribute("Element") :: string?)
	bossFight = model:GetAttribute("Miniboss") == true
	regalia.Visible = bossFight
	if bossFight then
		EnemyPlate.unbind()
	else
		-- Placa em cima da cabeça: nome curto (estrelas, nome, nível); a raridade fica na cor.
		local plateName = if model:GetAttribute("Dummy") then Locale.t("dummy.name")
			else `{starBit}{if variant then VariantFx.name(model:GetAttribute("Species") :: string, variant) else model:GetAttribute("Species")}{lvlBit}`
		EnemyPlate.bind(model, plateName, enemyName.TextColor3)
	end
	showEnemyPanel()
	local skin = enemyBar:FindFirstChild("Skin") :: ImageLabel?
	if skin then
		skin.ImageColor3 = if bossFight then Color3.new(1, 1, 1) else ENEMY_TINT
	end
	local first = true
	local function refresh()
		local hp = (model:GetAttribute("HP") :: number?) or 0
		local max = math.max((model:GetAttribute("MaxHP") :: number?) or 1, 1)
		local frac = math.clamp(hp / max, 0, 1)
		enemyHp.Text = `{math.ceil(hp)} / {max}`
		enemyFill.Size = UDim2.fromScale(frac, 1)
		TweenService:Create(enemyGhost, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = UDim2.fromScale(frac, 1) }):Play()
		local stunned = frac <= Config.Combat.stunThreshold(model:GetAttribute("Rarity") :: string?) + 0.001 and not model:GetAttribute("Dummy")
		local g = enemyFill:FindFirstChildOfClass("UIGradient")
		if g then
			g.Color = if stunned then ColorSequence.new(Color3.fromRGB(255, 235, 130), Theme.Gold) else ColorSequence.new(Color3.fromRGB(255, 120, 110), Color3.fromRGB(190, 40, 60))
		end
		if bossFight then
			local fury = frac <= Config.Runebark.Phase
			enemyName.Text = "RUNEBARK   •   "..(if stunned then "✦" elseif fury then "II  "..Locale.t("boss.phase") else "I  MINIBOSS")
			enemyName.TextColor3 = if fury and not stunned then Color3.fromRGB(255,159,81) else Theme.Gold
			if g and not stunned then
				g.Color = if fury then ColorSequence.new(Color3.fromRGB(255,185,57),Color3.fromRGB(209,61,18))
					else ColorSequence.new(Color3.fromRGB(194,251,96),Color3.fromRGB(27,156,93))
			end
		end
		if not first and bossFight then
			Build.shake(enemyBar, 3)
		end
		first = false
	end
	enemyConn = model:GetAttributeChangedSignal("HP"):Connect(refresh)
	-- Elemento pode mudar no meio da luta (boneco de treino): troca o ícone com um pop.
	enemyElementConn = model:GetAttributeChangedSignal("Element"):Connect(function()
		ElementBadge.set(enemyElement, model:GetAttribute("Element") :: string?)
		Build.pop(enemyElement, 0.35)
	end)
	enemyFill.Size = UDim2.fromScale(1, 1)
	enemyGhost.Size = UDim2.fromScale(1, 1)
	refresh()
end

local function render()
	local inBattle = state ~= nil and state.InBattle == true
	local hasTeam = state ~= nil and #state.Team > 0
	root.Visible = state ~= nil
	teamFrame.Visible = hasTeam
	teamContext.Enabled = state ~= nil and gui.Enabled
	inputContext.Enabled = inBattle and not state.Stunned and gui.Enabled
	local count = if hasTeam then #state.Team else 0
	if shownBattle ~= inBattle or teamCount ~= count then
		teamCount = count
		shownBattle = inBattle
		showEnemyPanel()
	end
	deck.Pet.Visible = inBattle and not state.Stunned
	deck.Player.Visible = true
	if inBattle and enemySpawn ~= state.SpawnId then
		bindEnemy(state.SpawnId)
	elseif not inBattle and enemySpawn then
		Feedback.sight(nil, false, false)
		bindEnemy(nil)
	end
	if not hasTeam then
		return
	end
	local leader = state.Active
	if not leader then
		for _, member in state.Team do
			if member.Hp > 0 then leader = member.Id break end
		end
	end
	for i, card in cards do
		local member = state.Team[i]
		card.Frame.Visible = member ~= nil
		if member then
			setPortrait(card, member.Species, member.Element, require(script.Parent.EvolutionController).held(member.Id) or member.Stage)
			local frac = math.clamp(member.Hp / math.max(member.MaxHp, 1), 0, 1)
			local isActive = member.Id == leader
			card.Name.Text = VariantFx.name(member.Species, member.Element)
			card.Name.TextColor3 = if member.Element then VariantFx.color(member.Element):Lerp(Color3.new(1, 1, 1), 0.35) else Theme.Text
			-- Elemento e vantagem contra o selvagem da luta (Config/Elements).
			local element = member.Element or (Config.Species.ById[member.Species] and Config.Species.ById[member.Species].Element)
			ElementBadge.set(card.Element, element)
			ClassBadge.set(card.Class, member.Species)
			card.Class.Visible = card.Class.Visible and card.Name.Visible -- compacta: sem brasão
			local enemy = if inBattle and state and state.SpawnId then WorldFx.wildModel(state.SpawnId) else nil
			local relation = if enemy then Config.Elements.relation(element, enemy:GetAttribute("Element") :: string?) else nil
			if relation ~= card.Edge:GetAttribute("Relation") then
				card.Edge:SetAttribute("Relation", relation)
				ElementBadge.setArrow(card.Edge, relation)
				if relation == "Strong" or relation == "Weak" then
					Build.pop(card.Edge, 0.3)
				end
			end
			card.HpText.Text = `{member.Hp}/{member.MaxHp}`
			card.Fill.Size = UDim2.fromScale(frac, 1)
			local a = hpColors(frac)
			;(card.Fill :: any).ImageColor3 = a
			-- Moldura: ativo em verde-água, caído apagado, resto no azul da arte.
			card.Skin.ImageColor3 = if member.Hp <= 0 then Color3.fromRGB(120, 122, 136)
				elseif isActive then Color3.fromRGB(150, 255, 215)
				else Color3.new(1, 1, 1)
			card.Skin.ImageTransparency = if member.Hp <= 0 then 0.3 else 0
			card.Viewport.ImageTransparency = if member.Hp <= 0 then 0.6 else 0
			card.Leader.Text = Locale.t(if inBattle then "hud.active" else "battle.leader")
			card.Leader.Visible = isActive and member.Hp > 0
			if isActive and not card.WasActive then
				Build.pop(card.Frame, 0.18)
				Build.flash(card.Frame, Theme.Gold, 0.3)
			end
			card.WasActive = isActive
			if card.LastHp and member.Hp < card.LastHp - 0.5 and isActive then
				Build.shake(card.Frame, 6)
				Build.flash(card.Frame, Theme.Bad, 0.3)
			end
			card.LastHp = member.Hp
			local n = member.Stars or 1
			local text = tostring(n)
			if card.Stars.Text ~= text then
				local grew = card.Stars:GetAttribute("N") ~= nil and n > (card.Stars:GetAttribute("N") :: number) and card.LastId == member.Id
				card.Stars.Text = text
				card.Stars:SetAttribute("N", n)
				card.Stars.TextColor3 = if n >= Config.Stars.Max then Color3.fromRGB(255, 240, 160) else Color3.fromRGB(255, 214, 90)
				if grew then
					Build.pop(card.Stars.Parent :: Frame, 0.6)
					Build.flash(card.Frame, Theme.Gold, 0.4)
				end
			end
			levelCard(card, member)
		end
	end
	-- PWR do Time: conta subindo/descendo até o valor novo, com pop e cor (verde subiu, vermelho caiu).
	local total = 0
	for _, member in state.Team do
		total += member.Pwr or 0
	end
	if teamPwr.Shown ~= total then
		local before = teamPwr.Shown
		teamPwr.Shown = total
		if teamPwr.Tween then teamPwr.Tween:Cancel() end
		if before == nil then
			teamPwr.Value.Text = Format.number(total)
		else
			local counter = Instance.new("NumberValue")
			counter.Value = before
			counter.Changed:Connect(function(v) teamPwr.Value.Text = Format.number(math.round(v)) end)
			teamPwr.Tween = TweenService:Create(counter, TweenInfo.new(0.7, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Value = total })
			teamPwr.Tween.Completed:Once(function() counter:Destroy() end)
			teamPwr.Tween:Play()
			local up = total > before
			teamPwr.Value.TextColor3 = if up then Theme.Good else Theme.Bad
			TweenService:Create(teamPwr.Value, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { TextColor3 = Color3.fromRGB(255, 196, 140) }):Play()
			Build.pop(teamPwr.Frame, if up then 0.35 else 0.2)
			if up then Build.flash(teamPwr.Frame, Theme.Gold, 0.35) end
		end
	end
	local rec = activeRecord()
	if rec then deck.Title.Text = Locale.t("hud.powers", {name=VariantFx.name(rec.Species, rec.Element)}) end
	local skills = if rec then Config.Skills.forSpecies(rec.Species) else {}
	for slot = 1, Config.Skills.SlotCount do
		local b = buttons[`Skill{slot}`]
		local id = skills[slot]
		if id then Glyph.set(b.Icon,id) end
		b.Name.Text = if id then Locale.t(`skill.{id}`) else ""
	end
	-- Despertar Rúnico do Runan ativo (docs/DESPERTAR.md).
	local awaken = buttons.Skill4
	local awakenId = if rec then Config.Skills.AwakeningBySpecies[rec.Species] else nil
	awaken.Root.Visible = inBattle and awakenId ~= nil
	awakenContext.Enabled = inputContext.Enabled and awakenId ~= nil
	if awakenId and awaken.Root:GetAttribute("Skill") ~= awakenId then
		awaken.Root:SetAttribute("Skill", awakenId)
		Glyph.set(awaken.Icon, awakenId)
	end
	awaken.Name.Text = if awakenId then Locale.t(`skill.{awakenId}`) else ""
end

-- Medidor de Energia Rúnica no medalhão do Despertar: o anel dourado enche no sentido horário, a % fica
-- pequena em cima (não tapa o ícone) e as fagulhas correm na ponta do anel. Vazio: ícone apagado.
-- A 100%: pop, flash, som, brilho pulsando atrás. Atordoado: bloqueado (relógio escuro por cima).
local motes: {Frame} = {}
local function tickAwaken(t: number)
	local b = buttons.Skill4
	if not b.Root.Visible then
		b.Ready = false
		return
	end
	local max = Config.Combat.Awakening.Max
	local energy = if state.Energy and state.Active then state.Energy[state.Active] or 0 else 0
	local fill = math.clamp(energy / max, 0, 1)
	local full = energy >= max
	local ready = full and not state.Stunned
	if b.Energy then b.Energy.Set(fill) end
	b.Shade.Visible = state.Stunned == true
	if b.Radial then b.Radial.Set(if state.Stunned then 1 else 0) end
	if b.Percent then b.Percent.Text = if full then "" else `{math.floor(fill * 100)}%` end
	b.Timer.Text = ""
	-- Fagulhas na ponta do anel (raio 0,6 do medalhão, igual ao anel).
	for i, mote in motes do
		mote.Visible = fill > 0 and not full and not state.Stunned
		if mote.Visible then
			local a = (t * 1.6 + i * .2) % 1
			local angle = (fill - .025 * i) * math.pi * 2
			local r = .6 + .05 * a
			mote.Position = UDim2.fromScale(.5 + r * math.sin(angle), .5 - r * math.cos(angle))
			mote.BackgroundTransparency = .15 + .8 * a
		end
	end
	-- Ícone apagado até encher; cheio, aceso.
	local art = b.Icon:FindFirstChildWhichIsA("ImageLabel")
	if art then art.ImageColor3 = if full then Color3.new(1, 1, 1) else Color3.new(.45, .45, .5) end
	if ready and not b.Ready then
		Build.pop(b.Root, 0.3)
		Build.flash(b.Icon.Parent :: Frame, Theme.Gold, 0.45)
		Audio.play("Sparkle", { pitch = 1.25, volume = 0.6 })
	end
	b.Ready = ready
	b.Icon.Visible = true
	if b.Glow then b.Glow.ImageTransparency = if ready then .35 + .25 * math.sin(t * 5) else 1 end
	b.Ring.Color = b.Accent
	b.Ring.Transparency = if ready then 0 else .55
	b.Ring.Thickness = if ready then 2.4 + math.sin(t * 6) * 0.8 else 1.5
end

local function tickButton(b: ActionButton, untilT: number, total: number)
	local remaining = math.max(0, untilT - serverNow())
	local blocked = state.Stunned and b ~= buttons.Spell and b ~= buttons.Dodge
	local ready = remaining <= 0 and not blocked
	local frac = if blocked then 1 else math.clamp(remaining / math.max(total, 0.01), 0, 1)
	b.Shade.Visible = frac > 0
	if b.Radial then b.Radial.Set(frac) end -- medalhão do Runan: relógio
	local g = if b.Radial then nil else b.Shade:FindFirstChildOfClass("UIGradient")
	if g and frac > 0 and math.abs(b.LastFraction - frac) >= .01 then
		b.LastFraction = frac
		local f = math.clamp(frac, 0.001, 0.998)
		g.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(f, 0),
			NumberSequenceKeypoint.new(math.min(f + 0.001, 1), 1),
			NumberSequenceKeypoint.new(1, 1),
		})
	end
	b.Timer.Text = if remaining > 0 then (if remaining < 1 then string.format("%.1f", remaining) else tostring(math.ceil(remaining))) else ""
	if ready and not b.Ready then
		Build.pop(b.Root, 0.08)
		if b ~= buttons.Spell then Audio.play("UiHover", { pitch = 1.3, volume = 0.28 }) end
	end
	if b.Radial then
		-- Medalhão: o ícone fica sempre à vista (o relógio escurece por cima); pronto = brilho rápido atrás.
		if ready and not b.Ready and b.Glow then
			local glow = b.Glow
			glow.ImageTransparency = .2
			TweenService:Create(glow, TweenInfo.new(.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { ImageTransparency = 1 }):Play()
		end
		b.Ready = ready
		b.Ring.Transparency = if ready then .15 else .7
		b.Ring.Thickness = if ready then 2 else 1.5
		return
	end
	b.Ready = ready
	b.Ring.Transparency = if ready then .28 else .84
	b.Ring.Thickness = if ready then 1.5 else 1
	b.Icon.Visible = ready
end

-- Efeitos de equipe ativos (Config/Classes): triângulos com o tempo que falta, acima das cartas.
-- Lê Tm<Efeito> do jogador (o servidor escreve). Entra com pop, pisca nos 2 s finais e sai encolhendo.
-- Depois dos efeitos de equipe, os que a artimanha do selvagem pôs no seu Runan (Fd<Efeito>, Config/WildTricks):
-- mesmo formato, com fundo vermelho de alerta e um tranco ao chegar.
local buffRow: Frame = nil :: any
local buffIcons: { [string]: { Frame: Frame, Scale: UIScale, Time: TextLabel, Exit: boolean } } = {}
local BUFF_ROWS: { { Key: string, Attr: string, Icon: string, Debuff: boolean } } = {}
for _, effect in Config.Classes.TeamOrder do
	table.insert(BUFF_ROWS, { Key = effect, Attr = "Tm" .. effect, Icon = "Fx_" .. effect, Debuff = false })
end
for _, effect in Config.WildTricks.FoeOrder do
	table.insert(BUFF_ROWS, { Key = "Foe" .. effect, Attr = "Fd" .. effect, Icon = Config.WildTricks.FoeIcon[effect], Debuff = true })
end
local function tickBuffs(now: number)
	for i, row in BUFF_ROWS do
		local effect = row.Key
		local at = localPlayer:GetAttribute(row.Attr)
		local left = if type(at) == "number" then at - now else 0
		local item = buffIcons[effect]
		if left > 0 and (not item or item.Exit) then
			if item then item.Frame:Destroy() end
			local frame = Build.new("Frame", { Name = effect, Size = UDim2.fromOffset(30, 38), BackgroundTransparency = 1, LayoutOrder = i, Parent = buffRow })
			local scale = Build.new("UIScale", { Scale = 0.2, Parent = frame })
			if row.Debuff then
				local red = Config.WildTricks.FoeColor[string.sub(effect, 4)] or Theme.Bad
				-- Fora do layout (filho do quadro), para o tranco de chegada poder mexer na posição.
				local alert = Build.new("Frame", { Name = "Alert", Size = UDim2.fromOffset(30, 30), BackgroundColor3 = Color3.fromRGB(70, 14, 22),
					BackgroundTransparency = 0.15, Parent = frame }, { Build.corner(UDim.new(1, 0)), Build.stroke(red, 2, 0) })
				Art.icon(row.Icon, { Position = UDim2.fromOffset(3, 3), Size = UDim2.fromOffset(24, 24), ZIndex = 2, Parent = alert })
				task.delay(0.3, function() Build.shake(alert, 5) end)
			else
				Art.icon(row.Icon, { Size = UDim2.fromOffset(30, 30), Parent = frame })
			end
			local time = Build.text({ Name = "Time", Position = UDim2.fromOffset(0, 27), Size = UDim2.fromOffset(30, 12), Text = "",
				MaxTextSize = 12, TextStrokeTransparency = 0.2, Parent = frame })
			TweenService:Create(scale, TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
			item = { Frame = frame, Scale = scale, Time = time, Exit = false }
			buffIcons[effect] = item
		end
		if item and left > 0 then
			item.Time.Text = string.format("%ds", math.ceil(left))
			-- Últimos 2 s: pisca para avisar que vai acabar.
			item.Frame.Visible = left > 2 or math.sin(os.clock() * 14) > -0.4
		elseif item and not item.Exit then
			item.Exit = true
			item.Frame.Visible = true
			local frame = item.Frame
			local out = TweenService:Create(item.Scale, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 0 })
			out.Completed:Once(function()
				if buffIcons[effect] and buffIcons[effect].Frame == frame then buffIcons[effect] = nil end
				frame:Destroy()
			end)
			out:Play()
		end
	end
end

local function tick()
	-- Retratos balançam de leve.
	if not gui.Enabled or not root.Visible then return end
	local t = os.clock()
	local now = serverNow()
	if not state then return end
	tickBuffs(now)
	Specials.tick(state,now,tickButton)
	showCharge()
	-- Executar fica no meio da tela, junto de Domar (PromptController); o botão do canto some.
	buttons.Spell.Root.Visible=false
	localPlayer:SetAttribute("StunEnds", if state.Stunned then state.Recover else nil)
	buttons.Spell.Name.Text=Locale.t("magic.finish")
	if Specials.busy() and t>=nextAim then
		nextAim=t+.1
		local dir=if beamButtonAim then aimDirection(false,true) else currentAim()
		if not dir or Dodge.isActive() or state.Stunned then
			Commands.special(-1,nil)
		else
			Commands.special(0,dir)
		end
	end
	local swap = if state and state.InBattle then state.Swap-now else 0
	local marked = state and state.Marked ~= nil and state.Marked == state.Active
		and state.Impact > now and state.Shield < state.Impact
	local canSave = false
	for i, card in cards do
		local down = card.LastHp and card.LastHp <= 0
		local ready = marked and not card.WasActive and not down and swap <= 0 and card.Frame.Visible
		if ready then canSave = true end
		card.Signal.Enabled = (marked and card.WasActive) or ready or false
		if card.Signal.Enabled then
			card.Signal.Color = if ready then Theme.Energy else Theme.Bad
			card.Signal.Thickness = 2.7 + math.sin(t * 17)
		end
		-- Energia Rúnica de cada Runan (anel do retrato; só na luta e com carga).
		local member = state.Team[i]
		local e = if state.InBattle and state.Energy and member then state.Energy[member.Id] or 0 else 0
		local ef = math.clamp(e / Config.Combat.Awakening.Max, 0, 1)
		card.EnergyRing.Visible = ef > 0 and card.Frame.Visible
		if card.EnergyRing.Visible then
			if math.abs(card.LastEnergy - ef) >= .005 then
				card.LastEnergy = ef
				local f = math.clamp(ef, 0.001, 0.998)
				local g = card.Energy:FindFirstChildOfClass("UIGradient") :: UIGradient
				g.Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0),
					NumberSequenceKeypoint.new(f, 0),
					NumberSequenceKeypoint.new(math.min(f + 0.001, 1), 1),
					NumberSequenceKeypoint.new(1, 1),
				})
			end
			card.Energy.Thickness = if ef >= 1 then 2.5 + math.sin(t * 6 + i) * 0.9 else 2.5
		else
			card.LastEnergy = -1
		end
		card.SwapTime.Visible = down == true or (swap > 0 and not card.WasActive)
		if card.SwapTime.Visible then card.SwapTime.Text = if down then "Zzz" else string.format("%.1f",swap) end
		if card.Model and card.Model.Parent then
			card.Model:PivotTo(CFrame.new(0, -(card.Height or 0) / 2 + math.abs(math.sin(t * 2.4 + i)) * 0.12, 0) * CFrame.Angles(0, math.sin(t * 0.8 + i) * 0.35, 0))
		end
	end
	if not state then return end
	local rec = activeRecord()
	local skills = if rec then Config.Skills.forSpecies(rec.Species) else {}
	for slot = 1, Config.Skills.SlotCount do
		local skill = skills[slot] and Config.Skills.ById[skills[slot]]
		tickButton(buttons[`Skill{slot}`], state[`Cd{slot}`] or 0, if skill then skill.Cooldown else 1)
	end
	tickAwaken(t)
	tickButton(buttons.Spell, state.Spell or 0, Config.Combat.Spell.Cooldown)
	tickButton(buttons.Dodge, Dodge.readyAt(), Dodge.cooldown())
	local dir: Vector3? = nil
	local screen: Vector2? = nil
	local hit = false
	-- A mira bonita aparece em luta, ao canalizar o Pulso e ao usar Cometa/Raio (janela de mira no ombro).
	if state.InBattle or channel or Specials.busy() or os.clock() < CameraController.aimUntil then dir, screen, hit = currentAim() end
	local c = channel
	local progress: number? = nil
	if c then
		local age = t - c.started
		progress = math.clamp(age / spell.ChargeTime, 0, 1)
		if not dir or not c.fx or Dodge.isActive() or localPlayer:GetAttribute("Cinema") or age >= spell.MaxHold
			or not c.fx.update(age, progress, dir, charged()) then
			finishSpell(false)
			progress = nil
		else
			spellButton(c.slot).Name.Text = Locale.t(if progress >= 1 then "battle.release" else "battle.channel")
		end
	elseif aimStarted then
		local held = heldSpecial
		if held and not held.beam then
			local age = t - aimStarted
			if not dir or Dodge.isActive() or localPlayer:GetAttribute("Cinema") or localPlayer:GetAttribute("TamerDown")
				or Specials.slot(held.slot) ~= held.id
				or (held.fx and not held.fx.update(age, math.clamp(age / AIM_RING_TIME, 0, 1), dir, false)) then
				endSpecialAim(false)
			end
		end
		if not heldSpecial and not Specials.busy() and os.clock() >= CameraController.aimUntil then
			aimStarted = nil
			Feedback.tint(nil)
		else
			progress = math.clamp((os.clock() - aimStarted) / AIM_RING_TIME, 0, 1)
		end
	end
	local gems = if pulseSlot() and not state.Stunned and not aimStarted then state.SpellCharge else nil
	Feedback.sight(screen, hit, aimStarted ~= nil or now >= state.Spell, gems, progress)
	if not state.InBattle then
		LeashRing.hide()
		lastLeashSecond = nil
		return
	end
	if charged() and pulseSlot() then
		local pulse=spellButton(pulseSlot())
		pulse.Ring.Transparency = 0.16
		pulse.Ring.Thickness = 2.2 + 0.45 * math.sin(t * 9)
	end
	local key, deadline, color = "", 0, Theme.Gold
	if state.Stunned then
		-- Com a escolha Domar/Executar no meio da tela, a dica some (não repete).
		key, deadline = if Prompts.canChoose() then "" else "battle.approach", state.Recover
	elseif state.Impact > now then
		local rootPart = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local outside = rootPart and state.ImpactCenter and
			((rootPart.Position - state.ImpactCenter) * Vector3.new(1,0,1)).Magnitude > state.ImpactRadius
		if outside and rootPart and state.Branches then
			for _,branch in state.Branches do
				if ((rootPart.Position-branch)*Vector3.new(1,0,1)).Magnitude <= state.ImpactRadius then outside = false end
			end
		end
		if state.Shield >= state.Impact then
			key, deadline, color = "battle.guard", state.Impact, Theme.Energy
		elseif marked and canSave and not outside then
			key, deadline, color = "battle.swapMove", state.Impact, Theme.Bad
		elseif marked and outside then
			key, deadline, color = if canSave then "battle.swapNow" else "battle.marked", state.Impact, Theme.Bad
		elseif outside then
			key, deadline, color = "battle.safe", state.Impact, Theme.Energy
		else
			key, deadline, color = if state.Heavy then "battle.heavy" else "battle.move", state.Impact, Theme.Bad
		end
	elseif (state.Casting or 0) > now then
		key, deadline, color = "battle.casting", state.Casting, Theme.Gold
	elseif state.Shield > now then
		key, deadline, color = "battle.guard", state.Shield, Theme.Energy
	end
	timer.Visible = state.Impact > now
	if timer.Visible then
		local duration = state.Windup or (if state.Heavy then Config.Combat.HeavyWindup else Config.Combat.SlamWindup)
		timer.Size = UDim2.new(0.9 * math.clamp((deadline - now) / duration, 0, 1), 0, 0, 3)
		timer.BackgroundColor3 = color
	end
	cue.Visible = key ~= ""
	if cue.Visible then
		local message = Locale.t(key)
		if bossFight and state.Stunned and Prompts.canChoose() then message = Locale.t("boss.stun") end
		if state.BossMove and state.Impact > now then message = Locale.t("boss."..state.BossMove).." • "..message end
		cue.Text = string.format("%s   %.1fs", message, math.max(0, deadline - now))
		cue.TextColor3 = color
	end
	-- Afastamento (pedido do dono, 19/12/2026): aviso perto do limite, círculo no chão e contagem
	-- fora dele. O servidor só encerra depois de Config.Combat.LeashGrace segundos fora.
	local leashAt = state.LeashAt or 0
	local radius = state.LeashRadius or 0
	local wildModel = if state.SpawnId then WorldFx.wildModel(state.SpawnId) else nil
	local character = localPlayer.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local far = 0
	if wildModel and hrp and radius > 0 then
		local center = wildModel:GetPivot().Position
		far = (hrp.Position - center).Magnitude / radius
		LeashRing.update(center, radius, far, leashAt > now)
	else
		LeashRing.hide()
	end
	if leashAt > now then
		local left = leashAt - now
		cue.Visible = true
		cue.Text = string.format("%s   %.1fs", Locale.t("battle.leash"), left)
		cue.TextColor3 = Theme.Bad
		local second = math.ceil(left)
		if second ~= lastLeashSecond then
			lastLeashSecond = second
			Build.pop(cue, 0.18)
			Audio.play("Notify", { volume = 0.55, pitch = 0.55 + 0.08 * (3 - second) })
		end
	else
		lastLeashSecond = nil
		if far >= Config.Combat.LeashWarn and not state.Stunned then
			cue.Visible = true
			cue.Text = Locale.t("battle.far")
			cue.TextColor3 = Theme.Gold
		end
	end
	if not cue.Visible and not state.Stunned and pulseSlot() and now >= state.Spell then
		cue.Visible = true
		cue.Text = Locale.t(if not progress then "battle.hold" elseif progress >= 1 then "battle.release" else "battle.channel")
		cue.TextColor3 = if progress and progress >= 1 then Theme.Gold else buttons.Spell.Accent
	end
	local left = math.max(0, (state.Deadline or 0) - now)
	-- Boneco de treino: sem relógio (a luta só acaba ao sair ou encerrar).
	local training = string.sub(tostring(state.SpawnId), 1, 6) == "Dummy_"
	enemyClock.Visible = not training
	enemyTimer.Visible = not training
	enemyClock.Text = string.format("%ds", math.ceil(left))
	enemyClock.TextColor3 = if left < 10 then Theme.Bad else Theme.Text
	enemyTimer.Size = UDim2.fromScale(math.clamp(left / (if bossFight then Config.Runebark.Timeout else Config.Combat.BattleTimeout), 0, 1), 1)
	enemyTimer.BackgroundColor3 = if left < 10 then Theme.Bad else Theme.Gold
	EnemyPlate.tick(left, if bossFight then Config.Runebark.Timeout else Config.Combat.BattleTimeout, training)
end

function BattleController.state(): any
	return state
end

function BattleController.Init()
	Feedback.init(spell.ChargeHits)
	gui = Build.new("ScreenGui", { Name = "Battle", ResetOnSpawn = false, IgnoreGuiInset = false, DisplayOrder = 8, Parent = localPlayer:WaitForChild("PlayerGui") })
	gui:GetPropertyChangedSignal("Enabled"):Connect(function()
		EnemyPlate.setEnabled(gui.Enabled)
	end)
	root = Build.new("Frame", {
		Name="Root", Size=UDim2.fromScale(1,1), BackgroundTransparency=1, Visible=false, Parent=gui,
	})
	local squad = Build.new("Frame", {Name="Squad",BackgroundTransparency=1,Parent=root})
	local health = Build.new("Frame", {Name="Health",BackgroundTransparency=1,Parent=squad})
	Tamer.mountHealth(health)
	teamFrame = Build.new("Frame", {
		Name="Team", BackgroundTransparency=1, Parent=squad,
	}, { Build.list(Enum.FillDirection.Vertical, 12, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Bottom) })
	for i = 1, Config.Combat.TeamSize do cards[i] = makeCard(i) end
	do
		local pill = Build.new("Frame", {
			Name = "TeamPwr", Size = UDim2.fromOffset(176, 26), BackgroundColor3 = Theme.BgDark, BackgroundTransparency = 0.18, Parent = squad,
		}, { Build.corner(UDim.new(1, 0)), Build.stroke(Color3.fromRGB(255, 170, 120), 1.6, 0.25),
			Build.gradient(Color3.fromRGB(70, 44, 40), Theme.BgDark) })
		Build.text({ Name = "Label", Position = UDim2.fromOffset(28, 3), Size = UDim2.new(0.55, -24, 1, -6), TextXAlignment = Enum.TextXAlignment.Left,
			Text = Locale.t("hud.teamPwr"), TextColor3 = Theme.TextDim, MaxTextSize = 14, Parent = pill })
		Art.icon("Power", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, -6, 0.5, 0), Size = UDim2.fromOffset(30, 30), ZIndex = 3, Parent = pill })
		local value = Build.text({ Name = "Value", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 2), Size = UDim2.new(0.45, 0, 1, -4),
			TextXAlignment = Enum.TextXAlignment.Right, Text = "0", TextColor3 = Color3.fromRGB(255, 196, 140), MaxTextSize = 18, Parent = pill })
		teamPwr = { Frame = pill, Value = value }
		buffRow = Build.new("Frame", { Name = "TeamBuffs", Size = UDim2.fromOffset(200, 38), BackgroundTransparency = 1, Parent = squad },
			{ Build.list(Enum.FillDirection.Horizontal, 4, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center) })
		Locale.Changed:Connect(function()
			(pill:FindFirstChild("Label") :: TextLabel).Text = Locale.t("hud.teamPwr")
		end)
	end
	deck = Deck.create(root, function(slot, input)
		useSkill(slot)
		-- Botão na tela: o raio corta quando o dedo/clique solta.
		if input and heldBeam == slot then
			local conn: RBXScriptConnection
			conn = input:GetPropertyChangedSignal("UserInputState"):Connect(function()
				if input.UserInputState == Enum.UserInputState.End or input.UserInputState == Enum.UserInputState.Cancel then
					conn:Disconnect()
					releaseSkill(slot)
				end
			end)
		end
	end, function(slot,input) beginSpell(slot,input, true) end, Dodge.dodge)
	buttons = deck.Buttons
	for i=1,5 do
		motes[i] = Build.new("Frame",{Name="Spark",Rotation=45,BorderSizePixel=0,
			BackgroundColor3=Theme.Gold,Size=UDim2.fromOffset(3+i%2,3+i%2),
			AnchorPoint=Vector2.new(.5,.5),Visible=false,ZIndex=buttons.Skill4.Timer.ZIndex+1,Parent=buttons.Skill4.Icon.Parent})
	end
	Specials.mount(buttons)
	enemyBar = Build.new("Frame", {
		Name = "Enemy",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 12),
		Size = UDim2.fromOffset(408, 76),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = gui,
	})
	cueAnchor = Build.new("Frame", {
		Name = "CueAnchor", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 12),
		Size = UDim2.fromOffset(408, 76), BackgroundTransparency = 1, Visible = false, Parent = gui,
	})
	-- Moldura do painel (arte do lote 1): avermelhada no selvagem, dourada no chefe.
	Art.frame("Panel", { Name = "Skin", ZIndex = 0, ImageColor3 = ENEMY_TINT, Parent = enemyBar }, 0.17)
	cue = Build.text({
		Name = "CombatCue", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 1, 6),
		Size = UDim2.fromOffset(290, 28), BackgroundColor3 = Color3.fromRGB(21, 14, 36),
		BackgroundTransparency = 0.08, Text = "", MaxTextSize = 18, Visible = false, Parent = cueAnchor,
	})
	Build.corner(UDim.new(1, 0)).Parent = cue
	timer = Build.new("Frame", {
		Name="ImpactTimer", AnchorPoint=Vector2.new(.5,1), Position=UDim2.fromScale(.5,1),
		BorderSizePixel=0, Visible=false, Parent=cue,
	}, { Build.corner(UDim.new(1,0)) })
	enemyElement = ElementBadge.new(enemyBar, 24, { Position = UDim2.fromOffset(14, 9), ZIndex = 4 })
	enemyName = Build.text({ Name = "EnemyName", Position = UDim2.fromOffset(43, 9), Size = UDim2.new(1, -205, 0, 24), TextXAlignment = Enum.TextXAlignment.Left, Text = "", MaxTextSize = 20, Parent = enemyBar })
	enemyHp = Build.text({
		Name = "Hp",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -72, 0, 11),
		Size = UDim2.fromOffset(110, 20),
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "",
		TextColor3 = Theme.TextDim,
		MaxTextSize = 15,
		Parent = enemyBar,
	})
	enemyClock = Build.text({
		Name="Clock", Position=UDim2.new(1,-60,0,10), Size=UDim2.fromOffset(44,21),
		BackgroundTransparency=0, BackgroundColor3=Theme.BgDark, MaxTextSize=15, Text="", Parent=enemyBar,
	})
	Build.corner(UDim.new(0,6)).Parent=enemyClock
	local barArt = Build.new("Frame", { Name = "Back", Position = UDim2.fromOffset(12, 35), Size = UDim2.new(1, -24, 0, 22), BackgroundTransparency = 1, Parent = enemyBar })
	Art.frame("BarFrame", { ZIndex = 1, Parent = barArt }, 0.22)
	local back = Build.new("Frame", { Name = "Inner", Position = UDim2.fromOffset(6, 5), Size = UDim2.new(1, -12, 1, -10), BackgroundColor3 = Color3.fromRGB(14, 10, 20), ZIndex = 2, Parent = barArt }, { Build.corner(UDim.new(1, 0)) })
	-- ZIndex explícito: esta tela é Global, e o miolo escuro (2) cobriria o preenchimento.
	enemyGhost = Build.new("Frame", { Name = "Ghost", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(255, 240, 220), BackgroundTransparency = 0.25, ZIndex = 3, Parent = back }, { Build.corner(UDim.new(1, 0)) })
	enemyFill = Build.new("Frame", { Name = "Fill", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), ZIndex = 4, Parent = back }, {
		Build.corner(UDim.new(1, 0)),
		Build.gradient(Color3.fromRGB(255, 120, 110), Color3.fromRGB(190, 40, 60)),
	})
	Build.new("Frame", {
		Name = "StunMark",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(Config.Combat.stunThreshold(nil), 0.5),
		Size = UDim2.new(0, 3, 1, 8),
		BackgroundColor3 = Theme.Gold,
		ZIndex = 5,
		Parent = back,
	})
	regalia = Build.new("Frame", {Name="Heartwood",Size=UDim2.fromScale(1,1),BackgroundTransparency=1,Visible=false,Parent=back,ZIndex=5})
	for i=1,9 do
		local mid = i==5
		Build.new("Frame",{
			Name=if mid then "Fury" else "Segment",AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(i/10,.5),
			Size=if mid then UDim2.fromOffset(10,10) else UDim2.fromOffset(2,14),Rotation=if mid then 45 else 0,
			BackgroundColor3=if mid then Theme.Gold else Color3.fromRGB(18,36,26),
			BackgroundTransparency=if mid then 0 else .36,BorderSizePixel=0,ZIndex=6,Parent=regalia,
		},if mid then {Build.stroke(Color3.fromRGB(79,47,20),2)} else {})
	end
	for _,side in {-1,1} do
		local x=(side+1)/2
		for j=-1,1 do
			Build.new("Frame",{
				Name="Leaf",AnchorPoint=Vector2.new(.5,.5),Position=UDim2.new(x,side*11,.5,j*11),
				Rotation=side*j*38,Size=UDim2.fromOffset(if j==0 then 21 else 17,7),
				BackgroundColor3=Color3.fromRGB(95,174,81),BorderSizePixel=0,ZIndex=6,Parent=regalia,
			},{Build.corner(UDim.new(1,0)),Build.stroke(Theme.Gold,1.4)})
		end
		Build.new("Frame",{Name="Amber",AnchorPoint=Vector2.new(.5,.5),Position=UDim2.new(x,side*5,.5,0),
			Size=UDim2.fromOffset(13,13),Rotation=45,BackgroundColor3=Theme.Gold,ZIndex=7,Parent=regalia,
		},{Build.stroke(Color3.fromRGB(79,47,20),2),Build.gradient(Color3.new(1,1,1),Color3.fromRGB(255,101,30))})
	end
	local tb = Build.new("Frame", { Name = "Timer", Position = UDim2.new(0, 20, 1, -15), Size = UDim2.new(1, -40, 0, 4), BackgroundColor3 = Color3.fromRGB(14, 10, 20), Parent = enemyBar }, { Build.corner(UDim.new(1, 0)) })
	enemyTimer = Build.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Theme.Gold, Parent = tb }, { Build.corner(UDim.new(1, 0)) })

	local teamScale = Build.new("UIScale", { Name = "Fit", Parent = squad })
	local enemyScale = Build.new("UIScale", { Name = "Fit", Parent = enemyBar })
	local cueScale = Build.new("UIScale", { Name = "Fit", Parent = cueAnchor })
	local layout = teamFrame:FindFirstChildOfClass("UIListLayout") :: UIListLayout
	fit = function()
		local size = gui.AbsoluteSize
		local input = UserInputService.PreferredInput
		local touch = input == Enum.PreferredInput.Touch
		local narrow = size.X < 540
		local small = size.X < 840 or size.Y < 510 or touch
		Deck.fit(deck, size, input)
		if state then showCharge() end
		teamScale.Scale = if small then (if size.Y<390 then .78 else .91) else math.clamp(size.Y/790,.86,1.05)
		local split = narrow and shownBattle and string.sub(tostring(state.SpawnId),1,6) == "Dummy_"
		if split then teamScale.Scale = HudLayout.trainingScale(size) end
		enemyScale.Scale = math.clamp(math.min((size.X-32)/408, size.Y/570), .74, 1.06)
		local squadEdge = 24+200*teamScale.Scale
		local beside = size.X >= 2*squadEdge+408*enemyScale.Scale
		local shift = if small and not beside and not narrow then
			math.max(0,squadEdge+204*enemyScale.Scale-size.X/2) else 0
		enemyBar.Position = UDim2.new(.5,shift,0,6)
		-- Sem a barra do chefe, o aviso sobe para o topo (a âncora fica acima da tela).
		cueScale.Scale = enemyScale.Scale
		cueAnchor.Position = if bossFight then enemyBar.Position else UDim2.new(.5,shift,0,6-76*enemyScale.Scale)
		layout.FillDirection = if small then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical
		layout.Padding = UDim.new(0, if small then 7 else 13)
		layout.HorizontalAlignment = if small and narrow then Enum.HorizontalAlignment.Center else Enum.HorizontalAlignment.Left
		local width = if small then 200 else 176
		local rows = math.max(0,teamCount)
		local height = if small then 65 else math.max(0,rows*77-13)
		local gap = if small then 6 else 16
		squad.Size = UDim2.fromOffset(width,height+gap+46)
		local centered = narrow and not split
		squad.AnchorPoint = if small then Vector2.new(if centered then .5 else 0,0) else Vector2.new(0,1)
		local _,_,topEnd = HudLayout.top(size)
		local top = if shownBattle then (if narrow then 14+(if bossFight then 110 else 44)*enemyScale.Scale else 10) else topEnd+9
		squad.Position = if small then UDim2.new(if centered then .5 else 0,if centered then 0 else 12,0,top)
			else UDim2.new(0,20,1,-20)
		health.Size = UDim2.fromOffset(width,46)
		health.Position = UDim2.fromOffset(0,if small then height+gap else 0)
		teamFrame.Size = UDim2.fromOffset(width,height)
		teamFrame.Position = UDim2.fromOffset(0,if small then 0 else 46+gap)
		-- PWR do Time: acima da vida (desktop) ou embaixo de tudo (celular/janela pequena).
		teamPwr.Frame.Visible = teamCount > 0
		teamPwr.Frame.Size = UDim2.fromOffset(if small then math.min(width, 200) else 176, if small then 22 else 26)
		teamPwr.Frame.Position = if small then UDim2.fromOffset(0, height+gap+50) else UDim2.fromOffset(0, -32)
		-- Efeitos de equipe: acima do PWR (desktop) ou embaixo dele (compacto).
		buffRow.Position = if small then UDim2.fromOffset(0, height+gap+76) else UDim2.fromOffset(0, -74)
		for i, card in cards do
			local frame = card.Frame
			frame.Size = if small then UDim2.fromOffset(62,65) else UDim2.fromOffset(176,64)
			local portrait = card.Viewport.Parent :: Frame
			portrait.Size = if small then UDim2.fromOffset(44,44) else UDim2.fromOffset(50,50)
			portrait.Position = if small then UDim2.fromOffset(9,5) else UDim2.fromOffset(7,7)
			local hp = frame:FindFirstChild("HpBack") :: Frame
			hp.Position = if small then UDim2.fromOffset(6,49) else UDim2.fromOffset(60,25)
			hp.Size = if small then UDim2.fromOffset(50,11) else UDim2.new(1,-72,0,13)
			card.Level.Visible = not small
			-- Estrelas: canto da carta (desktop) ou embaixo do retrato (compacto).
			local chip = card.Stars.Parent :: Frame
			chip.AnchorPoint = if small then Vector2.new(0, 0) else Vector2.new(1, 0)
			chip.Position = if small then UDim2.fromOffset(6, 10) else UDim2.new(1, -11, 0, 6)
			chip.Size = if small then UDim2.fromOffset(28, 13) else UDim2.fromOffset(34, 16)
			local xpBack = frame:FindFirstChild("XpBack") :: Frame
			xpBack.Visible = not small
			card.Name.Visible = not small
			card.Class.Visible = not small and card.Class:GetAttribute("Class") ~= nil
			card.HpText.Visible = not small
			card.XpText.Visible = not small
			card.Leader.Position = UDim2.new(if small then .5 else .22,0,0,0)
			local key = frame:FindFirstChild("KeyChip") :: Frame
			key.Visible = not touch
			local label = key:FindFirstChildOfClass("TextLabel") :: TextLabel
			label.Text = if input == Enum.PreferredInput.Gamepad then ({"←","↑","→"})[i] else tostring(i)
		end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(fit)
	-- Boneco de treino: trocar o elemento muda as setas ▲▼ das cartas na hora.
	localPlayer:GetAttributeChangedSignal("DummyElement"):Connect(function()
		task.defer(function()
			if state then
				render()
			end
		end)
	end)
	Locale.Changed:Connect(function()
		fit()
		if state then
			if state.InBattle then bindEnemy(state.SpawnId) end
			render()
		end
	end)
	fit()

	local inputs = ReplicatedStorage:FindFirstChild("Inputs") or Build.new("Folder", { Name = "Inputs", Parent = ReplicatedStorage })
	inputContext = Build.new("InputContext", { Name = "BattleContext", Priority = 1500, Enabled = false, Parent = inputs })
	teamContext = Build.new("InputContext", { Name = "TeamContext", Priority = 1450, Enabled = false, Parent = inputs })
	local function action(name: string, keys: { Enum.KeyCode }, fn: () -> (), context: InputContext?)
		local a = Build.new("InputAction", { Name = name, Parent = context or inputContext })
		for i, key in keys do
			Build.new("InputBinding", { Name = `Bind{i}`, KeyCode = key, Parent = a })
		end
		a.Pressed:Connect(fn)
		return a
	end
	-- Q / R / F e X / RB / Y (PROVISÓRIO, docs/PODERES.md). E fica para interagir.
	-- Raio: segurar canaliza, soltar corta.
	for slot, keys in { { Enum.KeyCode.Q, Enum.KeyCode.ButtonX }, { Enum.KeyCode.R, Enum.KeyCode.ButtonR1 }, { Enum.KeyCode.F, Enum.KeyCode.ButtonY } } do
		local a = action(`Skill{slot}`, keys, function()
			useSkill(slot)
		end)
		a.Released:Connect(function()
			releaseSkill(slot)
		end)
	end
	-- Despertar Rúnico (A3): T / ↓ do controle. Contexto próprio que segura a tecla na luta
	-- (no controle o ↓ também monta; em luta ele é só do Despertar).
	awakenContext = Build.new("InputContext", { Name = "AwakenContext", Priority = 1500, Sink = true, Enabled = false, Parent = inputs })
	action("Awaken", { Enum.KeyCode.T, Enum.KeyCode.DPadDown }, function()
		useSkill(Config.Skills.AwakeningSlot)
	end, awakenContext)
	for i,key in {Enum.KeyCode.ButtonR2,Enum.KeyCode.ButtonL2} do
		local trigger=action("Spell"..i,{key},function() beginSpell(i,nil,true) end,teamContext)
		trigger.Released:Connect(function()
			if channel and channel.slot==i and not channel.input then finishSpell(true) end
			local held=heldSpecial
			if held and held.beam and held.slot==i and not held.input then releaseBeamSpell() end
		end)
	end
	local finish=action("Finish",{Enum.KeyCode.F,Enum.KeyCode.ButtonY},function()
		if state and state.Stunned then beginSpell(0,nil,UserInputService.PreferredInput==Enum.PreferredInput.Gamepad) end
	end,teamContext)
	finish.Released:Connect(function()
		if channel and channel.slot==0 and not channel.input then finishSpell(true) end
	end)
	-- Esquiva no controle (B), só em luta. O Ctrl do teclado vale sempre e fica no DodgeController.
	action("Dodge", { Enum.KeyCode.ButtonB }, function()
		if state and state.InBattle then Dodge.dodge() end
	end, teamContext)
	action("Swap1", { Enum.KeyCode.One, Enum.KeyCode.DPadLeft }, function()
		swapTo(1)
	end, teamContext)
	action("Swap2", { Enum.KeyCode.Two, Enum.KeyCode.DPadUp }, function()
		swapTo(2)
	end, teamContext)
	action("Swap3", { Enum.KeyCode.Three, Enum.KeyCode.DPadRight }, function()
		swapTo(3)
	end, teamContext)
	local pendingRight:InputObject?=nil
	local drag=0
	UserInputService.InputBegan:Connect(function(input,processed)
		if input.KeyCode==Enum.KeyCode.Tab then finishSpell(false) end
		if processed or not gui.Enabled or UserInputService:GetFocusedTextBox() then return end
		if input.UserInputType==Enum.UserInputType.MouseButton1 then
			beginSpell(1,input,false)
		elseif input.UserInputType==Enum.UserInputType.MouseButton2 then
			if UserInputService.MouseBehavior==Enum.MouseBehavior.LockCenter then
				beginSpell(2,input,false)
			else
				pendingRight=input
				drag=0
				if Specials.slot(2)=="Pulse" or beamSpell(2) then beginSpell(2,input,false) end
			end
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if pendingRight and input.UserInputType==Enum.UserInputType.MouseMovement then
			drag+=input.Delta.Magnitude
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		local release=input.UserInputState~=Enum.UserInputState.Cancel
		if input.UserInputType==Enum.UserInputType.MouseButton2 and pendingRight then
			pendingRight=nil
			if channel and channel.slot==2 then
				if drag>=7 then finishSpell(false) end
			elseif release and drag<7 and not beamSpell(2) then beginSpell(2,input,false) end
		end
		local held=channel and channel.input
		if held and (held==input or (held.UserInputType~=Enum.UserInputType.Touch and held.UserInputType==input.UserInputType)) then
			finishSpell(release)
		end
		local aimed=heldSpecial
		local aimedInput=aimed and aimed.input
		if aimed and aimedInput and (aimedInput==input or (aimedInput.UserInputType~=Enum.UserInputType.Touch and aimedInput.UserInputType==input.UserInputType)) then
			if aimed.beam then
				releaseBeamSpell()
			else
				endSpecialAim(release)
			end
		end
	end)
	local function cancel()
		pendingRight=nil
		if heldSpecial and heldSpecial.beam then releaseBeamSpell() end
		endSpecialAim(false)
		finishSpell(false)
		if Specials.busy() then Commands.special(-1,nil) end
	end
	UserInputService.WindowFocusReleased:Connect(cancel)
	UserInputService.TextBoxFocused:Connect(cancel)
	game:GetService("GuiService").MenuOpened:Connect(cancel)
	localPlayer.CharacterRemoving:Connect(cancel)
end

function BattleController.Start()
	-- Fim da cena de evolução: o retrato troca para a forma nova.
	require(script.Parent.EvolutionController).Released:Connect(function()
		if state then
			render()
		end
	end)
	Net.event("Fx").OnClientEvent:Connect(function(name,msg)
		if name=="TamerMagic" then Specials.onFx(msg) end
	end)
	gui:GetPropertyChangedSignal("Enabled"):Connect(function()
		if not gui.Enabled then
			endSpecialAim(false)
			finishSpell(false)
			Feedback.sight(nil, false, false)
		end
		if state then render() end
	end)
	Net.event("BattleState").OnClientEvent:Connect(function(payload)
		local wasFull = state and charged()
		if not state or state.SpawnId ~= payload.SpawnId or state.Stunned ~= payload.Stunned then
			endSpecialAim(false)
			finishSpell(false)
		end
		state = payload
		render()
		showCharge()
		if charged() and not wasFull and gui.Enabled and pulseSlot() then
			Build.pop(spellButton(pulseSlot()).Root, 0.16)
			Build.flash(spellButton(pulseSlot()).Root, Theme.Gold, 0.32)
			Audio.play("Sparkle", { pitch = 1.55, volume = 0.48 })
		end
	end)
	RunService.PreRender:Connect(tick)
end

return BattleController
