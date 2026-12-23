--!strict
-- Recursos da exploração, ajustes e animação das recompensas.
-- Só exibe estado vindo do servidor (StateController).

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Locale = require(Shared.Locale)
local Format = require(Shared.Util.Format)
local Config = require(Shared.Config)
local Theme = require(script.Parent.Parent.UI.Theme)
local Build = require(script.Parent.Parent.UI.Build)
local Layout = require(script.Parent.Parent.UI.HudLayout)
local StateController = require(script.Parent.StateController)
local Art = require(script.Parent.Parent.UI.Art)
local EggView = require(script.Parent.Parent.UI.EggView)
local Audio = require(script.Parent.Parent.Lib.Audio)

local HudController = {}

local gui: ScreenGui
local goldPill: Frame
local goldLabel: TextLabel
local coin: GuiObject
local foodChips: { [string]: { Frame: Frame, Count: TextLabel, Last: number } } = {}
local buttons: { [string]: TextButton } = {}
local shownGold = 0
local pendingFly = 0 -- ouro "em voo" (moedas) ainda não somado ao contador
local menu: Frame

HudController.GoldTarget = nil :: GuiObject?
HudController.TamerSlot = nil :: Frame? -- espaço do Domador na placa (TalentController preenche)
HudController.EggBag = nil :: Frame? -- bolsa de ovos (tutorial)
HudController.EggIcon = nil :: ViewportFrame?

-- Moeda: Essência (Config.UiArt "Essence"; enquanto a arte não chega, a moeda antiga "Coin").
local CURRENCY = if Config.UiArt.Icons.Essence then "Essence" else "Coin"
function HudController.coin(size: number, parent: Instance?): ImageLabel
	return Art.icon(CURRENCY, { Name = "Coin", Size = UDim2.fromOffset(size, size), Parent = parent })
end

function HudController.button(name: string): TextButton?
	return buttons[name]
end

