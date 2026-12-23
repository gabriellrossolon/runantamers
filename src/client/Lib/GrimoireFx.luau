--!strict
local Debris=game:GetService("Debris")
local Tween=game:GetService("TweenService")
local Run=game:GetService("RunService")
local player=game.Players.LocalPlayer
local Shared=game.ReplicatedStorage.Shared
local Spells=require(Shared.Config.Spells)
local Locale=require(Shared.Locale)
local UI=script.Parent.Parent.UI
local Build=require(UI.Build)
local Theme=require(UI.Theme)
local Rune=require(UI.RuneView)
local Audio=require(script.Parent.Audio)
local Juice=require(script.Parent.Juice)
local StarFx=require(script.Parent.StarFx)
local Fx={}
local u=UDim2.fromScale
local mid=Vector2.one*.5
local gold=Theme.Gold
-- mode: "star" = fragmento para a próxima estrela (magia já aprendida); "ascend" = magia subiu de estrela.
local function arrive(id:string,have:number,need:number,level:number,form:boolean,learned:boolean,mode:string?,stars:number?,count:number?)
	local color=Spells.Defs[id].Color
	local shard=need>0 and not learned and mode~="ascend"
	local complete=shard and have>=need
	local ascend=mode=="ascend"
	local big=form or complete or learned or ascend
	local accent=if big then gold else color
	local t=Locale.t
	local pg=player:FindFirstChildOfClass("PlayerGui")
	if not pg then return end
	local gui=pg:FindFirstChild("RuneRewards")
	if not gui then
		gui=Build.new("ScreenGui",{Name="RuneRewards",DisplayOrder=35,ResetOnSpawn=false,
			ZIndexBehavior=Enum.ZIndexBehavior.Sibling,Parent=pg})
		Build.new("Frame",{Name="Stack",Position=u(.5,.14),AnchorPoint=Vector2.new(.5,0),Size=u(.8,.78),
			BackgroundTransparency=1,Parent=gui},{Build.new("UIListLayout",{HorizontalAlignment=Enum.HorizontalAlignment.Center,Padding=UDim.new(0,6)}),
			Build.new("UISizeConstraint",{MaxSize=Vector2.new(440,700)})})
	end
	local stack=(gui :: Instance):FindFirstChild("Stack")
	local card=Build.new("CanvasGroup",{Name=id,Size=if big then u(1,.21) else u(.8,.15),BackgroundTransparency=1,
		Parent=stack},{Build.corner(),Build.stroke(accent,2,.14)})
	Build.new("Frame",{Name="Backdrop",Size=u(1,1),ZIndex=0,BackgroundColor3=Color3.new(1,1,1),
		Parent=card},{Build.corner(),Build.gradient(color:Lerp(Theme.BgDark,.77),Theme.BgDark,18)})
	Debris:AddItem(card,if big then 3.3 else 2.25)
	-- Fragmento de estrela: a runa já está inteira (não desenha 50 pedaços).
	local rune=Rune.rune(card,id,.16,.5,.26,.85,if mode then 1 else have,if mode then 0 else need,complete or learned or ascend)
	local function label(str:string,y:number,h:number,size:number,tint:Color3)
		Build.text({Text=str,Position=u(.31,y),Size=u(.65,h),MaxTextSize=size,TextColor3=tint,Parent=card})
	end
	local header=if ascend then "magic.ascended" elseif form then "magic.newForm" elseif learned then "magic.unlocked"
		elseif complete and mode=="star" then "magic.starReady" elseif complete then "magic.readyRune"
		elseif shard then "magic.shardTitle" else "magic.rankUp"
	label(t(header)..(if shard and count and count>1 then "  ×"..count else ""),.055,.245,if big then 24 else 15,accent)
	label(t("magic."..id)..(if shard then "  "..math.min(have,need).."/"..need else ""),.31,.36,28,Theme.Text)
	if ascend then
		local line=Build.text({Text=StarFx.rich(stars or 1,Spells.Stars.Max),RichText=true,Position=u(.31,.68),Size=u(.65,.25),MaxTextSize=24,Parent=card})
		Build.pop(line,.3)
	elseif shard then
		local from=math.max(0,have-(count or 1))
		Rune.bar(card,.33,if complete then .679 else .78,.61,.065,accent,math.min(1,have/need),math.min(1,from/need))
		if complete then label(t("magic.takeLyra"),.76,.21,17,gold) end
	elseif learned then
		Rune.pips(card,1,.43,.82,.4,.085)
	else
		label(t("magic.mastery",{n=level}),.69,.235,18,color)
	end
	local scale=Build.scaleOf(card)
	scale.Scale=.62
	Tween:Create(scale,Theme.Ease.Pop,{Scale=1}):Play()
	Audio.play(if big then "LevelUp" else "Sparkle",{pitch=if form then .93 else 1.18})
	local char=player.Character
	if char then
		local pos=char:GetPivot().Position
		Juice.burst(pos,color,if big then 24 else 9,"star",1.15)
		if big then
			Juice.column(pos-Vector3.yAxis*2.6,5,if form then color else gold)
			Juice.shockwave(pos-Vector3.yAxis*2.6,color,9)
			if form then
				Juice.fovPunch(-6,.56)
				Juice.shake(.19)
				local aura=Instance.new("Highlight")
				aura.Adornee=char
				aura.DepthMode=Enum.HighlightDepthMode.Occluded
				aura.FillColor=color
				aura.OutlineColor=gold
				aura.FillTransparency=.28
				aura.OutlineTransparency=.05
				aura.Parent=char
				Tween:Create(aura,TweenInfo.new(1.35),{FillTransparency=1,OutlineTransparency=1}):Play()
				Debris:AddItem(aura,1.4)
			end
		end
	end
	if big then
		task.delay(.56,function()
			if not card.Parent then return end
			Build.pop(rune,.29)
			Build.flash(card,accent,.37)
			Juice.flash(accent,.16)
			Audio.play("Sparkle",{pitch=1.52})
		end)
	end
	task.delay(if big then 2.8 else 1.81,function()
		if card.Parent then Tween:Create(card,Theme.Ease.Smooth,{GroupTransparency=1}):Play() end
	end)
