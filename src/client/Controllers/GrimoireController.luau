--!strict
local player=game.Players.LocalPlayer
local Shared=game.ReplicatedStorage.Shared
local Spells=require(Shared.Config.Spells)
local Locale=require(Shared.Locale)
local Net=require(Shared.Net)
local UI=script.Parent.Parent.UI
local Build=require(UI.Build)
local Theme=require(UI.Theme)
local Panel=require(UI.Panel)
local Hud=require(script.Parent.HudController)
local State=require(script.Parent.StateController)
local Commands=require(script.Parent.Parent.Lib.Commands)
local Audio=require(script.Parent.Parent.Lib.Audio)
local Rune=require(UI.RuneView)
local Effects=require(script.Parent.Parent.Lib.GrimoireFx)
local StarFx=require(script.Parent.Parent.Lib.StarFx)
local Book={}
local panel:Panel.Panel
local lesson=false
local selected=Spells.Order[1]
local lastView=""
local function mentor():Model?
	local world=workspace:FindFirstChild("World")
	local hub=world and world:FindFirstChild("Hub")
	local npcs=hub and hub:FindFirstChild("NPCs")
	local npc=npcs and npcs:FindFirstChild("Mestra")
	if not npc or not npc:IsA("Model") or not player.Character then return nil end
	if player:GetAttribute("World")~="Hub" then return nil end
	return npc
end
local function description(id:string,level:number):string
	local def=Spells.Defs[id]
	local function number(value:number):string
		local str=tostring(math.round(value*100)/100)
		return if Locale.language=="pt" then (str:gsub("%.",",")) else str
	end
	local key="magic.desc."..id
	if Spells.form(level,id,"Team",false) and Locale.t(key..".team")~=key..".team" then key..=".team" end
	-- Cura/reforço mostrados já com as estrelas da magia.
	local power=Spells.power(level,id)*Spells.starMult(Spells.starsOf(State.data and State.data.Grimoire,id),id)
	local heal=100*power*Spells.form(level,id,"Heal",1)
	return Locale.t(key,{
		duration=number((def.Duration or 0)+Spells.form(level,id,"Duration",0)),
		interval=number(def.Interval or 0),burn=Spells.form(level,id,"Burn",def.Burn or 0),
		pet=number((def.PetHeal or 0)*heal),self=number((def.TamerHeal or 0)*heal),
		damage=number((def.Damage or 0)*100*power*Spells.form(level,id,"Damage",1)),
		speed=number((def.Speed or 0)*100),
	})
