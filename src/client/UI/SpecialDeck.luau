--!strict
local player=game.Players.LocalPlayer
local Spells=require(game.ReplicatedStorage.Shared.Config.Spells)
local Locale=require(game.ReplicatedStorage.Shared.Locale)
local State=require(script.Parent.Parent.Controllers.StateController)
local Build=require(script.Parent.Build)
local Theme=require(script.Parent.Theme)
local Icon=require(script.Parent.SpellIcon)
local input=game:GetService("UserInputService")
local Deck={}
local views:{any}={}
local active:{[string]:number}={}
local durations:{[string]:number}={}
function Deck.duration(id:string,mastery:number?):number
	local def=Spells.Defs[id]
	if not def or not def.Duration then return 0 end
	local level=mastery or Spells.levelOf(State.data and State.data.Grimoire,id)
	return def.Duration+Spells.form(level,id,"Duration",0)
end
function Deck.slot(i:number):string
	local book=State.data and State.data.Grimoire
	return if book then book.Slots[i] else ""
end
function Deck.mount(buttons:any)
	for i=1,2 do
		local button=buttons["Slot"..i]
		local bar=Build.new("Frame",{Name="Duration",ZIndex=6,BorderSizePixel=0,Position=UDim2.new(0,7,1,-5),Visible=false,Parent=button.Root})
		views[i]={Button=button,Bar=bar,Frame=button.Root}
	end
end
function Deck.onFx(msg:any)
	if msg.UserId~=player.UserId then return end
	local def=Spells.Defs[msg.Id]
	if not def then return end
	if msg.Phase=="Cast" then
		durations[msg.Id]=if def.Duration then Deck.duration(msg.Id,msg.Mastery) else msg.Flight or .4
		active[msg.Id]=os.clock()+durations[msg.Id]
		for _,v in views do if v.Id==msg.Id then Build.pop(v.Frame,.15) end end
	elseif msg.Phase=="Stop" then active[msg.Id]=0 end
end
function Deck.busy():boolean
	for id,finish in active do
		if finish>os.clock() and Spells.Defs[id].Kind=="Stream" then return true end
	end
	return false
end
function Deck.tick(state:any,now:number,tickButton:any)
	for i,v in views do
		local id=Deck.slot(i)
		local def=Spells.Defs[id]
		local button=v.Button
		if v.Id~=id then
			v.Id=id
			button.Icon:ClearAllChildren()
			if def then Icon.make(button.Icon,id,1,.5,.5) end
			local color=if def then def.Color else Theme.TextDim
			button.Key.BackgroundColor3=color
			button.Ring.Color=color
			button.Accent=color
			v.Bar.BackgroundColor3=color
		end
		local gamepad=input.PreferredInput==Enum.PreferredInput.Gamepad
		local key=if gamepad then (if i==1 then "R2" else "L2") else "M"..i
		button.Key.Text=if id=="Pulse" and v.Frame.Size.X.Offset>100 then Locale.t("magic.hold",{key=key}) else key
		button.Name.Text=Locale.t(if def then "magic."..id else "magic.free")
		local remaining=(active[id] or 0)-os.clock()
		v.Bar.Visible=remaining>0
		if remaining>0 then
			local progress=math.min(1,remaining/durations[id])
			v.Bar.Size=UDim2.new(progress,-14*progress,0,3)
		end
		local ready=if id=="Pulse" then state.Spell or 0 else player:GetAttribute("Ready"..id) or 0
		if def then
			local level=Spells.levelOf(State.data and State.data.Grimoire,id)
			tickButton(button,ready,def.Cooldown+Spells.form(level,id,"Cooldown",0))
		else
			-- Slot vazio: sem recarga nem "pronto" (antes alternava todo frame e tocava o som sem parar).
			button.Ready=false
			button.Shade.Visible=false
			button.Timer.Text=""
			button.Ring.Transparency=.84
		end
		button.Icon.Visible=def~=nil
	end
end
return Deck
