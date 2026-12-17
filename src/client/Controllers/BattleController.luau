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
local CreatureVisual = require(Shared.CreatureVisual)
local Theme = require(script.Parent.Parent.UI.Theme)
local Build = require(script.Parent.Parent.UI.Build)
local Audio = require(script.Parent.Parent.Lib.Audio)

local Feedback = require(script.Parent.Parent.Lib.CombatFeedback)
local spellAim = require(Shared.Util.SpellAim)
local WorldFx = require(script.Parent.WorldFxController)
local Prompts = require(script.Parent.PromptController)
local BattleController = {}

local localPlayer = Players.LocalPlayer

local Glyph = require(script.Parent.Parent.UI.SkillGlyph)

type Card = {
	Frame: TextButton,
	Name: TextLabel,
	Fill: Frame,
	HpText: TextLabel,
	Leader: TextLabel,
	Viewport: ViewportFrame,
	Model: Model?,
	Height: number?,
	Species: string?,
	LastHp: number?,
	WasActive: boolean,
	SwapTime: TextLabel,
}
local Deck = require(script.Parent.Parent.UI.CombatDeck)
type ActionButton = Deck.Action
local deck: Deck.View
local fit: () -> ()
local enemyClock: TextLabel

local gui: ScreenGui
local root: Frame
local teamFrame: Frame
local enemyBar: Frame
local enemyName: TextLabel
local enemyFill: Frame
local enemyGhost: Frame
local enemyHp: TextLabel
local enemyTimer: Frame
local cue: TextLabel
local cards: { Card } = {}
local buttons: { [string]: ActionButton } = {}
local inputContext: InputContext
local teamContext: InputContext
local shownBattle: boolean? = nil
local state: any = nil
local enemyConn: RBXScriptConnection? = nil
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
		Audio.play("UiClick", { pitch = if slot == 2 then 0.8 else 1.1 })
		Commands.castSkill(slot)
	end
end

-- Direção da mira: centro da tela (câmera presa, controle) ou ponteiro do mouse (cursor livre).
-- assist = puxa levemente para o alvo da luta (celular), sem acertar sozinho.
local function aimDirection(useMouse: boolean, assist: boolean): (Vector3?, Vector2?, boolean, boolean)
	local camera = workspace.CurrentCamera
	local hrp = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local model = state and state.SpawnId and WorldFx.wildModel(state.SpawnId)
	if not camera or not hrp or not model then
		return nil, nil, false, false
	end
	local screen = if useMouse then UserInputService:GetMouseLocation() else camera.ViewportSize / 2
	local ray = camera:ViewportPointToRay(screen.X, screen.Y)
	local origin = hrp.Position + Vector3.yAxis * 1.5
	local size = model:GetExtentsSize()
	local base = (model:GetAttribute("Base") :: CFrame?) or model:GetPivot()
	local center = base.Position + Vector3.yAxis * size.Y * 0.45
	-- Projeta no plano do alvo para corrigir a diferença entre câmera e mão, inclusive durante o bote.
	local visible = model:GetPivot().Position + Vector3.yAxis * size.Y * 0.45
	local depth = (visible - ray.Origin):Dot(ray.Direction)
	local point = ray.Origin + ray.Direction * math.max(1, depth)
	local offset = point - visible
	local aim = if depth > 0 and offset.Magnitude <= size.Magnitude * 0.35 + Config.Combat.Spell.HitPadding then center + offset else point
	local dir = (aim - origin).Unit
	local toTarget = (center - origin).Unit
	if assist and dir:Dot(toTarget) > math.cos(math.rad(25)) then
		dir = dir:Lerp(toTarget, 0.72).Unit
	end
	local hit = spellAim(origin, dir, center, size)
	return dir, screen, hit
end

local function aimMode(): (boolean, boolean)
	local mouse = UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
	return mouse and UserInputService.MouseBehavior ~= Enum.MouseBehavior.LockCenter, not mouse
end

