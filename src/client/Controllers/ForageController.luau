--!strict
-- Pontos de colheita (ForageService): fruto flutuante sobre a planta (ícone do tipo, balançando e
-- brilhando). Colheita é pessoal: depois de colher, o seu fruto some e o prompt desliga só para você
-- até a recarga acabar; então ele "brota" de novo com pop e brilho. Outros jogadores veem só o
-- farfalhar da planta.

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Juice = require(script.Parent.Parent.Lib.Juice)
local Audio = require(script.Parent.Parent.Lib.Audio)

local ForageController = {}

type Spot = { Part: BasePart, Billboard: BillboardGui, Icon: TextLabel, ReadyAt: number, Phase: number }
local spots: { [string]: Spot } = {}

local ICON = { Veg = "🥕", Sweet = "🍓", Meat = "🍖" }

local function setReady(spot: Spot, ready: boolean, animate: boolean)
	spot.Billboard.Enabled = ready
	local prompt = spot.Part:FindFirstChildOfClass("ProximityPrompt")
	if prompt then
		prompt.Enabled = ready
	end
	if ready and animate then
		local s = spot.Icon:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
		s.Parent = spot.Icon
		s.Scale = 0
		TweenService:Create(s, TweenInfo.new(0.6, Enum.EasingStyle.Elastic), { Scale = 1 }):Play()
		Juice.burst(spot.Part.Position, Color3.fromRGB(140, 230, 110), 8, "spark")
	end
end

local function add(part: Instance)
	if not part:IsA("BasePart") then
		return
	end
	local id = part:GetAttribute("ForageId") :: string?
	if not id or spots[id] then
		return
	end
	local foodType = (part:GetAttribute("FoodType") :: string?) or "Veg"
	local bb = Instance.new("BillboardGui")
	bb.Name = "Fruit"
	bb.Size = UDim2.fromScale(2.2, 2.2)
	bb.LightInfluence = 0
	bb.MaxDistance = 90
	bb.Adornee = part
	bb.Parent = part
	local icon = Instance.new("TextLabel")
	icon.BackgroundTransparency = 1
	icon.Size = UDim2.fromScale(1, 1)
	icon.Text = ICON[foodType] or "🍓"
	icon.TextScaled = true
	icon.Parent = bb
	spots[id] = { Part = part, Billboard = bb, Icon = icon, ReadyAt = 0, Phase = math.random() * 6 }
	part.Destroying:Connect(function()
		spots[id] = nil
	end)
end

function ForageController.harvested(id: string, readyAt: number)
	local spot = spots[id]
	if spot then
		spot.ReadyAt = readyAt
		setReady(spot, false, false)
	end
end

function ForageController.rustle(id: string)
	local spot = spots[id]
	if spot then
		Juice.burst(spot.Part.Position - Vector3.new(0, 1, 0), Color3.fromRGB(110, 180, 80), 6, "spark")
	end
end

function ForageController.Start()
	for _, p in CollectionService:GetTagged("ForageSpot") do
		add(p)
	end
	CollectionService:GetInstanceAddedSignal("ForageSpot"):Connect(add)
	RunService.PreRender:Connect(function()
		local t = os.clock()
		local now = workspace:GetServerTimeNow()
		for _, spot in spots do
			if spot.ReadyAt > 0 and now >= spot.ReadyAt then
				spot.ReadyAt = 0
				setReady(spot, true, true)
				Audio.playAt("Sparkle", spot.Part.Position, { volume = 0.4 })
			end
			if spot.Billboard.Enabled then
				spot.Billboard.StudsOffsetWorldSpace = Vector3.new(0, math.sin(t * 2 + spot.Phase) * 0.3, 0)
				spot.Icon.Rotation = math.sin(t * 1.5 + spot.Phase) * 10
			end
		end
	end)
	local _ = Config
end

return ForageController
