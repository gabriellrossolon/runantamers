--!strict
-- Arte da UI (docs/UI_ARTE.md): imagens geradas pelo GPT no estilo dos ícones de elemento,
-- recortadas por tools/ui_slice.py, montadas por tools/ui_atlas.py e enviadas em 19/12/2026
-- (autorizado pelo dono). Ícones vêm de folhas 4x4 de 256 px; molduras usam 9-slice (Slice).

local UiArt = {}

UiArt.Sheets = {
	"rbxassetid://75322329527140",
	"rbxassetid://103410247543508",
	"rbxassetid://117856555121992",
	"rbxassetid://85358156628184",
}

-- Ícone -> folha e retângulo.
UiArt.Icons = {
	Coin = { Sheet = 1, Offset = Vector2.new(0, 0) },
	-- Moeda Essência (20/12/2026, desenhada por tools/essence_icon.py; assets/ui/essence/essence.png).
	Essence = { Image = "rbxassetid://83567197882354" },
	Gear = { Sheet = 1, Offset = Vector2.new(256, 0) },
	Close = { Sheet = 1, Offset = Vector2.new(512, 0) },
	Check = { Sheet = 1, Offset = Vector2.new(768, 0) },
	Plus = { Sheet = 1, Offset = Vector2.new(0, 256) },
	Lock = { Sheet = 1, Offset = Vector2.new(256, 256) },
	Unlock = { Sheet = 1, Offset = Vector2.new(512, 256) },
	Heart = { Sheet = 1, Offset = Vector2.new(768, 256) },
	Power = { Sheet = 1, Offset = Vector2.new(0, 512) },
	Up = { Sheet = 1, Offset = Vector2.new(256, 512) },
	Down = { Sheet = 1, Offset = Vector2.new(512, 512) },
	XpStar = { Sheet = 1, Offset = Vector2.new(768, 512) },
	Barn = { Sheet = 1, Offset = Vector2.new(0, 768) },
	Bag = { Sheet = 1, Offset = Vector2.new(256, 768) },
	Trophy = { Sheet = 1, Offset = Vector2.new(512, 768) },
	Book = { Sheet = 1, Offset = Vector2.new(768, 768) },
	Spell = { Sheet = 2, Offset = Vector2.new(0, 0) },
	Dodge = { Sheet = 2, Offset = Vector2.new(256, 0) },
	Shield = { Sheet = 2, Offset = Vector2.new(512, 0) },
	Crown = { Sheet = 2, Offset = Vector2.new(768, 0) },
	Hourglass = { Sheet = 2, Offset = Vector2.new(0, 256) },
	Sparkle = { Sheet = 2, Offset = Vector2.new(256, 256) },
	Paw = { Sheet = 2, Offset = Vector2.new(512, 256) },
	Sign = { Sheet = 2, Offset = Vector2.new(768, 256) },
	RarityCommon = { Sheet = 2, Offset = Vector2.new(0, 512) },
	RarityUncommon = { Sheet = 2, Offset = Vector2.new(256, 512) },
	RarityRare = { Sheet = 2, Offset = Vector2.new(512, 512) },
	RarityEpic = { Sheet = 2, Offset = Vector2.new(768, 512) },
	RarityLegendary = { Sheet = 2, Offset = Vector2.new(0, 768) },
	RaritySecret = { Sheet = 2, Offset = Vector2.new(256, 768) },
	Medal = { Sheet = 2, Offset = Vector2.new(512, 768) },
	Bubble = { Sheet = 2, Offset = Vector2.new(768, 768) },
	StarFrame = { Sheet = 3, Offset = Vector2.new(0, 0) },
	BranchTamer = { Sheet = 3, Offset = Vector2.new(256, 0) },
	Vigor = { Sheet = 3, Offset = Vector2.new(512, 0) },
	Breath = { Sheet = 3, Offset = Vector2.new(768, 0) },
	Pockets = { Sheet = 3, Offset = Vector2.new(0, 256) },
	Study = { Sheet = 3, Offset = Vector2.new(256, 256) },
	Stone = { Sheet = 3, Offset = Vector2.new(512, 256) },
	BranchTeam = { Sheet = 3, Offset = Vector2.new(768, 256) },
	Claws = { Sheet = 3, Offset = Vector2.new(0, 512) },
	Hide = { Sheet = 3, Offset = Vector2.new(256, 512) },
	Instinct = { Sheet = 3, Offset = Vector2.new(512, 512) },
	Rest = { Sheet = 3, Offset = Vector2.new(768, 512) },
	Focus = { Sheet = 3, Offset = Vector2.new(0, 768) },
	BranchArcane = { Sheet = 3, Offset = Vector2.new(256, 768) },
	Sharp = { Sheet = 3, Offset = Vector2.new(512, 768) },
	Overload = { Sheet = 3, Offset = Vector2.new(768, 768) },
	Mercy = { Sheet = 4, Offset = Vector2.new(0, 0) },
	-- Comidas (lote 3): "Food_" .. Id do item em Config.Food.
	Food_Veg1 = { Sheet = 4, Offset = Vector2.new(256, 0) },
	Food_Veg2 = { Sheet = 4, Offset = Vector2.new(512, 0) },
	Food_Veg3 = { Sheet = 4, Offset = Vector2.new(768, 0) },
	Food_Veg4 = { Sheet = 4, Offset = Vector2.new(0, 256) },
	Food_Meat1 = { Sheet = 4, Offset = Vector2.new(256, 256) },
	Food_Meat2 = { Sheet = 4, Offset = Vector2.new(512, 256) },
	Food_Meat3 = { Sheet = 4, Offset = Vector2.new(768, 256) },
	Food_Meat4 = { Sheet = 4, Offset = Vector2.new(0, 512) },
	Food_Sweet1 = { Sheet = 4, Offset = Vector2.new(256, 512) },
	Food_Sweet2 = { Sheet = 4, Offset = Vector2.new(512, 512) },
	Food_Sweet3 = { Sheet = 4, Offset = Vector2.new(768, 512) },
	Food_Sweet4 = { Sheet = 4, Offset = Vector2.new(0, 768) },
} :: { [string]: { Sheet: number?, Offset: Vector2?, Image: string? } }

