--!strict
local Players=game:GetService("Players")
local Run=game:GetService("RunService")
local Debris=game:GetService("Debris")
local Spells=require(game.ReplicatedStorage.Shared.Config.Spells)
local Locale=require(game.ReplicatedStorage.Shared.Locale)
local Juice=require(script.Parent.Juice)
local Audio=require(script.Parent.Audio)
local Feedback=require(script.Parent.CombatFeedback)
local Fx=require(script.Parent.CombatParticles)
local Rx=require(script.Parent.ReactionFx)
local Effects={}
local streams:{[number]:any}={}
local buffs:{[number]:any}={}
local white=Color3.new(1,1,1)
local up=Vector3.yAxis

local function part(parent:Instance,color:Color3,size:Vector3)
	local p=Instance.new("Part")
	p.Anchored=true
	p.CanCollide=false
	p.CanQuery=false
	p.CanTouch=false
	p.CastShadow=false
	p.Material=Enum.Material.Neon
	p.Color=color
	p.Size=size
	p.Transparency=1
	p.Parent=parent
	return p
end

local function seal(parent:Instance,color:Color3,width:number,texture:string)
	local p=part(parent,color,Vector3.new(width,width,.02))
	for _,side in {Enum.NormalId.Front,Enum.NormalId.Back} do
		local decal=Instance.new("Decal")
		decal.Face=side
		decal.Texture=texture
		decal.Color3=color
		decal.Parent=p
	end
	return p
end

local gold=Color3.fromRGB(255,203,82)

-- A estrela altera só a apresentação. A maestria continua definindo as formas.
local function constellation(parent:Instance,color:Color3,stars:number,radius:number)
	if stars<=1 then return nil end
	local gems={}
	local tint=if stars==5 then gold else color:Lerp(white,.38)
	for i=1,stars do
		local gem=part(parent,tint,Vector3.new(.19,.42,.19)*math.clamp(radius*.65,.8,2))
		gem.Transparency=.06
		table.insert(gems,gem)
	end
	local halo=if stars>=4 then seal(parent,tint,radius*2.35,if stars==5 then Juice.PFX.ritual else Juice.PFX.ring) else nil
	return function(frame:CFrame,angle:number)
		if halo then halo.CFrame=frame*CFrame.Angles(0,0,-angle*.5) end
		for i,gem in gems do
			local spin=angle+i*2*math.pi/stars
			gem.CFrame=frame*CFrame.Angles(0,0,spin)*CFrame.new(0,radius,.2*math.sin(spin*2))*CFrame.Angles(0,angle,0)
		end
	end
end

function Effects.pulse(orb:BasePart,charged:boolean,mastery:number?,stars:number)
	local orbitFolder=if stars>1 then Instance.new("Folder",orb) else nil
	local orbit=if orbitFolder then constellation(orbitFolder,Spells.Pulse,stars,if charged then 1.85 else 1.32) else nil
	local level=mastery or 1
	orb.Size*=(1+.12*(level-1))*(1+.1*(stars-1))
	local ring=seal(orb,Spells.Pulse,(if charged then 3.7 else 2.2)*(1+.1*(level-1)),Juice.PFX.ring)
	local corona=if level>=5 then seal(orb,Spells.Pulse,5,Juice.PFX.ritual) else nil
	local halo=if charged or level>=3 then seal(orb,white,3,Juice.PFX.hexagon) else nil
	return function(a:number)
		if a>=1 then
			ring:Destroy()
			if orbitFolder then orbitFolder:Destroy() end
			if corona then corona:Destroy() end
			if halo then halo:Destroy() end
			return
		end
		if orbit then orbit(orb.CFrame,a*8) end
		if corona then corona.CFrame=orb.CFrame*CFrame.Angles(0,0,a*11) end
		ring.CFrame=orb.CFrame*CFrame.Angles(1.07,0,a*7)
		if halo then halo.CFrame=orb.CFrame*CFrame.Angles(-1.07,0,-a*7) end
	end
end

local function animate(seconds:number,build:(Folder)->((number,number)->boolean?))
	local folder=Instance.new("Folder")
	folder.Name="SpellFx"
	folder.Parent=Juice.folder()
	Debris:AddItem(folder,seconds+.35)
	local update=build(folder)
	task.spawn(function()
		local start=os.clock()
		while folder.Parent do
			local age=os.clock()-start
			if update(math.min(1,age/seconds),age)==false or age>=seconds then break end
			Run.RenderStepped:Wait()
		end
		folder:Destroy()
	end)
end

local function center(model:Model?,fallback:Vector3):Vector3
	if model and model.Parent then return model:GetPivot().Position+up*model:GetExtentsSize().Y*.46 end
	return fallback
