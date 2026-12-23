--!strict
-- Layout em pixels da área segura. O encaixe e o pop usam escalas independentes.
local Layout = require(script.Parent.HudLayout)
local Locale = require(game.ReplicatedStorage.Shared.Locale)
local Build = require(script.Parent.Build)
local Theme = require(script.Parent.Theme)
local Glyph = require(script.Parent.SkillGlyph)
local Art = require(script.Parent.Art)
local Radial = require(script.Parent.Radial)
local Deck = {}
local rgb = Color3.fromRGB
local ink = rgb(14, 22, 38)
local sea = rgb(107, 237, 203)
local arcane = rgb(205, 233, 255)
local breeze = rgb(140, 220, 255)

local function panel(parent: Instance, name: string, width: number, color: Color3)
	local frame = Build.new("Frame", {
		Name = name, Size = UDim2.fromOffset(width, 100), AnchorPoint = Vector2.new(.5, 1),
		BackgroundTransparency = 1, Parent = parent,
	})
	-- Moldura do painel (arte do lote 1) e o título numa plaquinha presa na borda de cima.
	Art.frame("Panel", { Name = "Skin", ZIndex = 0, Parent = frame }, 0.17)
	local tab = Build.new("Frame", {
		Name = "Tab", AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(.5, 0),
		Size = UDim2.new(.6, 0, 0, 26), BackgroundTransparency = 1, ZIndex = 3, Parent = frame,
	})
	Art.frame("Pill", { Name = "Skin", ZIndex = 3, Parent = tab }, 0.2)
	local title = Build.text({
		Name = "Title", Position = UDim2.fromOffset(12, 3), Size = UDim2.new(1, -24, 1, -6),
		Text = "", TextColor3 = color:Lerp(Color3.new(1, 1, 1), .25), TextStrokeTransparency = .5, MaxTextSize = 15, ZIndex = 4, Parent = tab,
	})
	Build.new("UIScale", { Name = "Fit", Parent = frame })
	return frame, title
end

export type Action = {
	Root: Frame, Icon: Frame, Name: TextLabel, Shade: Frame, Timer: TextLabel,
	Ring: UIStroke, Ready: boolean, Key: TextLabel, Accent: Color3, LastFraction: number,
	-- Só nos medalhões dos poderes do Runan (orb): recarga em relógio e anel de energia (Despertar).
	Radial: Radial.Fill?, Energy: Radial.Fill?, Percent: TextLabel?, Glow: ImageLabel?,
}

local function action(parent: Frame, id: string, x: number, width: number, color: Color3, callback: (() -> ())?, hold: ((InputObject) -> ())?): Action
	local holder = Build.new("Frame", {
		Name = id, Position = UDim2.fromOffset(x, 29), Size = UDim2.fromOffset(width, 58),
		BackgroundTransparency = 1, Parent = parent,
	})
	-- Moldura de carta tingida com a cor do poder.
	Art.frame("Card", { Name = "Skin", ZIndex = 0, ImageColor3 = color:Lerp(Color3.new(1, 1, 1), .45), Parent = holder }, 0.12)
	local medallion = Build.new("Frame", {
		Name = "Gem", Position = UDim2.fromOffset(9, 9), Size = UDim2.fromOffset(40, 40),
		BackgroundColor3 = Color3.new(1, 1, 1), Parent = holder,
	}, { Build.corner(UDim.new(1, 0)), Build.gradient(color:Lerp(ink,.35), color:Lerp(ink,.78), 125) })
	-- Aro do medalhão: acende quando o poder está pronto (BattleController).
	local ring = Build.stroke(color, 1.4, .36)
	ring.Parent = medallion
	local icon = Build.new("Frame", {
		Name="Icon", BackgroundTransparency=1, Size=UDim2.fromScale(1,1), Parent=medallion,
	})
	local shade = Build.new("Frame", {
		Name = "Cooldown", Size = UDim2.fromScale(1, 1), BackgroundColor3 = ink,
		BackgroundTransparency = .14, Visible = false, ZIndex = 3, Parent = medallion,
	}, { Build.corner(UDim.new(1, 0)), Build.new("UIGradient", { Rotation = 90 }) })
	local timer = Build.text({
		Name = "Seconds", Size = UDim2.fromScale(1, 1), Text = "", MaxTextSize = 19, ZIndex = 4, Parent = medallion,
	})
	local label = Build.text({
		Name = "Label", Position = UDim2.fromOffset(56, 6), Size = UDim2.new(1, -62, 0, 22),
		TextXAlignment = Enum.TextXAlignment.Left, Text = "", MaxTextSize = 17, Parent = holder,
	})
	local key = Build.text({
		Name = "Key", Position = UDim2.fromOffset(56, 31), Size = UDim2.fromOffset(26, 20),
		Text = "", TextStrokeTransparency = 1, MaxTextSize = 14, Font = Theme.FontBody,
		BackgroundColor3 = color, BackgroundTransparency = 0, TextColor3 = ink, Parent = holder,
	})
	Build.corner(UDim.new(0, 5)).Parent = key
	local hit = Build.new("TextButton", {
		Name = "Hit", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", ZIndex = 10, Parent = holder,
	})
	if hold then
		hit.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
				hold(input)
			end
		end)
	elseif callback then
		hit.Activated:Connect(callback)
	end
	return { Root=holder, Icon=icon, Name=label, Shade=shade, Timer=timer, Ring=ring, Ready=true, Key=key,
		Accent=color, LastFraction=-1 }
