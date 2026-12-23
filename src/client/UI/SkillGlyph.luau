--!strict
-- Ícones em uma grade de 40 px. Compartilham o mesmo traço e não dependem de fontes de emoji.
local Build = require(script.Parent.Build)
local Art = require(script.Parent.Art)
local Glyph = {}
type Path = {number}
local paths: {[string]: {Path}} = {
	Bolt = {{23,7,11,22,19,22,16,33,29,17,21,17,23,7}},
	Burst = {{19,8,22,16,32,13,26,21,32,28,21,26,16,33,15,24,7,20,15,17,19,8}},
	Dash = {{15,10,25,20,15,30},{24,11,33,20,24,29},{7,16,13,16},{5,23,13,23}},
	Heal = {{16,9,24,9,24,16,31,16,31,24,24,24,24,31,16,31,16,24,9,24,9,16,16,16,16,9}},
	SapGuard = {{20,6,31,11,29,23,20,33,11,23,9,11,20,6},{20,14,20,24},{15,19,25,19}},
	BriarSurge = {{6,30,14,21,11,11,19,20,23,7,25,21,33,15,29,27,33,30},{14,31,21,26,25,31}},
	Shield = {{20,8,30,12,29,22,26,27,20,32,14,27,11,22,10,12,20,8},{15,19,19,23,25,16}},
	Nova = {{20,6,23,16,33,20,23,24,20,34,17,24,7,20,17,16,20,6},{10,10,12,12},{28,28,30,30},{28,12,30,10},{10,30,12,28}},
	Barrage = {{17,20,30,8},{21,24,33,13},{11,16,19,8},{8,24,11,20,16,20,20,24,20,29,16,32,11,32,8,29,8,24}},
	Rush = {{19,7,26,15,26,19,30,16,31,24,27,30,20,33,13,30,9,23,14,14,15,21,19,16,19,7},{17,31,16,26,21,21,24,27,23,31}},
	-- Kits das espécies (docs/PODERES.md).
	QuillFan = {{17,31,6,10,16,18},{17,23,20,5,23,23},{24,18,34,10,23,31},{13,32,27,32}},
	BudShell = {{20,34,10,27,7,13,14,17,20,6,26,17,33,13,30,27,20,34},{15,22,25,22},{20,17,20,27}},
	BriarRoll = {{10,19,6,13,14,13,16,6,21,11,29,8,29,15,35,19,30,25,31,31,23,30,18,34,10,27,10,19,16,15,24,16,26,22,21,26,17,23},{4,22,8,22},{3,28,8,28}},
	Seed = {{20,10,27,20,26,28,20,32,14,28,13,20,20,10},{20,10,23,5,28,4},{17,19,18,25}},
	Bloom = {{20,34,20,18},{20,23,13,21,10,14,16,14,20,19},{20,20,26,14,32,13,30,20,20,23},{31,27,31,33},{28,30,34,30}},
	Garden = {{17,8,23,8,26,12,26,16,23,20,17,20,14,16,14,12,17,8},{20,20,20,34},{20,29,27,24},{20,27,13,23},{11,34,29,34}},
	Spore = {{8,21,12,13,20,9,28,13,32,21,8,21},{16,21,16,31,24,31,24,21},{31,6,33,6},{34,11,36,11},{6,7,8,7}},
	ToxicCloud = {{9,25,7,20,11,16,15,16,18,10,25,10,28,15,32,16,34,21,31,25,9,25},{14,29,14,33},{20,28,20,35},{26,29,26,33}},
	FungalBlast = {{20,5,23,14,32,10,27,19,35,24,25,25,22,35,18,25,6,27,13,19,8,10,17,14,20,5}},
	Branch = {{8,32,31,9},{15,25,13,15},{21,19,30,21},{25,15,24,7}},
	BarkSkin = {{20,6,31,11,29,23,20,33,11,23,9,11,20,6},{16,12,17,27},{23,11,24,26}},
	ForestFury = {{9,30,21,7},{15,32,27,9},{21,34,32,13}},
	Pebble = {{11,26,13,16,21,11,30,15,32,24,24,30,15,31,11,26},{3,14,8,14},{2,20,8,20},{4,26,8,26}},
	RootSnare = {{8,34,12,22,9,11},{20,34,20,20,17,7},{32,34,28,22,31,11},{9,20,31,20}},
	Rockfall = {{8,10,14,7,18,11,14,15,8,10},{20,19,27,16,31,22,26,27,20,24,20,19},{7,27,13,25,15,31,10,33,7,27},{11,1,11,4},{25,6,25,12}},
	Gust = {{6,14,26,14,30,11,28,7,24,8},{4,21,32,21,35,25,32,29,28,27},{8,28,20,28}},
	HunterMark = {{20,4,20,13},{20,27,20,36},{4,20,13,20},{27,20,36,20},{20,11,29,20,20,29,11,20,20,11}},
	StarBeam = {{12,6,14,11,19,12,15,15,16,20,12,17,8,20,9,15,5,12,10,11,12,6},{17,19,34,33},{20,15,35,27}},
	Rift = {{12,5,18,14,13,20,22,27,17,35},{24,7,29,15},{27,22,31,30}},
	VoidHex = {{5,20,12,13,20,10,28,13,35,20,28,27,20,30,12,27,5,20},{20,15,24,20,20,25,16,20,20,15}},
	AbyssBeam = {{7,7,17,7,17,17,10,17,10,11,14,11},{16,17,34,35},{20,14,35,29}},
	Thorns = {{5,31,11,21,15,31},{13,31,20,12,25,31},{23,31,29,19,35,31}},
	-- Elementos (Config/Elements).
	ElSylvan = {{11,31,10.4,26.3,10.7,22.1,11.8,18.4,13.8,15.2,16.5,12.6,20.2,10.6,24.7,9,30,8,30.4,12.7,29.9,16.9,28.7,20.6,26.8,23.8,24,26.4,20.4,28.4,16.1,30,11,31}, {11,31,25,14}, {11,31,6.5,35.5}},
	ElIgneous = {{20,35,21.9,34.5,24.7,33.8,27,32.5,28.6,30.4,29.9,27.7,30.5,25,30,22.1,28.9,19.1,28,17,27.2,15.5,26,13.3,25,11,24.2,8.6,23.5,6.2,23,4.5,21.2,6.9,19.5,10,19.3,12.8,19.5,15,15,10.5,13.7,12.4,11.9,15.2,10.5,18,9.7,20.7,9.4,23.5,9.5,26,10.2,28.3,11.4,30.3,13,32,15.3,33.3,18.1,34.3,20,35}, {20,21.5,21.8,24,23.5,27,23.5,29.6,22.5,31.5,20,32.1,17.5,31.5,16.5,29.6,16.5,27,18.2,24,20,21.5}},
	ElAbyssal = {{5,30,5.9,27.6,7.3,24.3,9,21,11.1,18.1,13.5,15.3,16,13,18.6,11.3,21.4,10.1,24,9.5,26.6,9.8,29,10.7,31,12,32.4,13.8,33.2,16,33.5,18,33,19.8,31.8,21.5,30.5,22.5,29,22.6,27.3,21.9,26,21,25.4,19.6,25.2,17.9,25.5,16.5,26.5,15.9,27.9,15.6,29,15.5}, {4.5,32,6.4,31.1,9.2,30,12,29.5,14.6,30.3,17.3,31.7,20,32.5,22.7,31.7,25.4,30.3,28,29.5,30.8,30,33.6,31.1,35.5,32}},
	ElTitanic = {{4,33,15,13,20,21,26,8,36,33,4,33}, {22.6,14.5,24.6,17.5,26.6,14.5,28.6,17.2}},
	ElArcane = {{20,6,33,28.5,7,28.5,20,6}, {20,34,7,11.5,33,11.5,20,34}, {19,20,21,20}},
	ElVoid = {{22.5,20,23.2,21.5,22.9,23.6,21.3,25.6,18.6,26.7,15.2,26.3,12,24.1,9.9,20.3,9.8,15.5,12,10.7,16.5,7.1,22.6,5.8,29.1,7.5}, {17.5,20,16.8,18.5,17.1,16.4,18.7,14.4,21.4,13.3,24.8,13.7,28,15.9,30.1,19.7,30.2,24.5,28,29.3,23.5,32.9,17.4,34.2,10.9,32.5}, {23.2,20,22.6,21.9,21,23,19,23,17.4,21.9,16.8,20,17.4,18.1,19,17,21,17,22.6,18.1,23.2,20}},
	ElAstral = {{19,6.5,22.9,16.7,33.7,17.2,25.3,24,28.1,34.5,19,28.6,9.9,34.5,12.7,24,4.3,17.2,15.1,16.7,19,6.5}, {33,3.5,33,11.5}, {29,7.5,37,7.5}},
	Up = {{9,22,20,11,31,22}, {9,31,20,20,31,31}},
	Down = {{9,18,20,29,31,18}, {9,9,20,20,31,9}},
	-- Status no selvagem.
	StBurn = {{18,34,11,30,8,22,13,13,16,19,22,4,31,20,30,28,24,34,18,34},{17,32,20,23,24,32}},
	StWet = {{20,5,30,20,30,26,26,32,20,34,14,32,10,26,10,20,20,5},{15,23,16,27,20,29}},
	StShock = {{24,4,12,22,20,22,16,36,29,17,21,17,24,4},{6,12,10,15},{30,26,34,29}},
	StFrozen = {{20,4,20,36},{6,12,34,28},{6,28,34,12},{15,8,20,13,25,8},{15,32,20,27,25,32},{7,18,13,16,12,10},{28,30,27,24,33,22}},
	Vines = {{7,35,14,30,21,20,21,14,26,8,34,5,33,14,28,19,21,20},{17,26,10,24,6,18,5,10,13,13,17,18,17,26},{14,30,22,27,31,28,26,34,20,35,14,30}},
	Spark = {{24,3,10,22,19,22,15,37,31,16,22,16,24,3},{5,7,5,15},{1,11,9,11},{31,25,31,35},{26,30,36,30}},
	StPoison = {{20,5,28,19,29,25,25,31,15,31,11,25,12,19,20,5},{16,22,17,26}},
	StSlow = {{11,6,29,6,11,34,29,34,11,6},{15,30,25,30}},
	StVuln = {{20,6,31,11,29,23,20,33,11,23,9,11,20,6},{21,8,17,17,23,22,19,31}},
	Dodge = {{9,27,13,18,20,12,28,11},{24,7,29,11,25,16},{6,32,15,32},{10,36,19,36},{17,25,22,22}},
	Spell = {{20,7,30,20,20,33,10,20,20,7},{20,16,23,20,20,24,17,20,20,16},{8,12,12,9},{28,31,32,28}},
}