UiArt.Cell = Vector2.new(256, 256)

-- Moldura -> imagem, tamanho original e miolo que estica (SliceCenter, px da imagem).
UiArt.Frames = {
	ButtonGreen = { Image = "rbxassetid://104916555900156", Size = Vector2.new(667, 224), Slice = Rect.new(83, 83, 584, 141) },
	ButtonRed = { Image = "rbxassetid://108601979224059", Size = Vector2.new(668, 223), Slice = Rect.new(83, 83, 585, 140) },
	ButtonGold = { Image = "rbxassetid://95792341977422", Size = Vector2.new(668, 223), Slice = Rect.new(82, 82, 586, 141) },
	ButtonBlue = { Image = "rbxassetid://111315040362873", Size = Vector2.new(668, 223), Slice = Rect.new(88, 88, 580, 135) },
	ButtonPurple = { Image = "rbxassetid://121446684245432", Size = Vector2.new(669, 224), Slice = Rect.new(84, 84, 585, 140) },
	ButtonGray = { Image = "rbxassetid://111411221554782", Size = Vector2.new(667, 224), Slice = Rect.new(90, 90, 577, 134) },
	BarFrame = { Image = "rbxassetid://70443416018781", Size = Vector2.new(1024, 90), Slice = Rect.new(47, 43, 977, 47) },
	BarFill = { Image = "rbxassetid://75773835653346", Size = Vector2.new(1024, 56), Slice = Rect.new(28, 26, 996, 30) },
	Panel = { Image = "rbxassetid://138729326146812", Size = Vector2.new(1024, 307), Slice = Rect.new(66, 66, 958, 241) },
	Header = { Image = "rbxassetid://120220799519494", Size = Vector2.new(862, 197), Slice = Rect.new(81, 81, 781, 116) },
	Card = { Image = "rbxassetid://137880413768968", Size = Vector2.new(501, 484), Slice = Rect.new(90, 90, 411, 394) },
	Slot = { Image = "rbxassetid://106323407064127", Size = Vector2.new(299, 305), Slice = Rect.new(147, 150, 152, 155) },
	Pill = { Image = "rbxassetid://138857597711892", Size = Vector2.new(435, 137), Slice = Rect.new(66, 66, 369, 71) },
	Ribbon = { Image = "rbxassetid://78643775964089", Size = Vector2.new(722, 257), Slice = Rect.new(213, 126, 509, 131) },
} :: { [string]: { Image: string, Size: Vector2, Slice: Rect } }

return UiArt