end

-- Poder do Runan como medalhão (o ícone do Lote 9 é o botão): sem caixa, tecla num selo embaixo,
-- nome pequeno abaixo, recarga em relógio por cima. awaken: anel da Energia Rúnica em volta.
local function orb(parent: Frame, id: string, color: Color3, awaken: boolean, hold: (InputObject) -> ()): Action
	local holder = Build.new("Frame", { Name = id, BackgroundTransparency = 1, Parent = parent })
	local gem = Build.new("Frame", {
		Name = "Gem", AnchorPoint = Vector2.new(.5, 0), Position = UDim2.fromScale(.5, 0),
		BackgroundColor3 = ink, BackgroundTransparency = .1, Parent = holder,
	}, { Build.corner(UDim.new(1, 0)), Build.new("UIAspectRatioConstraint", {}) })
	-- Brilho atrás do medalhão: acende quando o poder fica pronto (e pulsa no Despertar cheio).
	local glow = Build.new("ImageLabel", {
		Name = "Glow", AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(.5, .5),
		Size = UDim2.fromScale(1.7, 1.7), BackgroundTransparency = 1, Image = "rbxassetid://70376639194265",
		ImageColor3 = color, ImageTransparency = 1, ZIndex = 0, Parent = gem,
	})
	local energy: Radial.Fill? = nil
	if awaken then
		-- Anel da energia: trilho escuro + fatia dourada que gira, atrás do medalhão.
		local track = Build.new("Frame", {
			Name = "Track", AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(.5, .5),
			Size = UDim2.fromScale(1.2, 1.2), BackgroundColor3 = ink, BackgroundTransparency = .25, ZIndex = 1, Parent = gem,
		}, { Build.corner(UDim.new(1, 0)), Build.stroke(color:Lerp(ink, .5), 1.5, .2) })
		local fill = Radial.new(track, color, 0, 2)
		energy = fill
	end
	local ring = Build.stroke(color, 2, .3)
	ring.Parent = gem
	-- O ícone do Lote 9 sai 1,3× a camada (SkillGlyph): a camada tem 1/1,3 do medalhão.
	local icon = Build.new("Frame", {
		Name = "Icon", AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(.5, .5),
		Size = UDim2.fromScale(1 / 1.3, 1 / 1.3), BackgroundTransparency = 1, ZIndex = 3, Parent = gem,
	})
	local shade = Build.new("Frame", {
		Name = "Cooldown", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 5, Parent = gem,
	}, { Build.corner(UDim.new(1, 0)) })
	local radial = Radial.new(shade, Color3.new(0, 0, 0), .38, 5)
	local timer = Build.text({
		Name = "Seconds", Size = UDim2.fromScale(1, 1), Text = "", MaxTextSize = 24, ZIndex = 6, Parent = gem,
	})
	local key = Build.text({
		Name = "Key", AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(.5, 1), Size = UDim2.fromOffset(24, 18),
		Text = "", TextStrokeTransparency = 1, MaxTextSize = 13, Font = Theme.FontBody,
		BackgroundColor3 = color, BackgroundTransparency = 0, TextColor3 = ink, ZIndex = 7, Parent = gem,
	})
	Build.corner(UDim.new(0, 5)).Parent = key
	Build.stroke(ink, 1.5, .1).Parent = key
	local label = Build.text({
		Name = "Label", AnchorPoint = Vector2.new(.5, 0), Text = "", MaxTextSize = 13, TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 4, Parent = holder,
	})
	local percent: TextLabel? = nil
	if awaken then
		percent = Build.text({
			Name = "Percent", AnchorPoint = Vector2.new(.5, 1), Position = UDim2.new(.5, 0, 0, -6),
			Size = UDim2.fromOffset(60, 16), Text = "", MaxTextSize = 14, TextColor3 = color, ZIndex = 7, Parent = gem,
		})
	end
	local hit = Build.new("TextButton", {
		Name = "Hit", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", ZIndex = 10, Parent = gem,
	}, { Build.corner(UDim.new(1, 0)) })
	hit.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			hold(input)
		end
	end)
	return { Root = holder, Icon = icon, Name = label, Shade = shade, Timer = timer, Ring = ring, Ready = true, Key = key,
		Accent = color, LastFraction = -1, Radial = radial, Energy = energy, Percent = percent, Glow = glow }