local lastCast = -1
local function castSpell(useMouse: boolean?, assist: boolean?)
	if not gui.Enabled or not state or not state.InBattle or state.Stunned then
		return
	end
	if os.clock() - lastCast < 0.17 then return end
	if press(buttons.Spell) then
		local dir = aimDirection(useMouse == true, assist == true)
		if dir then
			lastCast = os.clock()
			if localPlayer.Character then
				Feedback.cast(localPlayer.Character, dir, true)
			end
			Commands.castSpell(dir)
		end
	end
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
local function setPortrait(card: Card, species: string)
	if card.Species == species then
		return
	end
	card.Species = species
	if card.Model then
		card.Model:Destroy()
		card.Model = nil
	end
	local ok, model = pcall(CreatureVisual.model, species)
	if not ok or not model then
		return
	end
	local _, size = model:GetBoundingBox()
	model:PivotTo(CFrame.new(0, -size.Y / 2, 0))
	model.Parent = card.Viewport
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
		BackgroundColor3 = Color3.new(1, 1, 1),
		AutoButtonColor = false,
		Text = "",
		LayoutOrder = index,
		Parent = teamFrame,
	}, { Build.corner(UDim.new(0, 14)), Build.gradient(Color3.fromRGB(36, 50, 75), Color3.fromRGB(13, 21, 37)), Build.stroke(Theme.StrokeSoft, 1.2) })
	local portraitBg = Build.new("Frame", {
		Name = "PortraitBg",
		Position = UDim2.fromOffset(6, 6),
		Size = UDim2.fromOffset(52, 52),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Parent = frame,
	}, { Build.corner(UDim.new(1, 0)), Build.gradient(Color3.fromRGB(90, 144, 166), Color3.fromRGB(33, 53, 80)) })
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
		Size = UDim2.new(1, -72, 0, 20),
		Position = UDim2.fromOffset(64, 6),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
		MaxTextSize = 20,
		Parent = frame,
	})
	local back = Build.new("Frame", {
		Name = "HpBack",
		Size = UDim2.new(1, -76, 0, 8),
		Position = UDim2.fromOffset(64, 30),
		BackgroundColor3 = Color3.fromRGB(16, 14, 28),
		Parent = frame,
	}, { Build.corner(UDim.new(1, 0)) })
	local fill = Build.new("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Parent = back,
	}, { Build.corner(UDim.new(1, 0)), Build.gradient(Color3.fromRGB(140, 255, 140), Color3.fromRGB(60, 190, 90)) })
	local hpText = Build.text({
		Name = "Hp",
		Size = UDim2.new(1, -76, 0, 17),
		Position = UDim2.fromOffset(64, 40),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
		TextColor3 = Theme.TextDim,
		MaxTextSize = 14,
		Parent = frame,
	})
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
	return { Frame = frame, SwapTime=swapTime, Name = name, Fill = fill, HpText = hpText, Leader = leader, Viewport = viewport, Model = nil, Species = nil, LastHp = nil, WasActive = false }
end

local function hpColors(frac: number): (Color3, Color3)
	if frac < 0.3 then
		return Color3.fromRGB(255, 120, 110), Color3.fromRGB(200, 50, 60)
	elseif frac < 0.6 then
		return Color3.fromRGB(255, 210, 100), Color3.fromRGB(230, 140, 40)
	end
	return Color3.fromRGB(140, 255, 140), Color3.fromRGB(60, 190, 90)
end

