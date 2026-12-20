--!strict
-- Construtor de UI + componentes com juice embutido (hover, press, click sfx, pop).
-- Build.new("Frame", {Name = "X", Size = ...}, {filhos})

local TweenService = game:GetService("TweenService")

local Theme = require(script.Parent.Theme)
local Audio = require(script.Parent.Parent.Lib.Audio)
local Art = require(script.Parent.Art)

local Build = {}

function Build.new(className: string, props: { [string]: any }?, children: { Instance }?): any
	local inst = Instance.new(className)
	local parent = nil
	if props then
		for k, v in props do
			if k == "Parent" then
				parent = v
			else
				(inst :: any)[k] = v
			end
		end
	end
	if children then
		for _, child in children do
			child.Parent = inst
		end
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

function Build.corner(radius: UDim?): UICorner
	return Build.new("UICorner", { CornerRadius = radius or Theme.Corner })
end

function Build.stroke(color: Color3?, thickness: number?, transparency: number?): UIStroke
	return Build.new("UIStroke", {
		Color = color or Theme.Stroke,
		Thickness = thickness or 2,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

function Build.padding(px: number): UIPadding
	local u = UDim.new(0, px)
	return Build.new("UIPadding", { PaddingTop = u, PaddingBottom = u, PaddingLeft = u, PaddingRight = u })
end

function Build.gradient(top: Color3, bottom: Color3, rotation: number?): UIGradient
	return Build.new("UIGradient", { Color = ColorSequence.new(top, bottom), Rotation = rotation or 90 })
end

function Build.list(direction: Enum.FillDirection?, padding: number?, hAlign: Enum.HorizontalAlignment?, vAlign: Enum.VerticalAlignment?): UIListLayout
	return Build.new("UIListLayout", {
		FillDirection = direction or Enum.FillDirection.Vertical,
		Padding = UDim.new(0, padding or 6),
		HorizontalAlignment = hAlign or Enum.HorizontalAlignment.Center,
		VerticalAlignment = vAlign or Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
	})
end

function Build.text(props: { [string]: any }): TextLabel
	local defaults: { [string]: any } = {
		BackgroundTransparency = 1,
		Font = Theme.Font,
		TextColor3 = Theme.Text,
		TextScaled = true,
		TextStrokeTransparency = 0.6,
		TextStrokeColor3 = Color3.new(0, 0, 0),
	}
	for k, v in props do
		if k ~= "MaxTextSize" then
			defaults[k] = v
		end
	end
	local label = Build.new("TextLabel", defaults)
	Build.new("UITextSizeConstraint", { MaxTextSize = props.MaxTextSize or 40, Parent = label })
	return label
end

-- Escala animável sem mexer em Size (UIScale dedicado).
function Build.scaleOf(gui: GuiObject): UIScale
	local s = gui:FindFirstChild("JuiceScale") :: UIScale?
	if not s then
		s = Build.new("UIScale", { Name = "JuiceScale", Parent = gui })
	end
	return s :: UIScale
end

-- "Pop": cresce e volta com overshoot.
function Build.pop(gui: GuiObject, amount: number?)
	local s = Build.scaleOf(gui)
	s.Scale = 1 + (amount or 0.18)
	TweenService:Create(s, Theme.Ease.Elastic, { Scale = 1 }):Play()
end

-- Tremida horizontal (erro/negado).
function Build.shake(gui: GuiObject, strength: number?)
	local origin = gui:GetAttribute("ShakeOrigin") :: UDim2?
	if not origin then
		origin = gui.Position
		gui:SetAttribute("ShakeOrigin", origin)
	end
	local o = origin :: UDim2
	local px = strength or 8
	task.spawn(function()
		for i = 1, 6 do
			local dir = if i % 2 == 0 then 1 else -1
			gui.Position = o + UDim2.fromOffset(dir * px * (1 - i / 7), 0)
			task.wait(0.03)
		end
		gui.Position = o
	end)
end

-- Flash de cor no fundo de um GuiObject.
function Build.flash(gui: GuiObject, color: Color3, duration: number?)
	local overlay = Build.new("Frame", {
		Name = "Flash",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = color,
		BackgroundTransparency = 0.35,
		ZIndex = gui.ZIndex + 5,
		Parent = gui,
	}, { Build.corner(Theme.Corner) })
	local t = TweenService:Create(overlay, TweenInfo.new(duration or 0.35, Enum.EasingStyle.Quad), { BackgroundTransparency = 1 })
	t.Completed:Once(function()
		overlay:Destroy()
	end)
	t:Play()
end

export type ButtonOptions = {
	Name: string?,
	Text: string?,
	Color: Color3?,
	Size: UDim2?,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	LayoutOrder: number?,
	TextSize: number?,
	Parent: Instance?,
	Silent: boolean?,
}

-- Botão com juice: hover cresce, press amassa, solta com elástico, som de clique.
function Build.button(opts: ButtonOptions, onClick: (() -> ())?): TextButton
	local color = opts.Color or Theme.Info
	local button = Build.new("TextButton", {
		Name = opts.Name or "Button",
		Size = opts.Size or UDim2.fromOffset(140, 48),
		Position = opts.Position or UDim2.new(),
		AnchorPoint = opts.AnchorPoint or Vector2.zero,
		LayoutOrder = opts.LayoutOrder or 0,
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Text = opts.Text or "",
		Font = Theme.Font,
		TextColor3 = Theme.Text,
		TextScaled = true,
		TextStrokeTransparency = 0.4,
	}, {
		Build.new("UITextSizeConstraint", { MaxTextSize = opts.TextSize or 26 }),
	}) :: TextButton
	-- Moldura de gema (Config.UiArt): fica atrás do texto; os cantos acompanham a altura do botão.
	local skin = Art.frame(Art.buttonFrame(color), { Name = "Skin", ZIndex = 0, Parent = button })
	local function fitSkin()
		skin.SliceScale = math.max(button.AbsoluteSize.Y, 8) / 224
	end
	button:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitSkin)
	fitSkin()
	button:SetAttribute("BaseColor", color)
	-- UIGradient também tinge o texto do próprio botão; o texto real fica num label filho
	-- que espelha button.Text (quem faz button.Text = ... continua funcionando).
	button.TextTransparency = 1
	button.TextStrokeTransparency = 1
	local label = Build.new("TextLabel", {
		Name = "Label",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = button.Text,
		Font = Theme.Font,
		TextColor3 = Theme.Text,
		TextScaled = true,
		TextStrokeTransparency = 0.15,
		TextStrokeColor3 = Color3.fromRGB(14, 18, 40),
		ZIndex = 2,
		Parent = button,
	}, {
		Build.new("UITextSizeConstraint", { MaxTextSize = opts.TextSize or 26 }),
		-- Texto dentro da face da gema (fora do aro).
		Build.new("UIPadding", {
			PaddingLeft = UDim.new(0.08, 0), PaddingRight = UDim.new(0.08, 0),
			PaddingTop = UDim.new(0.17, 0), PaddingBottom = UDim.new(0.22, 0),
		}),
	})
	button:GetPropertyChangedSignal("Text"):Connect(function()
		label.Text = button.Text
	end)
	local scale = Build.scaleOf(button)

	button.MouseEnter:Connect(function()
		if button:GetAttribute("Disabled") then
			return
		end
		TweenService:Create(scale, Theme.Ease.Quick, { Scale = 1.06 }):Play()
		if not opts.Silent then
			Audio.play("UiHover")
		end
	end)
	button.MouseLeave:Connect(function()
		TweenService:Create(scale, Theme.Ease.Quick, { Scale = 1 }):Play()
	end)
	button.MouseButton1Down:Connect(function()
		TweenService:Create(scale, Theme.Ease.Quick, { Scale = 0.9 }):Play()
	end)
	button.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			TweenService:Create(scale, Theme.Ease.Elastic, { Scale = 1 }):Play()
		end
	end)
	button.Activated:Connect(function()
		if button:GetAttribute("Disabled") then
			Build.shake(button, 5)
			Audio.play("Error", { volume = 0.6 })
			return
		end
		if not opts.Silent then
			Audio.play("UiClick")
		end
		if onClick then
			onClick()
		end
	end)
	if opts.Parent then
		button.Parent = opts.Parent
	end
	return button