end

-- A onda acompanha a face atingida, inclusive em rampas, paredes e tetos.
function Effects.surface(point:Vector3,normal:Vector3,color:Color3,kind:string,mine:boolean,mastery:number?,stars:number?)
	local level=mastery or 1
	local fire=kind=="Projectile"
	local water=kind=="Stream"
	local size=if fire then 10 elseif water then 3 elseif kind=="Charged" then 7 else 4.5
	size*=(1+.14*(level-1))*(1+.09*((stars or 1)-1))
	local at=point+normal*.08
	local frame=CFrame.lookAlong(at,normal,if math.abs(normal.Y)>.98 then Vector3.xAxis else up)
	animate(if fire then .66 elseif water then .21 else .34,function(folder)
		local wave=seal(folder,color,1,Juice.PFX.ring)
		local mark=if fire then seal(folder,color,if level>=5 then 15 else 6,Juice.PFX.groundBreak) else nil
		if mark then mark.CFrame=frame*CFrame.new(0,0,.03) end
		local decals={}
		for _,obj in folder:GetDescendants() do
			if obj:IsA("Decal") then table.insert(decals,obj) end
		end
		return function(a)
			local diameter=size*(1-(1-a)^3)+.1
			wave.Size=Vector3.new(diameter,diameter,.02)
			wave.CFrame=frame
			for _,decal in decals do decal.Transparency=if decal.Parent==wave then a else a*a end
			return true
		end
	end)
	if fire then
		Fx.spell(at+normal*.45,color,true)
		Audio.playAt("CaptureHit",at,{pitch=.72,volume=.68})
		if mine then Juice.shake(.19) end
	elseif water then
		Juice.burst(at+normal*.2,color,3,"specs",.64)
	else
		Fx.impact(at,color,if kind=="Charged" then 1 else .55)
		Audio.playAt("Hit",at,{volume=.35,pitch=1.25})
	end
end

local function projectile(msg:any,origin:Vector3,color:Color3,level:number,stars:number)
	local scale=({1,1.1,1.45,1.57,2.15})[level]*(1+.085*(stars-1))
	local spark,vines=msg.Id=="Spark",msg.Id=="Vines"
	if spark or vines then scale*=.54 end
	Audio.playAt(if vines then "Foliage" else "LassoThrow",origin,{pitch=if spark then 1.75 elseif vines then 1.2 else .75})
	Juice.burst(origin,color,12,"spark")
	animate(msg.Flight,function(folder)
		local star=part(folder,color:Lerp(white,.55),Vector3.one*1.35*scale)
		star.Shape=Enum.PartType.Ball
		star.Transparency=0
		star.Position=origin
		local orbit=constellation(star,color,stars,scale*1.15)
		Fx.coat(star,color,2.6*scale)
		local fire=seal(star,color,4.8*scale,if spark then Juice.PFX.lightning elseif vines then Juice.PFX.leaf else Juice.PFX.vortex)
		local last,nextArc=origin,0
		local crown=if level>=3 then seal(star,white,3.3*scale,Juice.PFX.wind) else nil
		local debris={}
		if level>=5 then
			for i=1,6 do
				local chip=part(folder,color:Lerp(Color3.new(),.65),Vector3.new(.42,.61,.78))
				if spark or vines then
					chip.Color=color:Lerp(white,.28)
					chip.Size=if spark then Vector3.new(.11,.11,1.25) else Vector3.new(.45,.17,.98)
					if vines then chip.Shape=Enum.PartType.Ball end
				else
					chip.Material=Enum.Material.Basalt
				end
				chip.Transparency=0
				table.insert(debris,chip)
			end
		end
		for i=1,3 do
			local a,b=Instance.new("Attachment"),Instance.new("Attachment")
			local rot=CFrame.Angles(0,0,i*2.094)
			a.Position=rot.RightVector*1.1*scale
			b.Position=rot.RightVector*.12
			a.Parent,b.Parent=star,star
			local tail=Instance.new("Trail")
			tail.Attachment0,tail.Attachment1=a,b
			tail.Color=ColorSequence.new(star.Color,color)
			tail.Transparency=NumberSequence.new(.08,1)
			tail.WidthScale=NumberSequence.new(1,0)
			tail.Lifetime=.29
			tail.LightEmission=1
			tail.Parent=star
		end
		return function(a,t)
			local goal=msg.Goal -- na linha da mira (calculado pelo servidor), como a Torrente
			local v=goal-origin
			local arc=if msg.Normal and msg.Normal.Y<.5 then 0 else math.min(6,v.Magnitude*.21)
			if spark then arc=0 elseif vines then arc=math.min(arc,1.25) end
			local p=origin:Lerp(goal,a)+up*math.sin(math.pi*a)*arc
			if spark then
				local side=v:Cross(up)
				side=if side.Magnitude>.01 then side.Unit else Vector3.xAxis
				local envelope=math.min(1,v.Magnitude*.1)*math.sin(math.pi*a)
				p+=side*math.asin(math.sin(a*math.pi*7))*envelope+up*math.sin(a*math.pi*4)*envelope*.63
				if t>=nextArc or a==1 then
					Rx.arc(last,p,.13,color)
					last,nextArc=p,t+.034
				end
			end
			local tangent=v+up*(math.cos(math.pi*a)*math.pi*arc)
			if tangent.Magnitude<.001 then tangent=-up end
			star.CFrame=CFrame.lookAlong(p,tangent,if math.abs(tangent.Unit.Y)>.98 then Vector3.xAxis else up)*CFrame.Angles(0,0,t*13)
			fire.CFrame=star.CFrame
			if orbit then orbit(star.CFrame,-t*6) end
			if crown then crown.CFrame=star.CFrame*CFrame.Angles(.8,0,-t*21) end
			for i,chip in debris do
				chip.CFrame=star.CFrame*CFrame.Angles(0,0,i*math.pi/3)*CFrame.new(2.1,0,i*.51)*CFrame.Angles(t*7,i,t*3)
			end
			if a==1 then
				if msg.Normal then Effects.surface(goal,msg.Normal,color,"Projectile",msg.UserId==Players.LocalPlayer.UserId,level,stars)
				else Juice.burst(p,color,13,"spark") end
			end
			return true
		end
	end)
