--!strict
-- Layout em pixels da área segura. O encaixe e o pop usam escalas independentes.
local Input = game:GetService("UserInputService")
local Locale = require(game.ReplicatedStorage.Shared.Locale)
local Build = require(script.Parent.Build)
local Theme = require(script.Parent.Theme)
local Glyph = require(script.Parent.SkillGlyph)
local Deck = {}
local rgb = Color3.fromRGB
local ink = rgb(14, 22, 38)
local sea = rgb(107, 237, 203)
local arcane = rgb(209, 179, 255)

local function panel(parent: Instance, name: string, width: number, color: Color3)
	local frame = Build.new("Frame", {
		Name = name, Size = UDim2.fromOffset(width, 96), AnchorPoint = Vector2.new(.5, 1),
		BackgroundColor3 = ink, BackgroundTransparency = .06, Parent = parent,
	}, { Build.corner(), Build.stroke(color, 1.4, .28) })
	local title = Build.text({
		Name = "Title", Position = UDim2.fromOffset(10, 4), Size = UDim2.new(1, -20, 0, 20),
		Text = "", TextColor3 = color, TextStrokeTransparency = 1, MaxTextSize = 15, Parent = frame,
	})
	Build.new("UIScale", { Name = "Fit", Parent = frame })
	return frame, title
end

export type Action = {
	Root: Frame, Icon: Frame, Name: TextLabel, Shade: Frame, Timer: TextLabel,
	Ring: UIStroke, Ready: boolean, Key: TextLabel, Accent: Color3, LastFraction: number,
}

local function action(parent: Frame, id: string, x: number, width: number, color: Color3, callback: () -> ()): Action
	local bg = ink:Lerp(color, .17)
	local holder = Build.new("Frame", {
		Name = id, Position = UDim2.fromOffset(x, 29), Size = UDim2.fromOffset(width, 58),
		BackgroundColor3 = bg, Parent = parent,
	}, { Build.corner(UDim.new(0, 10)) })
	local ring = Build.stroke(color, 1.4, .36)
	ring.Parent = holder
	local medallion = Build.new("Frame", {
		Name = "Gem", Position = UDim2.fromOffset(9, 9), Size = UDim2.fromOffset(40, 40),
		BackgroundColor3 = Color3.new(1, 1, 1), Parent = holder,
	}, { Build.corner(UDim.new(1, 0)), Build.gradient(color:Lerp(ink,.35), color:Lerp(ink,.78), 125), Build.stroke(color, 1.4) })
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
	hit.Activated:Connect(callback)
	return { Root=holder, Icon=icon, Name=label, Shade=shade, Timer=timer, Ring=ring, Ready=true, Key=key,
		Accent=color, LastFraction=-1 }
end

function Deck.create(root: Frame, first: () -> (), second: () -> (), fire: () -> ())
	local pet, title = panel(root, "CreaturePowers", 322, sea)
	local player, playerTitle = panel(root, "PlayerMagic", 174, arcane)
	local buttons: {[string]: Action} = {
		Skill1 = action(pet, "Skill1", 9, 148, sea, first),
		Skill2 = action(pet, "Skill2", 165, 148, rgb(255, 202, 103), second),
		Spell = action(player, "Spell", 9, 156, arcane, fire),
	}
	Glyph.set(buttons.Spell.Icon, "Spell")
	return { Pet=pet, Player=player, Title=title, PlayerTitle=playerTitle, Buttons=buttons }
end

export type View = typeof(Deck.create(nil :: any, nil :: any, nil :: any, nil :: any))

function Deck.fit(view: View, size: Vector2, input: Enum.PreferredInput)
	local touch = input == Enum.PreferredInput.Touch
	local gamepad = input == Enum.PreferredInput.Gamepad
	local w, h = size.X, size.Y
	local scale = math.clamp(math.min(w / 1040, h / 610), .82, 1.08)
	local pet, player = view.Pet, view.Player
	local compact = touch or w < 670
	local bottom = if h < 490 then 9 else 20
	if compact then
		-- Toque: mantém o canto do pulo livre e os alvos com pelo menos 48 px.
		scale = if w < 420 then .87 elseif h < 490 then .92 else 1
		pet.Size = UDim2.fromOffset(188, 106)
		player.Size = UDim2.fromOffset(102, 106)
		local narrow = w < 540
		pet.Position = if narrow then UDim2.new(.5, -56*scale, 1, -bottom)
			else UDim2.new(.5, 0, 1, -bottom)
		player.Position = if narrow then UDim2.new(.5, 98*scale, 1, -bottom)
			elseif touch then UDim2.new(1, -62, 1, -121)
			else UDim2.new(1, -66, 1, -bottom)
		if narrow and touch then
			pet.Position = UDim2.new(.5, -56*scale, 1, -146)
			player.Position = UDim2.new(.5, 98*scale, 1, -146)
		end
	else
		pet.Size = UDim2.fromOffset(322, 96)
		player.Size = UDim2.fromOffset(174, 96)
		pet.Position = UDim2.new(.5, 0, 1, -bottom)
		player.Position = UDim2.new(1, -20-87*scale, 1, -bottom)
	end
	local petScale = pet:FindFirstChild("Fit") :: UIScale
	petScale.Scale = scale
	local playerScale = player:FindFirstChild("Fit") :: UIScale
	playerScale.Scale = scale
	local bindings = if gamepad then {Skill1="X", Skill2="Y", Spell="R2"}
		else {Skill1="Q", Skill2="F", Spell=Locale.t("hud.click")}
	for id, b in view.Buttons do
		local spell = id=="Spell"
		local left = id~="Skill2"
		local gem = b.Icon.Parent :: Frame
		b.Key.Visible = not touch
		b.Key.Text = bindings[id]
		b.Key.Size = UDim2.fromOffset(if spell and not gamepad then 87 else 26, 20)
		if compact then
			b.Root.Size = UDim2.fromOffset(if spell then 86 else 82, 70)
			b.Root.Position = UDim2.fromOffset(if left then 8 else 98, 28)
			gem.Position = UDim2.fromOffset(if spell then 23 else 21, 4)
			b.Name.Position = UDim2.fromOffset(3, 47)
			b.Name.Size = UDim2.new(1, -6, 0, 19)
			b.Name.TextXAlignment = Enum.TextXAlignment.Center
			b.Key.Position = UDim2.fromOffset(-3, -3)
			if not touch and spell and not gamepad then
				b.Key.Text = "M1"
				b.Key.Size = UDim2.fromOffset(27, 20)
			end
		else
			b.Root.Size = UDim2.fromOffset(if spell then 156 else 148, 58)
			b.Root.Position = UDim2.fromOffset(if left then 9 else 165, 29)
			gem.Position = UDim2.fromOffset(9, 9)
			b.Name.Position = UDim2.fromOffset(56, 6)
			b.Name.Size = UDim2.new(1, -62, 0, 22)
			b.Name.TextXAlignment = Enum.TextXAlignment.Left
			b.Key.Position = UDim2.fromOffset(56, 31)
		end
	end
	view.PlayerTitle.Text = Locale.t("hud.magic")
	view.Buttons.Spell.Name.Text = Locale.t("battle.spell")
end
return Deck