end

-- Botão só com ícone (Config.UiArt), com o mesmo juice dos botões: cresce no hover, afunda no
-- clique, volta elástico. opts.Slot = true põe o aro redondo dourado atrás.
function Build.iconButton(icon: string, opts: ButtonOptions & { Slot: boolean? }, onClick: (() -> ())?): ImageButton
	local button = Build.new("ImageButton", {
		Name = opts.Name or icon,
		Size = opts.Size or UDim2.fromOffset(48, 48),
		Position = opts.Position or UDim2.new(),
		AnchorPoint = opts.AnchorPoint or Vector2.zero,
		LayoutOrder = opts.LayoutOrder or 0,
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Image = "",
	}) :: ImageButton
	if opts.Slot then
		Art.frame("Slot", { Name = "Slot", ZIndex = 0, Parent = button })
		Art.icon(icon, {
			Name = "Icon", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.62, 0.62), ZIndex = 1, Parent = button,
		})
	else
		Art.icon(icon, { Name = "Icon", Size = UDim2.fromScale(1, 1), ZIndex = 1, Parent = button })
	end
	local scale = Build.scaleOf(button)
	button.MouseEnter:Connect(function()
		TweenService:Create(scale, Theme.Ease.Quick, { Scale = 1.1 }):Play()
		if not opts.Silent then
			Audio.play("UiHover")
		end
	end)
	button.MouseLeave:Connect(function()
		TweenService:Create(scale, Theme.Ease.Quick, { Scale = 1 }):Play()
	end)
	button.MouseButton1Down:Connect(function()
		TweenService:Create(scale, Theme.Ease.Quick, { Scale = 0.88 }):Play()
	end)
	button.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			TweenService:Create(scale, Theme.Ease.Elastic, { Scale = 1 }):Play()
		end
	end)
	button.Activated:Connect(function()
		Audio.play("UiClick")
		if onClick then
			onClick()
		end
	end)
	if opts.Parent then
		button.Parent = opts.Parent
	end
	return button