-- Barra do inimigo (lê HP/MaxHP dos atributos do modelo selvagem).
local function bindEnemy(spawnId: string?)
	if enemyConn then
		enemyConn:Disconnect()
		enemyConn = nil
	end
	enemySpawn = spawnId
	if not spawnId then
		return
	end
	local model = WorldFx.wildModel(spawnId)
	if not model then
		return
	end
	local rarity = Config.Rarities[(model:GetAttribute("Rarity") :: string?) or "Common"]
	enemyName.Text = `{model:GetAttribute("Species")}  •  {Locale.t("rarity." .. rarity.Id)}`
	enemyName.TextColor3 = rarity.Color
	local first = true
	local function refresh()
		local hp = (model:GetAttribute("HP") :: number?) or 0
		local max = math.max((model:GetAttribute("MaxHP") :: number?) or 1, 1)
		local frac = math.clamp(hp / max, 0, 1)
		enemyHp.Text = `{math.ceil(hp)} / {max}`
		TweenService:Create(enemyFill, TweenInfo.new(0.15, Enum.EasingStyle.Quad), { Size = UDim2.fromScale(frac, 1) }):Play()
		TweenService:Create(enemyGhost, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = UDim2.fromScale(frac, 1) }):Play()
		local stunned = frac <= Config.Combat.StunThreshold + 0.001
		local g = enemyFill:FindFirstChildOfClass("UIGradient")
		if g then
			g.Color = if stunned then ColorSequence.new(Color3.fromRGB(255, 235, 130), Theme.Gold) else ColorSequence.new(Color3.fromRGB(255, 120, 110), Color3.fromRGB(190, 40, 60))
		end
		if not first then
			Build.shake(enemyBar, 3)
		end
		first = false
	end
	enemyConn = model:GetAttributeChangedSignal("HP"):Connect(refresh)
	enemyFill.Size = UDim2.fromScale(1, 1)
	enemyGhost.Size = UDim2.fromScale(1, 1)
	refresh()
end

local function render()
	local inBattle = state ~= nil and state.InBattle == true
	local hasTeam = state ~= nil and #state.Team > 0
	root.Visible = hasTeam
	teamContext.Enabled = hasTeam and gui.Enabled
	inputContext.Enabled = inBattle and not state.Stunned and gui.Enabled
	if shownBattle ~= inBattle then
		shownBattle = inBattle
		enemyBar.Visible = inBattle
		fit()
	end
	deck.Pet.Visible = inBattle and not state.Stunned
	deck.Player.Visible = deck.Pet.Visible
	if inBattle and enemySpawn ~= state.SpawnId then
		bindEnemy(state.SpawnId)
	elseif not inBattle and enemySpawn then
		Feedback.sight(nil, false, false, false, false)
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
			setPortrait(card, member.Species)
			local frac = math.clamp(member.Hp / math.max(member.MaxHp, 1), 0, 1)
			local isActive = member.Id == leader
			card.Name.Text = member.Species
			card.HpText.Text = `{member.Hp}/{member.MaxHp}`
			TweenService:Create(card.Fill, TweenInfo.new(0.2, Enum.EasingStyle.Quad), { Size = UDim2.fromScale(frac, 1) }):Play()
			local a, b = hpColors(frac)
			local g = card.Fill:FindFirstChildOfClass("UIGradient")
			if g then
				g.Color = ColorSequence.new(a, b)
			end
			local stroke = card.Frame:FindFirstChildOfClass("UIStroke")
			if stroke then
				stroke.Color = if isActive then Color3.fromRGB(107,237,203) elseif member.Hp <= 0 then Theme.Locked else Theme.StrokeSoft
				stroke.Thickness = if isActive then 2 else 1
			end
			card.Frame.BackgroundTransparency = if member.Hp <= 0 then 0.5 else 0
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
		end
	end
	local rec = activeRecord()
	if rec then deck.Title.Text = Locale.t("hud.powers", {name=rec.Species}) end
	local skills = if rec then Config.Skills.forSpecies(rec.Species) else {}
	for slot = 1, 2 do
		local b = buttons[`Skill{slot}`]
		local id = skills[slot]
		if id then Glyph.set(b.Icon,id) end
		b.Name.Text = if id then Locale.t(`skill.{id}`) else ""
	end
end