end

local function streamFx(msg:any,char:Model?,hand:BasePart?,color:Color3,level:number,stars:number)
	local scale=({1,1.08,1.4,1.55,2.1})[level]*(1+.09*(stars-1))
	local uid=msg.UserId
	local pose=if char then Feedback.hold(char) else nil
	local duration=Spells.Defs[msg.Id].Duration+Spells.form(level,msg.Id,"Duration",0)
	streams[uid]=msg
	Audio.playAt("DodgeWhoosh",msg.Origin,{pitch=.67})
	local function stop()
		if pose then pose.stop() end
		if streams[uid]==msg then streams[uid]=nil end
	end
	task.delay(duration+.2,stop)
	animate(duration,function(folder)
		local source=part(folder,color,Vector3.one)
		local orbit=constellation(folder,color,stars,1.45*scale)
		local tip=part(folder,color,Vector3.one)
		local rune=seal(folder,color,4*scale,Juice.PFX.ritual)
		local spiral=seal(folder,white,2.7,Juice.PFX.wind)
		local first,last=Instance.new("Attachment"),Instance.new("Attachment")
		first.Parent,last.Parent=source,tip
		for i=-1,2 do
			local beam=Instance.new("Beam")
			beam.Attachment0,beam.Attachment1=first,last
			beam.FaceCamera=true
			beam.LightEmission=1
			beam.Segments=24
			local bend=if i==2 then 0 else i*3
			beam.CurveSize0,beam.CurveSize1=bend,bend
			beam.Width0=if i==2 then 1.45 elseif i==0 then .47 else .17
			beam.Width0*=scale
			beam.Width1=beam.Width0*1.45
			beam.Transparency=NumberSequence.new(if i==2 then .68 else .08)
			beam.Color=ColorSequence.new(if i==0 then white else color,if i==2 then color:Lerp(Color3.new(),.32) else color)
			beam.Parent=source
		end
		local coils={}
		if level>=3 then
			for i=1,if level>=5 then 18 else 9 do
				local bead=part(folder,if i%2==0 then white else color,Vector3.one)
				bead.Transparency=.16
				table.insert(coils,bead)
			end
		end
		local goal=msg.Goal
		local prev,nextSplash=0,0
		return function(a,t)
			if streams[uid]~=msg or (char and not char.Parent) then stop() return false end
			-- Segue a linha da mira (o Goal do servidor fica nela), e não o centro do modelo.
			local dest=msg.Goal
			goal=if msg.Normal then dest else goal:Lerp(dest,1-math.exp(-26*(t-prev)))
			if msg.Normal and t>=nextSplash then
				nextSplash=t+.18
				Effects.surface(goal,msg.Normal,color,"Stream",false,level,stars)
			end
			prev=t
			local origin=if hand and hand.Parent then hand.Position else msg.Origin
			if (goal-origin).Magnitude<.01 then return true end
			local frame=CFrame.lookAt(origin,goal)*CFrame.Angles(0,0,t*10)
			if pose then pose.direction=frame.LookVector end
			source.CFrame=frame
			if orbit then orbit(frame*CFrame.new(0,0,-1),-t*5) end
			local distance=(goal-origin).Magnitude
			local function helix(u:number)
				local angle=math.pi*4*u-t*11
				local r=scale*.62*math.sin(u*math.pi)
				return frame:PointToWorldSpace(Vector3.new(r*math.cos(angle),r*math.sin(angle),-u*distance))
			end
			for i,bead in coils do
				local from,to=helix((i-1)/#coils),helix(i/#coils)
				bead.CFrame=CFrame.lookAt((from+to)*.5,to)
				bead.Size=Vector3.new(.1*scale,.1*scale,(to-from).Magnitude+.04)
			end
			tip.CFrame=CFrame.new(goal)*frame.Rotation
			rune.CFrame=frame*CFrame.new(0,0,-.75)*CFrame.Angles(0,0,-t*7)
			spiral.CFrame=frame*CFrame.new(0,0,-.85)*CFrame.Angles(0,0,-t*17)
			if a>=1 then stop() end
			return true
		end
	end)
end

local function bloom(base:Vector3,height:number,heal:number,color:Color3,mine:boolean,stars:number)
	Fx.heal(base,height,color)
	if mine and heal>0 then Juice.worldText(base+up*(height+1),"+"..heal,color,36) end
	animate(1.15,function(folder)
		local petals={}
		local orbit=constellation(folder,color,stars,3.2+.23*stars)
		for i=1,7+2*stars do
			local leaf=part(folder,color:Lerp(white,i%3*.22),Vector3.one)
			leaf.Shape=Enum.PartType.Ball
			table.insert(petals,leaf)
		end
		return function(a,t)
			local open=1-(1-a)^5
			if orbit then orbit(CFrame.new(base+up*(.22+a*height))*CFrame.Angles(-math.pi/2,0,0),t*4) end
			for i,p in petals do
				p.Size=Vector3.new(.87,.1,2.5+.23*(stars-1))*math.max(.06,open)
				p.Transparency=.28+.72*a^2
				p.CFrame=CFrame.new(base+up*(.18+2*a*a))*CFrame.Angles(0,i*math.pi*2/#petals+t,0)
					*CFrame.Angles(1.25-open+.63*a,0,0)*CFrame.new(0,0,-1.66*open)
			end
			return true
		end
	end)
end

function Effects.show(msg:any,wild:Model?,pet:any,allies:{Vector3}?,stars:number)
	local id,phase,uid=msg.Id,msg.Phase,msg.UserId
	local def=Spells.Defs[id]
	if not def then return end
	local kind=def.Kind
	local level=math.clamp(math.floor(tonumber(msg.Mastery) or 1),1,Spells.Mastery.Max)
	local color=def.Color:Lerp(white,if level==2 or level==4 then .1 else 0)
	local mine=uid==Players.LocalPlayer.UserId
	if phase=="Stop" then
		if kind=="Stream" then streams[uid]=nil else buffs[uid]=nil end
		return
	elseif phase=="Aim" then
		local stream=streams[uid]
		if stream then stream.Goal,stream.Hit,stream.Origin,stream.Normal=msg.Goal,msg.Hit,msg.Origin,msg.Normal end
		return
	elseif msg.Damage then
		if not wild or not wild.Parent then return end
		local at=center(wild,Vector3.zero)
		local big=kind=="Projectile" and phase=="Impact"
		if big and (id=="Vines" or id=="Spark") then
			local cf,size=wild:GetBoundingBox()
			at=cf.Position
			local ground=at-up*size.Y*.5
			local radius=math.clamp(math.max(size.X,size.Z)*.5,1,7)
			local count=(if level>=5 then 6 elseif level>=3 then 4 else 2)+stars-1
			if id=="Vines" then
				Rx.vines(ground,size.Y,radius,count,id)
				Audio.playAt("Foliage",at,{pitch=.84})
			else
				for i=1,count do
					local theta=i*2*math.pi/count
					Rx.arc(at,at+Vector3.new(math.cos(theta),math.sin(theta*3+.6),math.sin(theta))*(radius+1),.15,color)
				end
				Audio.playAt("CaptureHit",at,{pitch=1.7,volume=.46})
			end
			Fx.shockwave(ground,color,radius+count*.56)
			Juice.burst(at,color,8+count,"spark",.84)
			if mine then Juice.shake(.12) end
		elseif big then
			Fx.spell(at,color,true)
			local ground=wild:GetPivot().Position
			Fx.shockwave(ground,color,6+level+stars-1)
			if level>=3 then Fx.impact(at,color,1.3) end
			if level>=5 then Fx.groundBreak(ground,color,13) end
			Audio.playAt("CaptureHit",at,{pitch=.67})
			if mine then Juice.shake(.29) end
		else
			Juice.burst(at,color,6,"spark")
			Juice.burst(at,color,1,"flash",.5)
			Audio.playAt("Hit",at,{pitch=if kind=="Stream" then 1.45 else .85,volume=.24})
		end
		if mine and msg.Damage>0 then
			local suffix=if msg.Element=="Strong" then " "..Locale.t("magic.strong") elseif msg.Element=="Weak" then " "..Locale.t("magic.weak") else ""
			Juice.worldText(at+up*(wild:GetExtentsSize().Y*.54+1),tostring(msg.Damage)..suffix,color,if big then 42 else 27)
		end
		return
	end
	local caster=Players:GetPlayerByUserId(uid)
	local char=caster and caster.Character
	local hand=char and (char:FindFirstChild("RightHand") or char:FindFirstChild("Right Arm")) :: BasePart?
	local origin=if hand then hand.Position else msg.Origin
	if char then
		local delta=if msg.Goal then msg.Goal-msg.Origin else up
		Feedback.cast(char,if delta.Magnitude>.01 then delta.Unit else up,mine,false,id,color,level)
	end
	if kind=="Stream" then streamFx(msg,char,hand,color,level,stars) return end
	if kind=="Projectile" then
		projectile(msg,origin,color,level,stars)
	elseif kind=="Heal" then
		local team=Spells.form(level,id,"Team",false)
		if pet then bloom(pet.Pos,pet.Height,msg.Heal or 0,color,mine and not team,stars) end
		if level>=3 then
			local centerPos=if char then char:GetPivot().Position-up*2.7 elseif pet then pet.Pos else nil
			if centerPos then
				local radius=10
				if team and allies then
					for _,pos in allies do
						radius=math.max(radius,(pos-centerPos).Magnitude+2)
						Fx.heal(pos,3,color)
					end
				end
				Fx.shockwave(centerPos,color,math.min(radius,38))
				if team and mine and msg.Heal>0 then
					Juice.worldText(centerPos+up*7,Locale.t("magic.groupHeal",{n=msg.Heal}),color,31)
				end
				if level>=5 then
					Juice.column(centerPos,5,color)
					Fx.shockwave(centerPos,color:Lerp(white,.45),math.min(radius*1.5,46))
				end
			end
		end
		if char then
			local base=char:GetPivot().Position-up*2.8
			bloom(base,5,msg.Tamer,color,mine,stars)
			Audio.playAt("Sparkle",base,{pitch=1.34})
		end
	elseif kind=="Buff" and pet then
		buffs[uid]=msg
		Audio.playAt("CaptureHit",pet.Pos,{pitch=1.6})
		Juice.burst(pet.Pos+up*pet.Height*.5,color,9,"lightning")
		local duration=def.Duration+Spells.form(level,id,"Duration",0)
		animate(duration,function(folder)
			local rune=seal(folder,color,math.clamp(pet.Height+2,4,10),Juice.PFX.ritual)
			local halo=if level>=3 then seal(folder,color,pet.Height+3,Juice.PFX.wind) else nil
			local outer=if level>=5 then seal(folder,color:Lerp(white,.4),pet.Height+5,Juice.PFX.hexagon) else nil
			local orbit=constellation(folder,color,stars,math.clamp(pet.Height*.6+1,2,6))
			local nextBolt=0
			return function(a,t)
				if buffs[uid]~=msg or not pet.Model.Parent or a>=1 then
					if buffs[uid]==msg then buffs[uid]=nil end
					return false
				end
				if orbit then orbit(CFrame.new(pet.Pos+up*pet.Height*(.4+.14*math.sin(t*3)))*CFrame.Angles(-math.pi/2,0,0),t*3) end
				rune.CFrame=CFrame.new(pet.Pos+up*.15)*CFrame.Angles(-math.pi/2,0,t*2)
				if halo then halo.CFrame=CFrame.new(pet.Pos+up*(.6+.4*math.sin(t*5)))*CFrame.Angles(-math.pi/2,0,-t*4) end
				if outer then outer.CFrame=CFrame.new(pet.Pos+up*(pet.Height*.56))*CFrame.Angles(-math.pi/2+.24,0,t*4) end
				if t>=nextBolt then
					nextBolt=t+.42-.045*(stars-1)
					Juice.burst(pet.Pos+up*pet.Height*.5,color,2,"lightning",.7)
				end
				return true
			end
		end)
	end
end
return Effects