-- "+X" que sobe do contador.
local function floatText(text: string, color: Color3)
	local label = Build.text({
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 12, 1, 20),
		Size = UDim2.fromOffset(140, 30),
		Text = text,
		TextColor3 = color,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextStrokeTransparency = 0.2,
		MaxTextSize = 20,
		Parent = goldPill,
	})
	TweenService:Create(label, TweenInfo.new(0.9, Enum.EasingStyle.Quad), { Position = UDim2.new(0, 12, 1, 46), TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	task.delay(1, function()
		label:Destroy()
	end)
end

-- Essência que o contador mostra agora (sobe junto com a que está chegando); a lanterna enche por ela.
function HudController.shownEssence(): number
	return shownGold
end

-- Chamado pelas moedas voando (derrota): segura o contador até elas chegarem.
function HudController.holdGold(amount: number)
	pendingFly += amount
end

function HudController.releaseGold(amount: number)
	pendingFly = math.max(0, pendingFly - amount)
	local data = StateController.data
	if not data then
		return
	end
	local target = data.Gold - pendingFly
	Build.countTo(goldLabel, shownGold, target, 0.15, function(v)
		return Format.number(v)
	end)
	shownGold = target
	Build.pop(goldPill, 0.06)
	Build.pop(coin, 0.25)
end

local function updateGold(data: any, previous: any)
	local target = data.Gold - pendingFly
	if previous and target ~= shownGold then
		local delta = target - shownGold
		Build.countTo(goldLabel, shownGold, target, 0.5, function(v)
			return Format.number(v)
		end)
		if delta > 0 then
			Build.pop(goldPill, 0.1)
			Build.pop(coin, 0.3)
			if pendingFly <= 0 then
				floatText(`+{Format.number(delta)}`, Theme.Essence)
			end
		else
			Build.flash(goldPill, Theme.Bad, 0.3)
			Build.pop(goldPill, -0.06)
			floatText(`-{Format.number(-delta)}`, Theme.Bad)
		end
	else
		goldLabel.Text = Format.number(target)
	end
	shownGold = target
end

-- Bolsa de ovos (Rework dos Ovos): aparece com qualquer ovo na bolsa ou chocando; mostra o total
-- na bolsa e um selo "!" quando algum ovo está pronto. Clicar abre a Bolsa de Ovos.
local eggBadge: Frame? = nil
local eggLabel: TextLabel? = nil
local eggShownType: string? = nil
local lastEggCount = -1

local function eggState(data: any): (number, number, boolean, string?)
	local eggs = data and data.Eggs
	if not eggs then
		return 0, 0, false, nil
	end
	local count = Config.Eggs.bagCount(eggs.Bag)
	local busy, ready = 0, false
	local now = workspace:GetServerTimeNow()
	for _, entry in eggs.Slots do
		busy += 1
		ready = ready or now >= entry.Ends
	end
	-- Ovo da vitrine: o inicial, senão o mais "alto" da bolsa, senão o que está chocando.
	local show: string? = if (eggs.Bag.Starter or 0) > 0 then "Starter" else nil
	if not show then
		for i = #Config.Eggs.List, 1, -1 do
			local id = Config.Eggs.List[i].Id
			if (eggs.Bag[id] or 0) > 0 then
				show = id
				break
			end
		end
	end
	if not show then
		for _, entry in eggs.Slots do
			show = entry.Type
			break
		end
	end
	return count, busy, ready, show
end

local function updateEggBag(data: any, previous: any)
	local bag = HudController.EggBag :: Frame?
	if not bag or not eggLabel or not eggBadge then
		return
	end
	local count, busy, ready, show = eggState(data)
	local visible = count > 0 or busy > 0
	eggLabel.Text = `{Locale.t("egg.bag")} x{count}`
	eggBadge.Visible = ready
	if show and show ~= eggShownType and HudController.EggIcon then
		eggShownType = show
		EggView.set(HudController.EggIcon, show)
	end
	if visible and not bag.Visible then
		bag.Visible = true
		if previous then
			Build.pop(bag, 0.35)
			Build.flash(bag, Theme.Gold, 0.4)
		end
	elseif not visible then
		bag.Visible = false
	elseif previous and lastEggCount >= 0 and count > lastEggCount then
		Build.pop(bag, 0.25)
		Build.flash(bag, Theme.Good, 0.3)
	end
	lastEggCount = count
end

function HudController.refreshEggBag()
	if StateController.data then
		updateEggBag(StateController.data, nil)
	end
end

local function foodTotal(data: any, typeId: string): number
	local n = 0
	for id, count in data.Food or {} do
		local item = Config.Food.ById[id]
		if item and item.Type == typeId then
			n += count
		end
	end
	return n
end

local function updateFood(data: any, previous: any)
	for typeId, chip in foodChips do
		local n = foodTotal(data, typeId)
		chip.Count.Text = tostring(n)
		chip.Count.TextColor3 = if n > 0 then Theme.Text else Theme.Bad
		if previous and n ~= chip.Last then
			Build.pop(chip.Frame, if n > chip.Last then 0.25 else -0.1)
			if n > chip.Last then
				Build.flash(chip.Frame, Theme.Good, 0.3)
			end
		end
		chip.Last = n
	end
end

local keyHints: { TextLabel } = {}
local function refreshHints()
	local keyboard = game:GetService("UserInputService").PreferredInput == Enum.PreferredInput.KeyboardAndMouse
	for _, hint in keyHints do
		hint.Visible = keyboard
	end
end

-- Botão redondo do menu do canto direito (Art "Slot" + ícone), com selo do atalho embaixo.
-- order: menor fica mais à esquerda.
function HudController.addMenuButton(name: string, icon: string, key: string?, order: number, onClick: () -> ()): ImageButton
	local button = Build.iconButton(icon, {
		Name = name, Size = UDim2.fromOffset(44, 44), LayoutOrder = order, Slot = true, Parent = menu,
	}, onClick)
	buttons[name] = button :: any
	if key then
		local hint = Build.text({
			Name="KeyHint", Size=UDim2.fromOffset(if #key==1 then 23 else 33,16), AnchorPoint=Vector2.new(0.5,0),
			Position=UDim2.new(0.5,0,1,-4), Text=key, TextColor3=Theme.Text, MaxTextSize=13,
			BackgroundTransparency=0, BackgroundColor3=Theme.BgDark, TextStrokeTransparency=1, ZIndex=3, Parent=button,
		})
		Build.corner(UDim.new(0,6)).Parent=hint
		Build.stroke(Theme.Stroke,1,.38).Parent=hint
		table.insert(keyHints, hint)
		refreshHints()
	end
	return button
end

function HudController.Init()
	gui = Build.new("ScreenGui", {
		Name = "HUD",
		ResetOnSpawn = false,
		DisplayOrder = 5,
		Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
	})
	-- Placa do jogador (canto superior esquerdo): Domador (nível + XP, preenchido pelo TalentController),
	-- Gold e comidas. Some na luta (o combate tem o próprio cabeçalho).
	local top = Build.new("Frame", {
		Name = "Top", Position = UDim2.fromOffset(10, 6), Size = UDim2.fromOffset(612, 72),
		BackgroundTransparency = 1, Parent = gui,
	})
	Art.frame("Panel", { Name = "Plate", ZIndex = 0, Parent = top }, 0.22)
	HudController.TamerSlot = Build.new("Frame", {
		Name = "Tamer", Position = UDim2.fromOffset(16, 8), Size = UDim2.fromOffset(210, 56),
		BackgroundTransparency = 1, Parent = top,
	})
	local function separator(x: number)
		Build.new("Frame", {
			Name = "Separator", Size = UDim2.fromOffset(2, 36), Position = UDim2.fromOffset(x, 18),
			BackgroundColor3 = Color3.fromRGB(205, 150, 50), BackgroundTransparency = 0.45, BorderSizePixel = 0, Parent = top,
		})
	end
	separator(238)
	goldPill = Build.new("Frame", {
		Name = "Gold", Position = UDim2.fromOffset(252, 14), Size = UDim2.fromOffset(118, 44),
		BackgroundTransparency = 1, Parent = top,
	})
	coin = Art.icon(CURRENCY, {
		Name = "Coin", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromOffset(42, 42), Parent = goldPill,
	}) :: any
	goldLabel = Build.text({
		Name="Value", Position=UDim2.fromOffset(48,4), Size=UDim2.fromOffset(70,36),
		Text="0", TextXAlignment=Enum.TextXAlignment.Left, TextColor3=Theme.Essence, MaxTextSize=24,
		TextStrokeTransparency=0.15, TextStrokeColor3=Color3.fromRGB(14,18,40), Parent=goldPill,
	})
	HudController.GoldTarget = coin
	separator(382)
	local foodRow = Build.new("Frame", {
		Name="Food", Size=UDim2.fromOffset(200,42), Position=UDim2.fromOffset(394,15),
		BackgroundTransparency=1, Parent=top,
	}, { Build.list(Enum.FillDirection.Horizontal,6) })
	for i, t in Config.Food.Types do
		local chip = Build.new("Frame", {
			Name=t.Id, Size=UDim2.fromOffset(62,42), LayoutOrder=i, BackgroundTransparency=1, Parent=foodRow,
		})
		Art.frame("Pill", { Name = "Skin", ZIndex = 0, ImageColor3 = t.Color:Lerp(Color3.new(1, 1, 1), 0.55), Parent = chip }, 0.16)
		Art.icon(t.Art, { Name="Icon", Size=UDim2.fromOffset(30,30), Position=UDim2.fromOffset(4,6), ZIndex=2, Parent=chip })
		local count = Build.text({
			Name="Count", Size=UDim2.fromOffset(22,26), Position=UDim2.fromOffset(34,8), Text="0",
			TextXAlignment=Enum.TextXAlignment.Left, MaxTextSize=18, TextStrokeTransparency=0.2, Parent=chip,
		})
		foodChips[t.Id]={ Frame=chip, Count=count, Last=0 }
	end
	-- Bolsa de ovos: total na bolsa + selo quando algum ovo está pronto; clicar abre a Bolsa.
	local bag = Build.new("Frame", {
		Name = "EggBag", Position = UDim2.fromOffset(16, 76), Size = UDim2.fromOffset(132, 50),
		BackgroundTransparency = 1, Visible = false, Parent = top,
	})
	Art.frame("Pill", { Name = "Skin", ZIndex = 0, ImageColor3 = Color3.fromRGB(190, 236, 255), Parent = bag }, 0.16)
	local eggView = EggView.viewport("Starter", { Name = "Egg", Position = UDim2.fromOffset(4, 1), Size = UDim2.fromOffset(48, 48), Parent = bag }, 1.2)
	eggLabel = Build.text({
		Name = "Label", Position = UDim2.fromOffset(54, 9), Size = UDim2.fromOffset(72, 30), Text = Locale.t("egg.bag") .. " x0",
		TextXAlignment = Enum.TextXAlignment.Left, MaxTextSize = 20, TextStrokeTransparency = 0.2, Parent = bag,
	})
	local badge = Build.new("Frame", {
		Name = "Ready", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -4, 0, 6), Size = UDim2.fromOffset(24, 24),
		BackgroundColor3 = Theme.Good, Visible = false, ZIndex = 4, Parent = bag,
	}, { Build.corner(UDim.new(1, 0)), Build.stroke(Color3.new(1, 1, 1), 2) })
	Build.text({ Size = UDim2.fromScale(1, 1), Text = "!", MaxTextSize = 20, ZIndex = 5, Parent = badge })
	eggBadge = badge
	local click = Build.new("TextButton", { Name = "Open", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", ZIndex = 6, Parent = bag })
	click.MouseEnter:Connect(function()
		Build.pop(bag, 0.06)
		Audio.play("UiHover", { volume = 0.4 })
	end)
	click.Activated:Connect(function()
		Audio.play("UiClick")
		Build.pop(bag, -0.08)
		local EggBagController = require(script.Parent.EggBagController) :: any
		EggBagController.open()
	end)
	HudController.EggBag = bag
	HudController.EggIcon = eggView
	-- Selo "pronto" pulsando e conferido sozinho (o tempo corre sem novo estado do servidor).
	task.spawn(function()
		while true do
			task.wait(1)
			if bag.Visible and StateController.data then
				local _, _, ready = eggState(StateController.data)
				badge.Visible = ready
			end
		end
	end)
	RunService.RenderStepped:Connect(function()
		if badge.Visible then
			Build.scaleOf(badge).Scale = 1 + math.abs(math.sin(os.clock() * 4)) * 0.18
		end
	end)
	local scale = Build.new("UIScale", { Name="Fit", Parent=top })

	-- Menu (canto superior direito): botões redondos com o atalho embaixo (só com teclado).
	menu = Build.new("Frame", {
		Name = "Menu", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 10),
		Size = UDim2.fromOffset(240, 56), BackgroundTransparency = 1, Parent = gui,
	}, { Build.list(Enum.FillDirection.Horizontal, 5, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Top) })
	local SettingsController = require(script.Parent.SettingsController) :: any
	HudController.addMenuButton("Settings", "Gear", "Tab", 100, function()
		SettingsController.open()
	end)
	local function arrange()
		local factor,y = Layout.top(gui.AbsoluteSize)
		scale.Scale = factor
		top.Visible = Players.LocalPlayer:GetAttribute("BattleTarget") == nil
		menu.Visible = top.Visible or gui.AbsoluteSize.X >= 980
		menu.Position = UDim2.new(1,-10,0,y)
	end
	Players.LocalPlayer:GetAttributeChangedSignal("BattleTarget"):Connect(arrange)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(arrange)
	arrange()
end

function HudController.Start()
	game:GetService("UserInputService"):GetPropertyChangedSignal("PreferredInput"):Connect(refreshHints)
	require(script.Parent.Parent.Lib.ForestGuide).start(gui)
	StateController.Changed:Connect(function(data, previous)
		updateGold(data, previous)
		updateFood(data, previous)
		updateEggBag(data, previous)
	end)
end

return HudController