-- Repertório compartilhado (docs/PODERES.md): reusam traços que já combinam com o golpe.
-- Ícone próprio de cada poder vem do GPT (docs/UI_ARTE.md, Lote 9).
for id, base in {
	Strike = "Branch", Claws = "Rift", PowerShot = "StarBeam", Volley = "Gust", Fan = "QuillFan",
	VenomShot = "Spore", LifeSeed = "Seed", ThornShell = "BudShell", Snare = "RootSnare", Curse = "VoidHex",
	PressureJet = "StWet", Harmony = "Heal", Quake = "Pebble", Fury = "ForestFury", GiantWeb = "Vines",
	ToxicBurst = "FungalBlast", Symphony = "ElArcane", Tide = "ElAbyssal", DrainBeam = "AbyssBeam",
	Explosion = "Burst", Bombard = "Rockfall",
	-- Despertares Rúnicos (A3). Arte própria fica para o GPT (docs/PROMPT_GPT_VISUAL_A3.md).
	RootBastion = "BarkSkin", BloomFortress = "BudShell", AncientHeart = "SapGuard", Earthquake = "Rockfall",
	Pestilence = "ToxicCloud", SilkCocoon = "Vines", SacredGrove = "Garden", GrandConcert = "ElArcane",
	WindDance = "Dash", SwiftTide = "ElAbyssal", VoidCollapse = "VoidHex", Supernova = "Nova", Moonfall = "ElAstral",
} do
	paths[id] = paths[base]