end

function Fx.shard(id:string,have:number,need:number,position:Vector3?,star:boolean?,count:number?)
	local color=Spells.Defs[id].Color
	local char=player.Character
	local mode=if star then "star" else nil
	if not position or not char then arrive(id,have,need,0,false,false,mode,nil,count) return end
	local origin=position+Vector3.yAxis*1.2
	local stone=Instance.new("Part")
	stone.Name="RuneShard"
	stone.Anchored=true
	stone.CanCollide,stone.CanQuery,stone.CanTouch,stone.CastShadow=false,false,false,false
	stone.Size=Vector3.new(.68,.91,.23)
	stone.Material=Enum.Material.Neon
	stone.Color=color
	stone.Position=origin
	stone.Parent=Juice.folder()
	Debris:AddItem(stone,1.65)
	local light=Instance.new("PointLight")
	light.Color,light.Range,light.Brightness=color,7,1.7
	light.Parent=stone
	for _,face in {Enum.NormalId.Front,Enum.NormalId.Back} do
		local mark=Instance.new("Decal")
		mark.Face,mark.Texture,mark.Parent=face,Juice.PFX.hexagon,stone
	end
	local a,b=Instance.new("Attachment"),Instance.new("Attachment")
	a.Position,b.Position=Vector3.yAxis*.44,-Vector3.yAxis*.44
	a.Parent,b.Parent=stone,stone
	local trail=Instance.new("Trail")
	trail.Attachment0,trail.Attachment1=a,b
	trail.Color=ColorSequence.new(Theme.Text,color)
	trail.WidthScale=NumberSequence.new(1,0)
	trail.Transparency=NumberSequence.new(.1,1)
	trail.LightEmission,trail.Lifetime,trail.FaceCamera=1,.29,true
	trail.Parent=stone
	Juice.burst(origin,color,12,"spark")
	Audio.playAt("Sparkle",origin,{pitch=.88})
	local start=os.clock()
	local peak=origin+Vector3.yAxis*4.2+char:GetPivot().RightVector*1.6
	local flying=false
	while stone.Parent and char.Parent and player.Character==char do
		local t=os.clock()-start
		local p:Vector3
		if t<.39 then
			p=origin:Lerp(peak,1-(1-t/.39)^3)
		else
			if not flying then Audio.play("LassoThrow",{pitch=1.55,volume=.26}) flying=true end
			local u0=math.min(1,(t-.39)/.67)
			local goal=char:GetPivot().Position+Vector3.yAxis*.5
			p=peak:Lerp(goal,u0*u0)+Vector3.yAxis*math.sin(u0*math.pi)*.93
		end
		stone.CFrame=CFrame.new(p)*CFrame.Angles(.25,t*10,math.pi/4+t*3)
		if t>=1.06 then break end
		Run.RenderStepped:Wait()
	end
	if stone.Parent then
		stone.Transparency=1
		light.Enabled=false
		trail.Enabled=false
		for _,face in stone:GetChildren() do
			if face:IsA("Decal") then face.Transparency=1 end
		end
	end
	arrive(id,have,need,0,false,false,mode,nil,count)
end
-- Magia subiu de estrela (Lyra): carta grande com as estrelas novas, coluna de luz e pop no painel.
function Fx.ascended(id:string,stars:number,body:Frame?)
	if body then
		local button=body:FindFirstChild("Ascend",true)
		if button and button:IsA("GuiButton") then Build.pop(button,.22) end
		local detail=body:FindFirstChild("Detail",true)
		if detail and detail:IsA("GuiObject") then Build.flash(detail,gold,.3) end
	end
	arrive(id,0,0,0,true,false,"ascend",stars)
end
function Fx.mastery(id:string,level:number,form:boolean)
	arrive(id,0,0,level,form,false)
end
function Fx.learned(id:string,body:Frame?)
	local n=Spells.Shards.Need[id] or 1
	if body then
		-- Independent of the pages, which the authoritative snapshot replaces.
		local veil=Build.new("Frame",{Name="Deciphering",ZIndex=20,BackgroundColor3=Theme.BgDark,
			BackgroundTransparency=.16,Position=u(.42,.125),Size=u(.565,.81),Parent=body},{Build.corner(),Build.stroke(gold,2)})
		local button=body:FindFirstChild("Decipher",true)
		if button and button:IsA("GuiButton") then Build.pop(button,.2) end
		local rune=Rune.rune(veil,id,.5,.89,.54,.72,n,n,true)
		Tween:Create(rune,Theme.Ease.Pop,{Position=u(.5,.5)}):Play()
		Debris:AddItem(veil,1.03)
		task.delay(.59,function()
			if veil.Parent then Build.pop(rune,.32) Build.flash(veil,gold,.33) end
		end)
	end
	arrive(id,n,n,1,false,true)
end
return Fx