local function tickButton(b: ActionButton, untilT: number, total: number)
	local remaining = math.max(0, untilT - serverNow())
	local ready = remaining <= 0 and not state.Stunned
	local frac = if state.Stunned then 1 else math.clamp(remaining / total, 0, 1)
	b.Shade.Visible = frac > 0
	local g = b.Shade:FindFirstChildOfClass("UIGradient")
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
	b.Ready = ready
	b.Ring.Transparency = if ready then .28 else .84
	b.Ring.Thickness = if ready then 1.5 else 1
	b.Icon.Visible = ready
end

local function tick()
	-- Retratos balançam de leve.
	if not gui.Enabled or not root.Visible then return end
	local t = os.clock()
	local swap = if state and state.InBattle then state.Swap-serverNow() else 0
	for i, card in cards do
		local down = card.LastHp and card.LastHp <= 0
		card.SwapTime.Visible = down == true or (swap > 0 and not card.WasActive)
		if card.SwapTime.Visible then card.SwapTime.Text = if down then "Zzz" else string.format("%.1f",swap) end
		if card.Model and card.Model.Parent then
			card.Model:PivotTo(CFrame.new(0, -(card.Height or 0) / 2 + math.abs(math.sin(t * 2.4 + i)) * 0.12, 0) * CFrame.Angles(0, math.sin(t * 0.8 + i) * 0.35, 0))
		end
	end
	if not gui.Enabled or not state or not state.InBattle then
		return
	end
	local rec = activeRecord()
	local skills = if rec then Config.Skills.forSpecies(rec.Species) else {}
	for slot = 1, 2 do
		local skill = skills[slot] and Config.Skills.ById[skills[slot]]
		tickButton(buttons[`Skill{slot}`], (if slot == 1 then state.Cd1 else state.Cd2) or 0, if skill then skill.Cooldown else 1)
	end
	tickButton(buttons.Spell, state.Spell or 0, Config.Combat.Spell.Cooldown)
	local now = serverNow()
	local _, screen, hit = aimDirection(aimMode())
	Feedback.sight(if state.Stunned then nil else screen, hit, now >= state.Spell)
	local key, deadline, color = "", 0, Theme.Gold
	if state.Stunned then
		key, deadline = if Prompts.canChoose() then "battle.choose" else "battle.approach", state.Recover
	elseif state.Impact > now then
		if state.Shield >= state.Impact then
			key, deadline, color = "battle.guard", state.Impact, Theme.Energy
		else
			key, deadline, color = if state.Heavy then "battle.heavy" else "battle.move", state.Impact, Theme.Bad
		end
	elseif (state.Casting or 0) > now then
		key, deadline, color = "battle.casting", state.Casting, Theme.Gold
	elseif state.Shield > now then
		key, deadline, color = "battle.guard", state.Shield, Theme.Energy
	end
	cue.Visible = key ~= ""
	if cue.Visible then
		cue.Text = string.format("%s   %.1fs", Locale.t(key), math.max(0, deadline - now))
		cue.TextColor3 = color
	end
	local left = math.max(0, (state.Deadline or 0) - now)
	enemyClock.Text = string.format("%ds", math.ceil(left))
	enemyClock.TextColor3 = if left < 10 then Theme.Bad else Theme.Text
	enemyTimer.Size = UDim2.fromScale(math.clamp(left / Config.Combat.BattleTimeout, 0, 1), 1)
	enemyTimer.BackgroundColor3 = if left < 10 then Theme.Bad else Theme.Gold
end

function BattleController.state(): any
	return state
end

