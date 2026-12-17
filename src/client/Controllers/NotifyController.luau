--!strict
-- Toasts no topo: entram deslizando com overshoot, empilham (máx. 4) e somem sozinhos.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Net = require(Shared.Net)
local Locale = require(Shared.Locale)
local Theme = require(script.Parent.Parent.UI.Theme)
local Build = require(script.Parent.Parent.UI.Build)
local Audio = require(script.Parent.Parent.Lib.Audio)

local NotifyController = {}

local container: Frame
local COLORS = {
	info = Theme.Info,
	success = Theme.Good,
	error = Theme.Bad,
	reward = Theme.Gold,
}
local SOUNDS = {
	info = "Notify",
	success = "Notify",
	error = "Error",
	reward = "Sparkle",
}
local lastText, lastTime = "", 0

function NotifyController.show(text: string, kind: string?)
	local k = kind or "info"
	-- Evita spam do mesmo texto.
	if text == lastText and os.clock() - lastTime < 0.6 then
		return
	end
	lastText, lastTime = text, os.clock()

	local color = COLORS[k] or Theme.Info
	local toast = Build.new("Frame", {
		Name = "Toast",
		Size = UDim2.fromOffset(330, 40),
		BackgroundColor3 = Color3.new(1, 1, 1),
		LayoutOrder = -math.floor(os.clock() * 100),
		Parent = container,
	}, {
		Build.corner(UDim.new(0, 10)),
		Build.gradient(Color3.fromRGB(36,50,75),Color3.fromRGB(14,22,38)),
		Build.stroke(color, 1.4, 0.12),
		Build.new("UISizeConstraint", { MaxSize = Vector2.new(330, 40) }),
	})
	toast.Size = UDim2.new(1, 0, 0, 40)
	Build.text({
		Size = UDim2.new(1, -24, 1, -10),
		Position = UDim2.fromOffset(12, 5),
		Text = text,
		MaxTextSize = 17,
		Parent = toast,
	})
	local scale = Build.scaleOf(toast)
	scale.Scale = 0.86
	TweenService:Create(scale, Theme.Ease.Pop, { Scale = 1 }):Play()
	Audio.play(SOUNDS[k] or "Notify")

	local toasts = {}
	for _, c in container:GetChildren() do
		if c:IsA("Frame") then
			table.insert(toasts, c)
		end
	end
	if #toasts > (if container.AbsoluteSize.X < 270 then 1 else 2) then
		table.sort(toasts, function(a, b)
			return a.LayoutOrder > b.LayoutOrder
		end)
		toasts[1]:Destroy()
	end

	task.delay(2.6, function()
		if toast.Parent then
			local t = TweenService:Create(scale, Theme.Ease.In, { Scale = 0 })
			t.Completed:Once(function()
				toast:Destroy()
			end)
			t:Play()
		end
	end)
end

function NotifyController.Init()
	local gui = Build.new("ScreenGui", {
		Name = "Notifications",
		ResetOnSpawn = false,
		DisplayOrder = 30,
		Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
	})
	container = Build.new("Frame", {
		Name = "Stack",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 70),
		Size = UDim2.new(.33, 0, 0, 130),
		BackgroundTransparency = 1,
		Parent = gui,
	}, { Build.list(Enum.FillDirection.Vertical, 6, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Top) })
	local function fit()
		local size = gui.AbsoluteSize
		local tiny = size.X < 540
		local fight = Players.LocalPlayer:GetAttribute("BattleTarget") ~= nil
		container.Size = UDim2.fromOffset(if tiny then math.min(size.X-28,260) else math.clamp(size.X*.32,208,330), 130)
		if size.Y < 460 then
			container.Size = UDim2.fromOffset(226, 46)
			container.Position = if fight then UDim2.new(.5,113,0,86) else UDim2.new(1,-14,0,62)
			return
		end
		container.Position = UDim2.new(1,-14,0,if tiny then (if fight then 169 else 143) elseif fight and size.X<900 then 92 else 70)
	end
	Players.LocalPlayer:GetAttributeChangedSignal("BattleTarget"):Connect(fit)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
end

function NotifyController.Start()
	Net.event("Notify").OnClientEvent:Connect(function(key: string, args, kind: string)
		NotifyController.show(Locale.t(key, args), kind)
	end)
end

return NotifyController
