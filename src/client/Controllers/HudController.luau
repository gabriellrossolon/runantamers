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
local StateController = require(script.Parent.StateController)

local HudController = {}

local gui: ScreenGui
local goldPill: Frame
local goldLabel: TextLabel
local coin: Frame
local foodChips: { [string]: { Frame: Frame, Count: TextLabel, Last: number } } = {}
local buttons: { [string]: TextButton } = {}
local shownGold = 0
local pendingFly = 0 -- ouro "em voo" (moedas) ainda não somado ao contador

HudController.GoldTarget = nil :: GuiObject?

-- Moeda de ouro desenhada (não depende de emoji).
function HudController.coin(size: number, parent: Instance?): Frame
	local c = Build.new("Frame", {
		Name = "Coin",
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Parent = parent,
	}, {
		Build.corner(UDim.new(1, 0)),
		Build.gradient(Color3.fromRGB(255, 232, 120), Color3.fromRGB(225, 150, 30), 45),
		Build.stroke(Color3.fromRGB(150, 90, 20), math.max(2, size / 14)),
	})
	local inner = Build.new("Frame", {
		Name = "Inner",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.62, 0.62),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Parent = c,
	}, {
		Build.corner(UDim.new(1, 0)),
		Build.gradient(Color3.fromRGB(235, 160, 35), Color3.fromRGB(255, 215, 95), 45),
		Build.stroke(Color3.fromRGB(190, 115, 20), math.max(1.5, size / 22)),
	})
	Build.text({
		Size = UDim2.fromScale(1, 1),
		Text = "★",
		TextColor3 = Color3.fromRGB(150, 85, 15),
		TextStrokeTransparency = 1,
		MaxTextSize = math.floor(size * 0.46),
		Parent = inner,
	})
	Build.new("Frame", {
		Name = "Shine",
		Position = UDim2.fromScale(0.18, 0.12),
		Size = UDim2.fromScale(0.22, 0.22),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.25,
		Parent = c,
	}, { Build.corner(UDim.new(1, 0)) })
	return c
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
				floatText(`+{Format.number(delta)}`, Theme.Gold)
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

function HudController.Init()
	gui = Build.new("ScreenGui", {
		Name = "HUD",
		ResetOnSpawn = false,
		DisplayOrder = 5,
		Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
	})
	-- Uma faixa de recursos durante a exploração. O combate tem seu próprio cabeçalho.
	local top = Build.new("Frame", {
		Name = "Top", Position = UDim2.fromOffset(16, 14), Size = UDim2.fromOffset(336, 48),
		BackgroundColor3 = Color3.fromRGB(14,22,38), BackgroundTransparency = .06, Parent = gui,
	}, { Build.corner(), Build.stroke(Color3.fromRGB(111,134,164), 1.3, .22) })
	goldPill = Build.new("Frame", {
		Name = "Gold", Position = UDim2.fromOffset(6,4), Size = UDim2.fromOffset(113,40),
		BackgroundTransparency = 1, Parent = top,
	})
	coin = HudController.coin(34, goldPill)
	coin.AnchorPoint = Vector2.new(0,.5)
	coin.Position = UDim2.fromScale(0,.5)
	goldLabel = Build.text({
		Name="Value", Position=UDim2.fromOffset(41,2), Size=UDim2.fromOffset(70,36),
		Text="0", TextXAlignment=Enum.TextXAlignment.Left, TextColor3=Theme.Gold, MaxTextSize=23, Parent=goldPill,
	})
	HudController.GoldTarget = coin
	Build.new("Frame", {
		Name="Separator", Size=UDim2.fromOffset(1,26), Position=UDim2.fromOffset(123,11),
		BackgroundColor3=Color3.fromRGB(79,99,128), BorderSizePixel=0, Parent=top,
	})
	local foodRow = Build.new("Frame", {
		Name="Food", Size=UDim2.fromOffset(201,40), Position=UDim2.fromOffset(131,4),
		BackgroundTransparency=1, Parent=top,
	}, { Build.list(Enum.FillDirection.Horizontal,3) })
	for i, t in Config.Food.Types do
		local chip = Build.new("Frame", {
			Name=t.Id, Size=UDim2.fromOffset(65,34), LayoutOrder=i, BackgroundTransparency=1, Parent=foodRow,
		})
		Build.text({ Size=UDim2.fromOffset(27,30), Position=UDim2.fromOffset(1,2), Text=t.Icon, MaxTextSize=21, Parent=chip })
		local count = Build.text({
			Name="Count", Size=UDim2.fromOffset(34,28), Position=UDim2.fromOffset(30,3), Text="0",
			TextXAlignment=Enum.TextXAlignment.Left, MaxTextSize=18, Parent=chip,
		})
		foodChips[t.Id]={ Frame=chip, Count=count, Last=0 }
	end
	local scale = Build.new("UIScale", { Name="Fit", Parent=top })
	local function fit()
		scale.Scale=math.clamp((gui.AbsoluteSize.X - 84)/336, .65, 1)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
	local function updateTop()
		top.Visible = Players.LocalPlayer:GetAttribute("BattleTarget") == nil
	end
	Players.LocalPlayer:GetAttributeChangedSignal("BattleTarget"):Connect(updateTop)
	updateTop()
	-- Brilho correndo na moeda.
	local shine = coin:FindFirstChild("Shine") :: Frame
	RunService.PreRender:Connect(function()
		local t = os.clock()
		shine.BackgroundTransparency = 0.25 + (math.sin(t * 3) + 1) * 0.2
	end)

	local SettingsController = require(script.Parent.SettingsController) :: any
	local settings = Build.button({
		Name="Settings", Size=UDim2.fromOffset(46,46), AnchorPoint=Vector2.new(1,0),
		Position=UDim2.new(1,-12,0,12), Text="⚙", TextSize=26, Parent=gui, Color=Color3.fromRGB(37,51,74),
	},function() SettingsController.open() end)
	buttons.Settings=settings
	local function arrange()
		settings.Visible=Players.LocalPlayer:GetAttribute("BattleTarget")==nil or gui.AbsoluteSize.X>=540
	end
	Players.LocalPlayer:GetAttributeChangedSignal("BattleTarget"):Connect(arrange)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(arrange)
	arrange()
end

function HudController.Start()
	StateController.Changed:Connect(function(data, previous)
		updateGold(data, previous)
		updateFood(data, previous)
	end)
end

return HudController