end
local function draw()
	if not panel.IsOpen or not State.data then return end
	local book=State.data.Grimoire
	if not book then return end
	local body=panel.Body
	local old=body:FindFirstChild("Pages")
	local key={selected,tostring(lesson),Locale.language,table.concat(book.Slots,",")}
	for _,id in Spells.Order do
		table.insert(key,id.."/"..tostring(book.Known[id]).."/"..tostring((book.Shards or {})[id]).."/"..tostring((book.Mastery or {})[id]).."/"..Spells.starsOf(book,id))
	end
	local signature=table.concat(key,"|")
	if old and signature==lastView then return end
	lastView=signature
	local previous=old and old:FindFirstChild("List")
	local scroll=if previous and previous:IsA("ScrollingFrame") then previous.CanvasPosition else Vector2.zero
	if old then old:Destroy() end
	local page=Build.new("Frame",{Name="Pages",Size=UDim2.fromScale(1,1),BackgroundTransparency=1,Parent=body})
	local function text(parent:Instance,str:string,x:number,y:number,w:number,h:number,size:number,col:Color3)
		return Build.text({Text=str,Position=UDim2.fromScale(x,y),Size=UDim2.fromScale(w,h),MaxTextSize=size,
			TextColor3=col,TextWrapped=true,Parent=parent})
	end
	local def=Spells.Defs[selected]
	local t=Locale.t
	local known=book.Known[selected]
	local shards=book.Shards or {}
	local need=Spells.Shards.Need[selected] or 0
	local have=math.min(shards[selected] or 0,need)
	local complete=have>=need
	local level=Spells.levelOf(book,selected)
	local note=if lesson and not known then "magic.lesson" elseif not known then "magic.visit" else "magic.setup"
	text(page,t(note),.015,0,.97,.105,18,Theme.Gold)
	-- Lista rolável: cabe qualquer quantidade de magias (Config.Spells.Order).
	local list=Build.new("ScrollingFrame",{Name="List",Position=UDim2.fromScale(.015,.125),Size=UDim2.fromScale(.385,.84),
		BackgroundTransparency=1,BorderSizePixel=0,ScrollBarThickness=4,ScrollBarImageColor3=Theme.Gold,
		CanvasSize=UDim2.new(),AutomaticCanvasSize=Enum.AutomaticSize.Y,ScrollingDirection=Enum.ScrollingDirection.Y,Parent=page},
		{Build.new("UIListLayout",{Padding=UDim.new(0,5),SortOrder=Enum.SortOrder.LayoutOrder}),
		Build.new("UIPadding",{PaddingTop=UDim.new(0,4),PaddingBottom=UDim.new(0,6),PaddingLeft=UDim.new(0,6),PaddingRight=UDim.new(0,9)})})
	for i,id in Spells.Order do
		local color=Spells.Defs[id].Color
		local slot=table.find(book.Slots,id)
		local btn=Build.new("TextButton",{Name=id,Text="",LayoutOrder=i,
			AutoButtonColor=false,Size=UDim2.new(1,0,0,47),BackgroundColor3=if id==selected then color:Lerp(Theme.BgDark,.62) else Theme.BgDark,
			Parent=list},{Build.corner(),Build.stroke(color,if id==selected then 2.6 else 1,if id==selected then 0 else .58)})
		local learned=book.Known[id]
		local parts=if learned then 0 else Spells.Shards.Need[id] or 0
		local lit=math.min(parts,shards[id] or 0)
		local lv=Spells.levelOf(book,id)
		Rune.rune(btn,id,.144,.5,.235,.84,lit,parts)
		local title=text(btn,t("magic."..id),.29,.09,if slot then .49 else .66,.4,19,Theme.Text)
		title.TextXAlignment=Enum.TextXAlignment.Left
		if slot then
			text(btn,t("magic.slot",{n=slot}),.79,.1,.17,.32,14,Theme.Gold)
		end
		if learned then
			Rune.pips(btn,lv,.29,.708,.43,.146)
			-- Estrelas da magia (Config.Spells.Stars), na cor do patamar.
			local starLabel=text(btn,StarFx.rich(Spells.starsOf(book,id)),.74,.54,.24,.36,16,Theme.Gold)
			starLabel.RichText=true
			starLabel.TextXAlignment=Enum.TextXAlignment.Right
		else
			Rune.bar(btn,.3,.678,.39,.08,color,lit/math.max(parts,1))
			text(btn,lit.."/"..parts,.72,.53,.24,.34,15,if lit==parts then Theme.Gold else color)
		end
		btn.MouseEnter:Connect(function()
			if id~=selected then Build.pop(btn,.036) end
		end)
		btn.Activated:Connect(function()
			selected=id
			Audio.play("UiHover")
			draw()
		end)
	end
	task.defer(function()
		if list.Parent then list.CanvasPosition=scroll end
	end)
	local info=Build.new("Frame",{Name="Detail",Position=UDim2.fromScale(.42,.125),Size=UDim2.fromScale(.565,.81),
		BackgroundColor3=Color3.new(1,1,1),Parent=page},{Build.corner(),Build.stroke(def.Color,1.4,.38),
		Build.gradient(def.Color:Lerp(Theme.BgDark,.72),Theme.BgDark)})
	local seal=Rune.rune(info,selected,.5,.14,.27,.27,have,if known then 0 else need)
	Build.pop(seal,.16)
	-- Estrelas (aprendida): ao lado do selo, o patamar e quanto falta para a próxima.
	local stars=Spells.starsOf(book,selected)
	local cost=if known then Spells.nextCost(stars) else nil
	local ownShards=shards[selected] or 0
	if known then
		local starLine=text(info,StarFx.rich(stars,Spells.Stars.Max),.03,.03,.32,.085,22,Theme.Gold)
		starLine.RichText=true
		local mult=Spells.starMult(stars,selected)
		local multText=tostring(math.round(mult*100)/100)
		if Locale.language=="pt" then multText=multText:gsub("%.",",") end
		text(info,t("magic.starPower",{n=multText}),.03,.115,.32,.06,14,Theme.TextDim)
		local progress=if cost then t("magic.ascendCost",{s=math.min(ownShards,cost.Shards).."/"..cost.Shards,g=cost.Gold}) else t("magic.starMax")
		local ready=cost~=nil and ownShards>=cost.Shards
		text(info,progress,.65,.03,.33,.085,14,if ready then Theme.Good else def.Color)
		if cost then
			Rune.bar(info,.67,.125,.29,.018,if ready then Theme.Gold else def.Color,math.min(1,ownShards/cost.Shards))
			if ready and not lesson then text(info,t("magic.starHint"),.65,.15,.33,.06,13,Theme.Gold) end
		end
	end
	text(info,t("magic."..selected),.04,.275,.92,.093,26,Theme.Text)
	local kind=if selected=="Pulse" then t("magic.neutral") elseif def.Element then t("el."..def.Element) else t("magic.support")
	text(info,kind.."   •   "..(if selected=="Pulse" then t("battle.hold") else t("magic.cool",{n=math.max(1,def.Cooldown+Spells.form(level,selected,"Cooldown",0))})),.025,.373,.95,.063,16,def.Color)
	text(info,description(selected,level),.05,.447,.9,.133,16,Theme.Text)
	if known then
		-- Maestria: nível, usos até o próximo e a próxima forma (3/5).
		local M=Spells.Mastery
		local xp=(book.Mastery or {})[selected] or 0
		local line=t("magic.mastery",{n=level}).."   •   "..(if level>=M.Max then t("magic.masteryMax")
			else t("magic.masteryXp",{n=math.floor(xp),m=M.Xp[level+1]}))
		local nextForm=if level<3 then 3 elseif level<5 then 5 else nil
		Rune.pips(info,level,.045,.625,.29,.031)
		text(info,line,.357,.59,.615,.07,15,Theme.Gold)
		local low=M.Xp[level]
		local progress=if level>=M.Max then 1 else (xp-low)/(M.Xp[level+1]-low)
		Rune.bar(info,.065,.67,.87,.02,def.Color,progress)
		local forms=M.Forms[selected]
		if nextForm then
			local hint=if forms and forms[nextForm] then t("magic.form."..selected.."."..nextForm)
				else t("magic.nextTier",{n=nextForm})
			text(info,"✦  "..hint,.025,.709,.95,.07,15,def.Color)
		end
	else
		local hint=if Spells.Shards.Source[selected] then t("magic.hint.element",{el=t("el."..Spells.Shards.Source[selected])}) else t("magic.hint.any")
		text(info,t("magic.shards",{n=have,m=need}),.04,.59,.92,.072,17,if complete then Theme.Good else Theme.Gold)
		Rune.bar(info,.065,.671,.87,.021,def.Color,have/math.max(need,1))
		text(info,if complete then t("magic.readyRune") else hint,.04,.709,.92,.068,15,def.Color)
	end
	if not known then
		if not complete then
			text(info,t("magic.needShards",{n=have,m=need}),.04,.795,.92,.167,15,Theme.Text)
			return
		end
		if not lesson and not mentor() then
			text(info,t("magic.home"),.04,.795,.92,.167,17,Theme.Gold)
			return
		end
		Build.button({Name="Decipher",Text=t(if lesson then "magic.decipher" else "magic.find"),Position=UDim2.fromScale(.06,.795),
			Size=UDim2.fromScale(.88,.167),Color=Theme.Gold,Parent=info},function()
			if lesson then Commands.grimoire(selected,0) else
				panel:close()
				local npc=mentor()
				if not npc or not npc:IsA("Model") then return end
				local oldMarker=player.PlayerGui:FindFirstChild("FindLyra")
				if oldMarker then oldMarker:Destroy() end
				local marker=Build.new("BillboardGui",{Name="FindLyra",Adornee=npc.PrimaryPart,Size=UDim2.fromOffset(170,65),
					AlwaysOnTop=true,StudsOffsetWorldSpace=Vector3.new(0,7,0),Parent=player.PlayerGui})
				text(marker,t("npc.title.Mentor").."\n▼",0,0,1,1,21,Theme.Gold)
				game:GetService("Debris"):AddItem(marker,12)
			end
		end)
	else
		-- Perto da Lyra, com estrela por subir: M1, M2 e Ascender lado a lado.
		local ascend=lesson and cost~=nil
		local width,step=if ascend then .3 else .45,if ascend then .318 else .48
		for slot=1,2 do
			local active=book.Slots[slot]==selected
			Build.button({Name="Slot"..slot,Text=(if active then "✓ " else "")..t("magic.slot",{n=slot}),
				Position=UDim2.fromScale(.035+(slot-1)*step,.795),Size=UDim2.fromScale(width,.167),Color=if active then Theme.Good else Theme.Info,Parent=info},function()
				if not active then Commands.grimoire(selected,slot) end
			end)
		end
		if ascend and cost then
			local affordable=ownShards>=cost.Shards and (State.data.Gold or 0)>=cost.Gold
			Build.button({Name="Ascend",Text=t("magic.ascend").." ★"..(stars+1),Position=UDim2.fromScale(.035+2*step,.795),
				Size=UDim2.fromScale(width,.167),Color=if affordable then Theme.Gold else Theme.Locked,Parent=info},function()
				Commands.grimoire(selected,3)
			end)
		end
	end