function BattleController.Init()
	Feedback.init()
	gui = Build.new("ScreenGui", { Name = "Battle", ResetOnSpawn = false, IgnoreGuiInset = false, DisplayOrder = 8, Parent = localPlayer:WaitForChild("PlayerGui") })
	root = Build.new("Frame", {
		Name="Root", Size=UDim2.fromScale(1,1), BackgroundTransparency=1, Visible=false, Parent=gui,
	})
	teamFrame = Build.new("Frame", {
		Name="Team", Size=UDim2.fromOffset(176,220), BackgroundTransparency=1, Parent=root,
	}, { Build.list(Enum.FillDirection.Vertical, 12, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Bottom) })
	for i = 1, Config.Combat.TeamSize do cards[i] = makeCard(i) end
	deck = Deck.create(root, function() useSkill(1) end, function() useSkill(2) end, function() castSpell(false,true) end)
	buttons = deck.Buttons
	enemyBar = Build.new("Frame", {
		Name = "Enemy",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 12),
		Size = UDim2.fromOffset(408, 64),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Visible = false,
		Parent = gui,
	}, { Build.corner(UDim.new(0, 14)), Build.gradient(Color3.fromRGB(39, 41, 62), Color3.fromRGB(14, 22, 38)), Build.stroke(Color3.fromRGB(239, 136, 125), 1.5) })
	cue = Build.text({
		Name = "CombatCue", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 1, 6),
		Size = UDim2.fromOffset(290, 28), BackgroundColor3 = Color3.fromRGB(21, 14, 36),
		BackgroundTransparency = 0.08, Text = "", MaxTextSize = 18, Visible = false, Parent = enemyBar,
	})
	Build.corner(UDim.new(1, 0)).Parent = cue
	enemyName = Build.text({ Name = "EnemyName", Position = UDim2.fromOffset(12, 4), Size = UDim2.new(1, -172, 0, 24), TextXAlignment = Enum.TextXAlignment.Left, Text = "", MaxTextSize = 20, Parent = enemyBar })
	enemyHp = Build.text({
		Name = "Hp",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -67, 0, 6),
		Size = UDim2.fromOffset(110, 20),
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "",
		TextColor3 = Theme.TextDim,
		MaxTextSize = 15,
		Parent = enemyBar,
	})
	enemyClock = Build.text({
		Name="Clock", Position=UDim2.new(1,-56,0,5), Size=UDim2.fromOffset(44,21),
		BackgroundTransparency=0, BackgroundColor3=Theme.BgDark, MaxTextSize=15, Text="", Parent=enemyBar,
	})
	Build.corner(UDim.new(0,6)).Parent=enemyClock
	local back = Build.new("Frame", { Name = "Back", Position = UDim2.fromOffset(12, 31), Size = UDim2.new(1, -24, 0, 16), BackgroundColor3 = Color3.fromRGB(14, 10, 20), Parent = enemyBar }, { Build.corner(UDim.new(1, 0)) })
	enemyGhost = Build.new("Frame", { Name = "Ghost", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(255, 240, 220), BackgroundTransparency = 0.25, Parent = back }, { Build.corner(UDim.new(1, 0)) })
	enemyFill = Build.new("Frame", { Name = "Fill", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), Parent = back }, {
		Build.corner(UDim.new(1, 0)),
		Build.gradient(Color3.fromRGB(255, 120, 110), Color3.fromRGB(190, 40, 60)),
	})
	Build.new("Frame", {
		Name = "StunMark",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(Config.Combat.StunThreshold, 0.5),
		Size = UDim2.new(0, 3, 1, 8),
		BackgroundColor3 = Theme.Gold,
		ZIndex = 3,
		Parent = back,
	})
	local tb = Build.new("Frame", { Name = "Timer", Position = UDim2.new(0, 12, 1, -10), Size = UDim2.new(1, -24, 0, 4), BackgroundColor3 = Color3.fromRGB(14, 10, 20), Parent = enemyBar }, { Build.corner(UDim.new(1, 0)) })
	enemyTimer = Build.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Theme.Gold, Parent = tb }, { Build.corner(UDim.new(1, 0)) })

	local teamScale = Build.new("UIScale", { Name = "Fit", Parent = teamFrame })
	local enemyScale = Build.new("UIScale", { Name = "Fit", Parent = enemyBar })
	local layout = teamFrame:FindFirstChildOfClass("UIListLayout") :: UIListLayout
	fit = function()
		local size = gui.AbsoluteSize
		local input = UserInputService.PreferredInput
		local touch = input == Enum.PreferredInput.Touch
		local narrow = size.X < 540
		local small = size.X < 740 or size.Y < 510 or touch
		Deck.fit(deck, size, input)
		teamScale.Scale = if small then .91 else math.clamp(size.Y/790,.86,1.05)
		enemyScale.Scale = math.clamp(math.min((size.X-32)/408, size.Y/570), .74, 1.06)
		layout.FillDirection = if small then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical
		layout.Padding = UDim.new(0, if small then 7 else 13)
		layout.HorizontalAlignment = if small and narrow then Enum.HorizontalAlignment.Center else Enum.HorizontalAlignment.Left
		teamFrame.Size = if small then UDim2.fromOffset(204,74) else UDim2.fromOffset(176,222)
		teamFrame.AnchorPoint = if small then Vector2.new(if narrow then .5 else 0,0) else Vector2.new(0,1)
		teamFrame.Position = if small then UDim2.new(if narrow then .5 else 0, if narrow then 0 else 12,0,
			if shownBattle then (if size.X >= 940 or (size.X >= 720 and size.Y < 410) then 12 else 90) else 64)
			else UDim2.new(0,20,1,-20)
		for i, card in cards do
			local frame = card.Frame
			frame.Size = if small then UDim2.fromOffset(62,65) else UDim2.fromOffset(176,64)
			local portrait = card.Viewport.Parent :: Frame
			portrait.Size = if small then UDim2.fromOffset(44,44) else UDim2.fromOffset(52,52)
			portrait.Position = if small then UDim2.fromOffset(9,4) else UDim2.fromOffset(6,6)
			local hp = card.Fill.Parent :: Frame
			hp.Position = if small then UDim2.fromOffset(6,52) else UDim2.fromOffset(64,30)
			hp.Size = if small then UDim2.fromOffset(50,7) else UDim2.fromOffset(100,8)
			card.Name.Visible = not small
			card.HpText.Visible = not small
			card.Leader.Position = UDim2.new(if small then .5 else .22,0,0,0)
			local key = frame:FindFirstChild("KeyChip") :: Frame
			key.Visible = not touch
			local label = key:FindFirstChildOfClass("TextLabel") :: TextLabel
			label.Text = if input == Enum.PreferredInput.Gamepad then ({"←","↑","→"})[i] else tostring(i)
		end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(fit)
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
	end
	action("Skill1", { Enum.KeyCode.Q, Enum.KeyCode.ButtonX }, function()
		useSkill(1)
	end)
	action("Skill2", { Enum.KeyCode.F, Enum.KeyCode.ButtonY }, function()
		useSkill(2)
	end)
	action("Spell", { Enum.KeyCode.ButtonR2 }, function()
		castSpell(false, true)
	end)
	action("Swap1", { Enum.KeyCode.One, Enum.KeyCode.DPadLeft }, function()
		swapTo(1)
	end, teamContext)
	action("Swap2", { Enum.KeyCode.Two, Enum.KeyCode.DPadUp }, function()
		swapTo(2)
	end, teamContext)
	action("Swap3", { Enum.KeyCode.Three, Enum.KeyCode.DPadRight }, function()
		swapTo(3)
	end, teamContext)
	-- Clique esquerdo lança a magia na direção da mira (centro da tela com a câmera presa, ou o ponteiro).
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.UserInputType == Enum.UserInputType.MouseButton1 then
			castSpell(UserInputService.MouseBehavior ~= Enum.MouseBehavior.LockCenter, false)
		end
	end)
end

function BattleController.Start()
	gui:GetPropertyChangedSignal("Enabled"):Connect(function()
		if not gui.Enabled then Feedback.sight(nil, false, false, false, false) end
		if state then render() end
	end)
	Net.event("BattleState").OnClientEvent:Connect(function(payload)
		state = payload
		render()
	end)
	RunService.PreRender:Connect(tick)
end

return BattleController
