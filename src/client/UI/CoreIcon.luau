--!strict
-- Ícone do Núcleo Rúnico (material do Laboratório), desenhado só com UI: brilho rosa atrás,
-- losango com gradiente magenta→ciano, aro claro e reflexo. Sem imagem própria (troca fácil depois).
--   CoreIcon.new(props)  Frame quadrado; props = Size/Position/AnchorPoint/Parent/LayoutOrder/ZIndex.

local Build = require(script.Parent.Build)

local CoreIcon = {}

local GLOW = "rbxassetid://70376639194265" -- mesmo "glow" do Juice.PFX

function CoreIcon.new(props: { [string]: any }): Frame
	local z = props.ZIndex or 1
	local base: { [string]: any } = { Name = "CoreIcon", BackgroundTransparency = 1, Size = UDim2.fromOffset(24, 24) }
	for k, v in props do
		if k ~= "ZIndex" then base[k] = v end
	end
	local root = Build.new("Frame", base, { Build.new("UIAspectRatioConstraint", {}) }) :: Frame
	Build.new("ImageLabel", { Name = "Glow", Image = GLOW, ImageColor3 = Color3.fromRGB(255, 90, 220), ImageTransparency = 0.25,
		BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1.9, 1.9), ZIndex = z, Parent = root })
	local gem = Build.new("Frame", { Name = "Gem", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.64, 0.64), Rotation = 45, BackgroundColor3 = Color3.new(1, 1, 1), ZIndex = z + 1, Parent = root }, {
		Build.corner(UDim.new(0.18, 0)),
		Build.new("UIStroke", { Color = Color3.fromRGB(255, 235, 255), Thickness = 1.5, Transparency = 0.1 }),
		Build.new("UIGradient", { Rotation = 90, Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 120, 235)),
			ColorSequenceKeypoint.new(0.55, Color3.fromRGB(170, 70, 230)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(80, 210, 255)),
		}) }),
	})
	-- Núcleo claro no meio + reflexo.
	Build.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.38, 0.38),
		BackgroundColor3 = Color3.fromRGB(255, 245, 255), BackgroundTransparency = 0.15, ZIndex = z + 2, Parent = gem }, { Build.corner(UDim.new(1, 0)) })
	Build.new("Frame", { Position = UDim2.fromScale(0.14, 0.14), Size = UDim2.fromScale(0.22, 0.22),
		BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.35, ZIndex = z + 3, Parent = gem }, { Build.corner(UDim.new(1, 0)) })
	return root
end

return CoreIcon