end

export type Style = {
	Color: Color3?,
	Thickness: number?,
	Outline: Color3?, -- contorno escuro por baixo (ícones pequenos ficam legíveis em qualquer fundo)
	OutlineWidth: number?,
	Round: boolean?, -- pontas arredondadas: curvas sem "dentes"
	ZIndex: number?,
}

local function strokes(layer: Frame, name: string, color: Color3, width: number, round: boolean, z: number)
	for _, path in paths[name] or paths.Spell do
		for i = 1, #path - 2, 2 do
			local x, y = path[i], path[i + 1]
			local dx, dy = path[i + 2] - x, path[i + 3] - y
			local stroke = Build.new("Frame", {
				Name = "Stroke", AnchorPoint = Vector2.new(.5, .5),
				Position = UDim2.fromScale((x + dx * .5)/40, (y + dy * .5)/40),
				Size = UDim2.fromScale((math.sqrt(dx * dx + dy * dy) + (if round then width else 1.4))/40, width/40),
				BorderSizePixel = 0, Rotation = math.deg(math.atan2(dy, dx)), ZIndex = z,
				BackgroundColor3 = color, Parent = layer,
			})
			if round then
				Build.new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = stroke })
			end
		end
	end
end

function Glyph.set(layer: Frame, name: string, style: Style?)
	if layer:GetAttribute("Symbol")==name then return end
	layer:SetAttribute("Symbol", name)
	-- Só os traços: UIScale e outros enfeites da camada ficam.
	for _, child in layer:GetChildren() do
		if child.Name == "Stroke" then
			child:Destroy()
		end
	end
	local st: Style = style or {}
	local z = st.ZIndex or layer.ZIndex
	-- Poder com arte própria (Lote 9, UiArt "Skill_<Id>"): o medalhão substitui os traços.
	if Art.has("Skill_" .. name) then
		Art.icon("Skill_" .. name, {
			Name = "Stroke", AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(.5, .5),
			Size = UDim2.fromScale(1.3, 1.3), ZIndex = z + 1, Parent = layer,
		})
		return
	end
	local width = st.Thickness or 2.5
	local round = st.Round == true
	if st.Outline then
		strokes(layer, name, st.Outline, width + (st.OutlineWidth or 2.4), round, z)
	end
	strokes(layer, name, st.Color or Color3.fromRGB(255,251,226), width, round, z + 1)
end
return Glyph