end

-- Poderes da criatura: Q comum, R utilidade, F assinatura (docs/PODERES.md).
function Deck.create(root: Frame, skill: (number, InputObject?) -> (), fire: (number,InputObject) -> (), evade: () -> ())
	-- Poderes do Runan: medalhões soltos, sem moldura de painel (o retrato da carta já diz de quem são).
	local pet = Build.new("Frame", {
		Name = "CreaturePowers", Size = UDim2.fromOffset(360, 112), AnchorPoint = Vector2.new(.5, 1),
		BackgroundTransparency = 1, Parent = root,
	})
	Build.new("UIScale", { Name = "Fit", Parent = pet })
	local title = Build.text({ Name = "Title", Visible = false, Text = "", Parent = pet }) -- só compatibilidade
	local player, playerTitle = panel(root, "PlayerMagic", 438, arcane)
	-- Poderes saem ao apertar (o raio canaliza enquanto o dedo/clique segura).
	local buttons: {[string]: Action} = {
		-- Cores das molduras do Lote 9: Q azul, R verde, F dourada, T rúnica.
		Skill1 = orb(pet, "Skill1", rgb(96, 170, 255), false, function(input) skill(1, input) end),
		Skill2 = orb(pet, "Skill2", rgb(98, 222, 120), false, function(input) skill(2, input) end),
		Skill3 = orb(pet, "Skill3", rgb(255, 202, 90), false, function(input) skill(3, input) end),
		Slot1 = action(player, "Slot1", 9, 156, arcane, nil, function(input) fire(1,input) end),
		Slot2 = action(player, "Slot2", 165, 156, arcane, nil, function(input) fire(2,input) end),
		Spell = action(player, "Finish", 9, 156, arcane, nil, function(input) fire(0,input) end),
		Dodge = action(player, "Dodge", 165, 156, breeze, evade),
		-- Despertar Rúnico (A3): medalhão maior na ponta direita, com o anel da Energia Rúnica.
		Skill4 = orb(pet, "Awaken", rgb(255, 214, 110), true, function(input) skill(4, input) end),
	}
	buttons.Spell.Root.Visible=false
	buttons.Skill4.Root.Visible=false
	Glyph.set(buttons.Spell.Icon, "Burst")
	Glyph.set(buttons.Dodge.Icon, "Dodge")
	return { Pet=pet, Player=player, Title=title, PlayerTitle=playerTitle, Buttons=buttons }
end

export type View = typeof(Deck.create(nil :: any, nil :: any, nil :: any, nil :: any))

local COLUMN = { Skill1 = 0, Skill2 = 1, Skill3 = 2, Spell = 0, Slot1 = 0, Slot2 = 1, Dodge = 2 }

