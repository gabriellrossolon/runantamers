--!strict
-- Toasts no topo: entram deslizando com overshoot, empilham (máx. 4) e somem sozinhos.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Net = require(Shared.Net)
local Locale = require(Shared.Locale)
local Theme = require(script.Parent.Parent.UI.Theme)
local Build = require(script.Parent.Parent.UI.Build)
local Layout = require(script.Parent.Parent.UI.HudLayout)
local Art = require(script.Parent.Parent.UI.Art)
local Audio = require(script.Parent.Parent.Lib.Audio)

local NotifyController = {}

local container: Frame
local COLORS = {
	info = Theme.Info,
	success = Theme.Good,
	error = Theme.Bad,
	reward = Theme.Gold,
}
local ICONS = {
	info = "Bubble",
	success = "Check",
	error = "Close",
	reward = "Sparkle",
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
		Size = UDim2.fromOffset(330, 42),
		BackgroundTransparency = 1,
		LayoutOrder = -math.floor(os.clock() * 100),
		Parent = container,
	}, {
		Build.new("UISizeConstraint", { MaxSize = Vector2.new(330, 42) }),
	})
	toast.Size = UDim2.new(1, 0, 0, 42)
	-- Plaquinha (arte do lote 1) tingida pelo tipo do aviso, com o ícone do tipo.
	Art.frame("Pill", { Name = "Skin", ZIndex = 0, ImageColor3 = color:Lerp(Color3.new(1, 1, 1), 0.5), Parent = toast }, 0.2)
	Art.icon(ICONS[k] or "Bubble", {
		Name = "Icon", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 8, 0.5, 0),
		Size = UDim2.fromOffset(28, 28), ZIndex = 2, Parent = toast,
	})
	Build.text({
		Size = UDim2.new(1, -54, 1, -12),
		Position = UDim2.fromOffset(40, 6),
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
		local tiny = size.X < 610
		local target = Players.LocalPlayer:GetAttribute("BattleTarget")
		local fight = target ~= nil
		local _,_,top = Layout.top(size)
		local y = top+4
		if fight then
			y = if size.X<540 then 249 elseif size.X<980 then 14+110*math.clamp(size.Y/570,.74,1.06) else 66
		elseif size.X<540 then
			y += 118
		end
		local width = if tiny or size.Y<460 then math.min(size.X-28,244) else math.clamp(size.X*.32,208,330)
		local right = 12
		if string.sub(tostring(target),1,6) == "Dummy_" then
			right = math.ceil(268*Layout.trainingScale(size))+20
			if size.X<540 then
				y = 22+110*math.clamp((size.X-32)/408,.74,1.06)+117*Layout.trainingScale(size)
				width = size.X-right-10
			else
				width = math.min(width, math.max(140,size.X-right-210))
				y = math.max(y,132)
			end
		end
		container.Size = UDim2.fromOffset(width,94)
		container.Position = UDim2.new(1,-right,0,y)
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
