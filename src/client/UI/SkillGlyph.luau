--!strict
-- Ícones em uma grade de 40 px. Compartilham o mesmo traço e não dependem de fontes de emoji.
local Build = require(script.Parent.Build)
local Glyph = {}
type Path = {number}
local paths: {[string]: {Path}} = {
	Bolt = {{23,7,11,22,19,22,16,33,29,17,21,17,23,7}},
	Burst = {{19,8,22,16,32,13,26,21,32,28,21,26,16,33,15,24,7,20,15,17,19,8}},
	Dash = {{15,10,25,20,15,30},{24,11,33,20,24,29},{7,16,13,16},{5,23,13,23}},
	Heal = {{16,9,24,9,24,16,31,16,31,24,24,24,24,31,16,31,16,24,9,24,9,16,16,16,16,9}},
	Shield = {{20,8,30,12,29,22,26,27,20,32,14,27,11,22,10,12,20,8},{15,19,19,23,25,16}},
	Nova = {{20,6,23,16,33,20,23,24,20,34,17,24,7,20,17,16,20,6},{10,10,12,12},{28,28,30,30},{28,12,30,10},{10,30,12,28}},
	Barrage = {{17,20,30,8},{21,24,33,13},{11,16,19,8},{8,24,11,20,16,20,20,24,20,29,16,32,11,32,8,29,8,24}},
	Rush = {{19,7,26,15,26,19,30,16,31,24,27,30,20,33,13,30,9,23,14,14,15,21,19,16,19,7},{17,31,16,26,21,21,24,27,23,31}},
	Spell = {{20,7,30,20,20,33,10,20,20,7},{20,16,23,20,20,24,17,20,20,16},{8,12,12,9},{28,31,32,28}},
}

function Glyph.set(layer: Frame, name: string)
	if layer:GetAttribute("Symbol")==name then return end
	layer:SetAttribute("Symbol", name)
	layer:ClearAllChildren()
	for _, path in paths[name] or paths.Spell do
		for i=1,#path-2,2 do
			local x,y=path[i],path[i+1]
			local dx,dy=path[i+2]-x,path[i+3]-y
			Build.new("Frame", {
				Name="Stroke", AnchorPoint=Vector2.new(.5,.5),
				Position=UDim2.fromOffset(x+dx*.5,y+dy*.5),
				Size=UDim2.fromOffset(math.sqrt(dx*dx+dy*dy)+1.4,2.5),
				BorderSizePixel=0, Rotation=math.deg(math.atan2(dy,dx)),
				BackgroundColor3=Color3.fromRGB(255,251,226), Parent=layer,
			})
		end
	end
end
return Glyph
