--!strict
-- Preenchimento radial (relógio): fatia de círculo que cresce no sentido horário a partir das 12 h.
-- Usado na recarga dos poderes (sombra que some girando) e no anel da Energia Rúnica (Despertar).
-- Técnica: duas metades com ClipsDescendants; em cada uma, um círculo inteiro com UIGradient de
-- borda dura (metade opaca, metade transparente) girado até o ângulo.
local Build = require(script.Parent.Build)

local Radial = {}

export type Fill = { Root: Frame, Set: (number) -> (), Color: (Color3) -> () }

local OPAQUE_LEFT = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(.5, 0),
	NumberSequenceKeypoint.new(.501, 1), NumberSequenceKeypoint.new(1, 1),
})
local OPAQUE_RIGHT = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(.499, 1),
	NumberSequenceKeypoint.new(.5, 0), NumberSequenceKeypoint.new(1, 0),
})

-- transparency: transparência do disco inteiro (a fatia herda). z: ZIndex.
function Radial.new(parent: GuiObject, color: Color3, transparency: number, z: number): Fill
	local root = Build.new("Frame", {
		Name = "Radial", AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(.5, .5),
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = z, Parent = parent,
	})
	local discs: { Frame } = {}
	local function half(x: number, discX: number, sequence: NumberSequence): (Frame, UIGradient)
		local clip = Build.new("Frame", {
			Name = "Half", Position = UDim2.fromScale(x, 0), Size = UDim2.fromScale(.5, 1),
			BackgroundTransparency = 1, ClipsDescendants = true, ZIndex = z, Parent = root,
		})
		local disc = Build.new("Frame", {
			Name = "Disc", Position = UDim2.fromScale(discX, 0), Size = UDim2.fromScale(2, 1),
			BackgroundColor3 = color, BackgroundTransparency = transparency, BorderSizePixel = 0, ZIndex = z, Parent = clip,
		}, { Build.corner(UDim.new(1, 0)) })
		local gradient = Build.new("UIGradient", { Transparency = sequence, Parent = disc })
		table.insert(discs, disc)
		return clip, gradient
	end
	local right, rightGradient = half(.5, -1, OPAQUE_LEFT)
	local left, leftGradient = half(0, 0, OPAQUE_RIGHT)
	local last = -1
	local function set(fraction: number)
		local f = math.clamp(fraction, 0, 1)
		if math.abs(f - last) < .002 then return end
		last = f
		local angle = f * 360
		root.Visible = f > 0
		right.Visible = f > 0
		rightGradient.Rotation = math.min(angle, 180)
		left.Visible = f > .5
		leftGradient.Rotation = math.max(angle - 180, 0)
	end
	local function recolor(c: Color3)
		for _, d in discs do d.BackgroundColor3 = c end
	end
	set(0)
	return { Root = root, Set = set, Color = recolor }
end

return Radial
