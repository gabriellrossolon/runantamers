--!strict
-- Tokens visuais: fantasia medieval aconchegante (azul-noite + ouro + cores de raridade).

local rgb = Color3.fromRGB

return {
	Font = Enum.Font.FredokaOne,
	FontBody = Enum.Font.GothamBold,

	Bg = rgb(28, 30, 54),
	BgLight = rgb(44, 48, 82),
	BgDark = rgb(18, 19, 36),
	Stroke = rgb(255, 214, 120),
	StrokeSoft = rgb(90, 96, 150),
	Text = rgb(255, 250, 235),
	TextDim = rgb(185, 185, 215),

	Gold = rgb(255, 205, 70),
	Essence = rgb(120, 245, 220), -- moeda (Essência)
	Energy = rgb(120, 220, 255),
	Good = rgb(90, 210, 110),
	Bad = rgb(240, 80, 90),
	Info = rgb(110, 150, 255),
	Locked = rgb(110, 110, 130),

	Corner = UDim.new(0, 14),
	CornerSmall = UDim.new(0, 8),

	Ease = {
		Pop = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		Quick = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		Smooth = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		Elastic = TweenInfo.new(0.6, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out),
		In = TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.In),
	},
}