end

-- Recolore um botão (ex.: habilitado/desabilitado/estado).
function Build.setButtonColor(button: GuiObject, color: Color3)
	local skin = button:FindFirstChild("Skin")
	if skin and skin:IsA("ImageLabel") then
		Art.setFrame(skin, Art.buttonFrame(color), skin.SliceScale)
		return
	end
	local h, s, v = color:ToHSV()
	local gradient = button:FindFirstChildOfClass("UIGradient")
	if gradient then
		gradient.Color = ColorSequence.new(color, Color3.fromHSV(h, s, v * 0.72))
	end
end

function Build.setDisabled(button: GuiObject, disabled: boolean)
	button:SetAttribute("Disabled", disabled)
	local base = (button:GetAttribute("BaseColor") :: Color3?) or Theme.Info
	Build.setButtonColor(button, if disabled then Theme.Locked else base)
	local label = button:FindFirstChild("Label")
	if label and label:IsA("TextLabel") then
		-- Cor apagada em vez de transparência: com o contorno opaco, texto transparente fica borrado.
		label.TextTransparency = 0
		label.TextColor3 = if disabled then Color3.fromRGB(196, 200, 214) else Theme.Text
	end
end

-- Conta de um valor a outro (rolagem de número).
function Build.countTo(label: TextLabel, from: number, to: number, duration: number, format: (number) -> string)
	local token = (label:GetAttribute("CountToken") :: number? or 0) + 1
	label:SetAttribute("CountToken", token)
	local start = os.clock()
	task.spawn(function()
		while true do
			if label:GetAttribute("CountToken") ~= token then
				return
			end
			local a = math.clamp((os.clock() - start) / duration, 0, 1)
			local eased = 1 - (1 - a) ^ 3
			label.Text = format(from + (to - from) * eased)
			if a >= 1 then
				return
			end
			task.wait()
		end
	end)
end

return Build
