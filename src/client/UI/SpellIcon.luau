--!strict
local Art=require(script.Parent.Art)
local Build=require(script.Parent.Build)
local Spells=require(game.ReplicatedStorage.Shared.Config.Spells)
local Elements=require(game.ReplicatedStorage.Shared.Config.Elements)
local fallback:{[string]:string}={Projectile="Power",Stream="Breath",Heal="Vigor",Buff="Overload"}
local Icon={}
function Icon.make(parent:Instance,id:string,scale:number,x:number,y:number)
	local holder=Build.new("Frame",{Name="Glyph",BackgroundTransparency=1,AnchorPoint=Vector2.one*.5,
		Position=UDim2.fromScale(x,y),Size=UDim2.fromScale(scale,1),Parent=parent},
		{Build.new("UIAspectRatioConstraint",{AspectRatio=1})})
	local def=Spells.Defs[id]
	if def and (id=="Vines" or id=="Spark") then
		require(script.Parent.SkillGlyph).set(holder,id,{Color=def.Color:Lerp(Color3.new(1,1,1),.38),
			Thickness=3,Round=true,Outline=def.Color:Lerp(Color3.new(),.62)})
	elseif def and not def.Kind then
		require(script.Parent.SkillGlyph).set(holder,"Spell")
	elseif def and def.Element and table.find(Elements.Icons.Order,def.Element) then
		local icons=Elements.Icons
		local index=(table.find(icons.Order,def.Element) or 1)-1
		Build.new("ImageLabel",{Size=UDim2.fromScale(1,1),BackgroundTransparency=1,Image=icons.Sheet,
			ImageRectSize=Vector2.one*icons.Cell,ImageRectOffset=Vector2.new(index%icons.Columns,math.floor(index/icons.Columns))*icons.Cell,Parent=holder})
	else
		local kind=def and def.Kind
		local glyph=Art.icon(fallback[kind or ""] or "Book",{Size=UDim2.fromScale(1,1),Parent=holder})
		if def then glyph.ImageColor3=def.Color:Lerp(Color3.new(1,1,1),.52) end
	end
	return holder
end
return Icon