end
function Book.open(near:boolean?)
	local npc=mentor()
	local welcome=player.PlayerGui:FindFirstChild("Welcome")
	if welcome and welcome:IsA("ScreenGui") and welcome.Enabled then return end
	lesson=near==true or (npc~=nil and player.Character~=nil and (npc:GetPivot().Position-player.Character:GetPivot().Position).Magnitude<=Spells.LessonRange)
	if lesson and State.data and State.data.Grimoire then
		local book=State.data.Grimoire
		local first:string?=nil
		for _,id in Spells.Order do
			if not book.Known[id] then
				first=first or id
				if ((book.Shards or {})[id] or 0)>=(Spells.Shards.Need[id] or 0) then first=id break end
			end
		end
		selected=first or selected
	end
	lastView=""
	panel:open()
	draw()
end
function Book.Init()
	panel=Panel.new("Grimoire","magic.title",Vector2.new(795,550))
	local function toggle()
		if panel.IsOpen then panel:close() elseif not player:GetAttribute("Cinema") then Book.open(false) end
	end
	Hud.addMenuButton("Grimoire","Book","G",40,toggle)
	game:GetService("UserInputService").InputBegan:Connect(function(input,used)
		if not used and input.KeyCode==Enum.KeyCode.G then toggle() end
	end)
end
local function onFx(name:string,payload:any)
	if name~="ShardFound" and name~="MasteryUp" and name~="SpellLearned" and name~="SpellAscended" then return end
	if type(payload)~="table" or not Spells.Defs[payload.Id] then return end
	local id=payload.Id
	if name=="ShardFound" and type(payload.Have)=="number" and type(payload.Need)=="number" and payload.Need>0 then
		Effects.shard(id,payload.Have,payload.Need,if typeof(payload.Position)=="Vector3" then payload.Position else nil,payload.Star==true,tonumber(payload.Count))
	elseif name=="MasteryUp" and type(payload.Level)=="number" then
		Effects.mastery(id,payload.Level,payload.Form==true)
	elseif name=="SpellAscended" and type(payload.Stars)=="number" then
		Effects.ascended(id,payload.Stars,if panel.IsOpen and selected==id then panel.Body else nil)
	elseif name=="SpellLearned" then
		Effects.learned(id,if panel.IsOpen and selected==id then panel.Body else nil)
	end
end
function Book.Start()
	State.Changed:Connect(draw)
	Locale.Changed:Connect(draw)
	Net.event("Fx").OnClientEvent:Connect(onFx)
end
return Book
