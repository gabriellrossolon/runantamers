--!strict
-- Painel modal com título, botão fechar e animação de abrir/fechar (escala elástica + fade).
-- Só um painel aberto por vez.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Locale = require(Shared.Locale)
local Signal = require(Shared.Util.Signal)
local Theme = require(script.Parent.Theme)
local Build = require(script.Parent.Build)
local Audio = require(script.Parent.Parent.Lib.Audio)
local Art = require(script.Parent.Art)

export type Panel = {
	Name: string,
	Gui: ScreenGui,
	Root: CanvasGroup,
	Body: Frame,
	Title: TextLabel,
	IsOpen: boolean,
	Opened: any,
	Closed: any,
	open: (self: Panel) -> (),
	close: (self: Panel) -> (),
	toggle: (self: Panel) -> (),
}

local PanelLib = {}
local current: Panel? = nil

local Panel = {}
Panel.__index = Panel

function PanelLib.new(name: string, titleKey: string, size: Vector2): Panel
	local gui = Build.new("ScreenGui", {
		Name = name,
		ResetOnSpawn = false,
		DisplayOrder = 10,
		Enabled = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
	})
	gui:SetAttribute("NeedsCursor", true) -- CameraController libera o mouse enquanto aberto
	local root = Build.new("CanvasGroup", {
		Name = "Root",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.fromOffset(size.X, size.Y),
		BackgroundTransparency = 1,
		Parent = gui,
	}, {
		Build.new("UISizeConstraint", { MaxSize = Vector2.new(size.X, size.Y) }),
	})
	-- Moldura da janela (Config.UiArt "Panel", 9-slice): aro dourado facetado e miolo azul-noite.
	Art.frame("Panel", { Name = "Bg", ZIndex = 0, Parent = root }, 0.42)
	-- Responsivo: em telas estreitas o painel ocupa quase toda a largura.
	root.Size = UDim2.new(0.94, 0, 0.82, 0)

	local header = Build.new("Frame", {
		Name = "Header",
		Position = UDim2.fromOffset(10, 10),
		Size = UDim2.new(1, -20, 0, 58),
		BackgroundTransparency = 1,
		Parent = root,
	})
	Art.frame("Header", { Name = "Plate", ZIndex = 0, Parent = header }, 0.36)
	local title = Build.text({
		Name = "Title",
		Size = UDim2.new(1, -150, 1, -16),
		Position = UDim2.fromOffset(34, 8),
		Text = Locale.t(titleKey),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.Gold,
		MaxTextSize = 34,
		Parent = header,
	})
	local body = Build.new("Frame", {
		Name = "Body",
		Position = UDim2.fromOffset(10, 68),
		Size = UDim2.new(1, -20, 1, -78),
		BackgroundTransparency = 1,
		Parent = root,
	}, { Build.padding(14) })

	local self = setmetatable({
		Name = name,
		Gui = gui,
		Root = root,
		Body = body,
		Title = title,
		IsOpen = false,
		Opened = Signal.new(),
		Closed = Signal.new(),
	}, Panel) :: any

	Build.iconButton("Close", {
		Name = "Close",
		Size = UDim2.fromOffset(46, 46),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -8, 0.5, 0),
		Parent = header,
		Silent = true,
	}, function()
		self:close()
	end)

	Locale.Changed:Connect(function()
		title.Text = Locale.t(titleKey)
	end)
	return self
end

function Panel.open(self: Panel)
	if self.IsOpen then
		return
	end
	if current and current ~= self then
		current:close()
	end
	current = self
	self.IsOpen = true
	self.Gui.Enabled = true
	local scale = Build.scaleOf(self.Root)
	scale.Scale = 0.7
	self.Root.GroupTransparency = 1
	TweenService:Create(scale, Theme.Ease.Pop, { Scale = 1 }):Play()
	TweenService:Create(self.Root, Theme.Ease.Smooth, { GroupTransparency = 0 }):Play()
	Audio.play("PanelOpen")
	self.Opened:Fire()
end

function Panel.close(self: Panel)
	if not self.IsOpen then
		return
	end
	self.IsOpen = false
	if current == self then
		current = nil
	end
	GuiService.SelectedObject = nil
	local scale = Build.scaleOf(self.Root)
	local t = TweenService:Create(scale, Theme.Ease.In, { Scale = 0.8 })
	TweenService:Create(self.Root, Theme.Ease.Quick, { GroupTransparency = 1 }):Play()
	t.Completed:Once(function()
		if not self.IsOpen then
			self.Gui.Enabled = false
		end
	end)
	t:Play()
	Audio.play("PanelClose")
	self.Closed:Fire()
end

function Panel.toggle(self: Panel)
	if self.IsOpen then
		self:close()
	else
		self:open()
	end
end

function PanelLib.closeAll()
	if current then
		current:close()
	end
end

return PanelLib