function Deck.fit(view: View, size: Vector2, input: Enum.PreferredInput)
	local touch = input == Enum.PreferredInput.Touch
	local gamepad = input == Enum.PreferredInput.Gamepad
	local dock = Layout.actions(size,touch)
	local compact,scale = dock.Compact,dock.Scale
	local pet,player = view.Pet, view.Player
	player.Size = if compact then UDim2.fromOffset(278,98) else UDim2.fromOffset(382,84)
	player.Position = UDim2.new(0,dock.PlayerX,1,-dock.Bottom)
	pet.Position = UDim2.new(0,dock.PetX,1,-dock.Bottom-(if dock.Stacked then 118*scale else 0))
	local petScale = pet:FindFirstChild("Fit") :: UIScale
	petScale.Scale = scale
	local playerScale = player:FindFirstChild("Fit") :: UIScale
	playerScale.Scale = scale
	local bindings = if gamepad then {Skill1="X", Skill2="RB", Skill3="Y", Spell="Y", Slot1="R2", Slot2="L2", Dodge="B", Skill4="DPad"}
		else {Skill1="Q", Skill2="R", Skill3="F", Spell="F", Slot1="M1", Slot2="M2", Dodge="Ctrl", Skill4="T"}
	-- Medalhões do Runan: Q R F em fileira e o Despertar (T) maior na ponta. No toque, menores e sem nome.
	local small, big, gap = if compact then 52 else 62, if compact then 68 else 80, if compact then 16 else 26
	pet.Size = UDim2.fromOffset(small * 3 + gap * 3 + big + 8, if compact then 96 else 118)
	local x = 4
	for slot = 1, 4 do
		local b = view.Buttons[`Skill{slot}`]
		local d = if slot == 4 then big else small
		local gem = b.Icon.Parent :: Frame
		if slot == 4 then x += 6 end
		b.Root.Size = UDim2.fromOffset(d + gap, (pet.Size.Y.Offset))
		b.Root.Position = UDim2.fromOffset(x - gap / 2, 0)
		gem.Size = UDim2.fromOffset(d, d)
		gem.Position = UDim2.new(.5, 0, 0, (if compact then 76 else 86) - d)
		b.Name.Visible = not compact
		b.Name.Position = UDim2.new(.5, 0, 0, (if compact then 76 else 86) + 12)
		b.Name.Size = UDim2.new(1, 0, 0, 28)
		b.Key.Visible = not touch
		b.Key.Text = bindings[`Skill{slot}`]
		b.Key.Size = UDim2.fromOffset(if #bindings[`Skill{slot}`] > 1 then 34 else 22, 17)
		x += d + gap
	end
	for id, b in view.Buttons do
		if b.Radial then continue end -- medalhões já posicionados acima
		local spell = id=="Spell" or id=="Slot1" or id=="Slot2" -- botões do Domador (largos, tecla com texto)
		local col = COLUMN[id] or 0
		local gem = b.Icon.Parent :: Frame
		b.Key.Visible = not touch
		b.Key.Text = bindings[id]
		b.Key.Size = UDim2.fromOffset(if spell and not compact then 74 elseif #bindings[id] > 1 then 30 else 22, 18)
		gem.Size = UDim2.fromOffset(36,36)
		if compact then
			b.Root.Size = UDim2.fromOffset(if spell then 86 else 82, 70)
			b.Root.Position = UDim2.fromOffset(8 + col*90, 19)
			gem.Position = UDim2.fromOffset(if spell then 25 else 23, 7)
			b.Name.Position = UDim2.fromOffset(3, 46)
			b.Name.Size = UDim2.new(1, -6, 0, 19)
			b.Name.TextXAlignment = Enum.TextXAlignment.Center
			b.Key.Position = UDim2.fromOffset(-2, 0)
		else
			b.Root.Size = UDim2.fromOffset(if id=="Dodge" then 98 elseif spell then 130 else 126, 54)
			b.Root.Position = UDim2.fromOffset(8 + col*(if spell or id=="Dodge" then 134 else 131), 20)
			gem.Position = UDim2.fromOffset(7, 9)
			b.Name.Position = UDim2.fromOffset(48, 5)
			b.Name.Size = UDim2.new(1, -54, 0, 21)
			b.Name.TextXAlignment = Enum.TextXAlignment.Left
			b.Key.Position = UDim2.fromOffset(48, 29)
		end
	end
	local finish = view.Buttons.Spell
	if not compact then finish.Key.Text=bindings.Spell end
	finish.Root.Position=UDim2.new(.5,-finish.Root.Size.X.Offset/2,0,-finish.Root.Size.Y.Offset-18)
	view.PlayerTitle.Text = Locale.t("hud.magic")
	view.Buttons.Spell.Name.Text = Locale.t("magic.finish")
	view.Buttons.Dodge.Name.Text = Locale.t("battle.dodgeName")
end
return Deck
