--!strict
-- Coordenadas no espaço do Body, em alturas de malha. Convertemos para o
-- referencial de repouso do osso uma única vez (inclusive nos GLBs invertidos).
local RunService = game:GetService("RunService")
local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local FormFx = {}
local v = Vector3.new
local white = Color3.new(1,1,1)
local textures: {[string]:number} = {
	glow=12082081459, star=17087151546, ripple=16954602535, smoke=14595543880,
	leaf=91438805053805, bubble=16951115765, spark=17086409913,
}
type Form = {kind:string, element:string, stage:number, top:Vector3, detail:Vector3?}
local forms: {[string]:Form} = {}
local function define(key:string, kind:string, element:string, top:Vector3, detail:Vector3?)
	local stage = if key:match("_Adulto$") then 3 elseif key:match("_Jovem$") then 2 else 1
	forms[key] = {kind=kind, element=element, stage=stage, top=top, detail=detail}
end

define("Wick","fire","Igneous",v(0,.39,0),v(0,-.14,-.36))
define("Wick_Jovem","fire","Igneous",v(0,.37,0),v(0,-.04,-.23))
define("Wick_Adulto","fire","Igneous",v(0,.41,0),v(0,.1,-.19))
define("Eclipse","moon","Astral",v(0,.23,-.1))
define("Eclipse_Jovem","moon","Astral",v(0,.37,0),v(0,.14,.08))
define("Eclipse_Adulto","moon","Astral",v(0,.24,-.08),v(0,.18,.13))
define("Chime","song","Arcane",v(0,.43,0),v(0,-.2,-.44))
define("Chime_Jovem","song","Arcane",v(0,.4,-.27),v(.294,-.095,-.04))
define("Chime_Adulto","song","Arcane",v(0,.4,-.52),v(.31,-.06,-.2))
define("Dewy","dew","Abyssal",v(.2,.19,-.3))
define("Dewy_Jovem","dew","Abyssal",v(.49,.22,-.14),v(.61,.12,-.55))
define("Dewy_Adulto","dew","Abyssal",v(.32,.25,-.51),v(.44,.12,-.72))
define("Loom","silk","Arcane",v(0,0,-.25))
define("Loom_Jovem","silk","Arcane",v(0,.25,-.56))
define("Loom_Adulto","silk","Arcane",v(0,.26,-.47))
define("Void_Jovem","void","Void",v(0,.39,0),v(.19,-.31,0))
define("Void_Adulto","void","Void",v(0,.38,0),v(.44,-.18,0))
define("Runebark","roots","Sylvan",v(0,.03,-.61),v(.34,-.32,-.46))
define("Bark_Jovem","buds","Sylvan",v(.26,.41,0))
define("Bark_Adulto","leaves","Sylvan",v(.28,.34,0))
define("Mossy_Jovem","buds","Sylvan",v(.19,.39,.07))
define("Mossy_Adulto","leaves","Sylvan",v(.21,.35,.08))
define("Grumble_Jovem","dust","Titanic",v(.34,-.23,0))
define("Grumble_Adulto","dust","Titanic",v(.47,-.19,0))
define("Shroom_Jovem","spores","Sylvan",v(.3,.15,0))
define("Shroom_Adulto","spores","Sylvan",v(.29,.28,0))
define("Sylvar_Jovem","buds","Astral",v(.13,.34,-.24))
define("Sylvar_Adulto","buds","Astral",v(.17,.36,-.08))

type Layer = {
	a:Attachment, origin:CFrame, texture:string, size:number, speed:number, rate:number,
	angle:number, radius:number, emitter:ParticleEmitter?, image:ImageLabel?, color:Color3,
}
export type State = {
	body:BasePart, form:Form, layers:{Layer}, light:PointLight?, trail:Trail?,
	nextTime:number, lod:number, lastBeat:number, view:ViewportFrame?, furious:boolean,
}

local function anchor(body:BasePart, root:Bone, name:string, pos:Vector3):Attachment
	local bone = root:FindFirstChild(name)
	local parent = if bone and bone:IsA("Bone") then bone else root
	local a = Instance.new("Attachment")
	a.Name = "FormFx"
	a.CFrame = parent.WorldCFrame:ToObjectSpace(body.CFrame*CFrame.new(pos*body.Size.Y))
	a.Parent = parent
	return a
end

local function silk(a:Attachment,b:Attachment,h:number,color:Color3):Beam
	local beam = Instance.new("Beam")
	beam.Attachment0,beam.Attachment1 = a,b
	beam.Width0,beam.Width1 = h*.004,h*.001
	beam.Color = ColorSequence.new(color,white)
	beam.Transparency = NumberSequence.new(.23,.78)
	beam.LightEmission,beam.FaceCamera = 1,true
	beam.Enabled = false
	beam.Parent = a
	return beam
end

local fade = NumberSequence.new({NumberSequenceKeypoint.new(0,1),NumberSequenceKeypoint.new(.18,.08),NumberSequenceKeypoint.new(1,1)})
local function build(model:Model,view:ViewportFrame?):State?
	local body = model.PrimaryPart
	local root = body and body:FindFirstChild("PoseRoot")
	local form = forms[model:GetAttribute("PoseKey") or model.Name]
	if not form or not body or not root or not root:IsA("Bone") then return nil end
	-- Reentrada por streaming ou clone de um modelo que já passou pelo cliente.
	for _,item in root:GetDescendants() do
		if item.Name=="FormFx" and item:IsA("Attachment") then item:Destroy() end
	end
	local state:State = {body=body,form=form,layers={},nextTime=0,lod=-1,lastBeat=-1,view=view,furious=false}
	local h,k,n = body.Size.Y,form.kind,form.stage
	local c = Config.Elements.ById[form.element].Color
	local pale = c:Lerp(white,.59)
	local top,detail = form.top,form.detail or Vector3.zero
	local function add(bone:string,p:Vector3,tex:string,size:number,rate:number,speed:number,color:Color3,radius:number?,angle:number?):Attachment
		local a = anchor(body,root,bone,p)
		local l:Layer = {a=a,origin=a.CFrame,texture=tex,size=size,speed=speed,rate=rate,
			angle=angle or 0,radius=radius or 0,color=color}
		table.insert(state.layers,l)
		local texture = "rbxassetid://"..textures[tex]
		if view then
			local img = Instance.new("ImageLabel")
			img.Name = "FormFx"
			img.BackgroundTransparency, img.Visible = 1,false
			img.AnchorPoint = Vector2.new(.5,.5)
			img.Image,img.ImageColor3,img.ZIndex = texture,color,view.ZIndex+1
			img.Parent = view
			l.image = img
		else
			local e = Instance.new("ParticleEmitter")
			e.Enabled,e.Texture,e.Rate = false,texture,rate
			e.Color = ColorSequence.new(color)
			e.LightInfluence,e.LightEmission = 0,if tex=="smoke" then 0 elseif tex=="leaf" then .2 else .85
			e.LockedToPart = speed==0
			e.Lifetime = NumberRange.new(if tex=="ripple" then .68 elseif speed==0 then .23 elseif tex=="leaf" then 1.7 else .93)
			e.Speed = NumberRange.new(math.abs(speed)*h*.6,math.abs(speed)*h)
			e.EmissionDirection = if speed<0 then Enum.NormalId.Bottom else Enum.NormalId.Top
			e.SpreadAngle = Vector2.new(24,24)
			e.Size = if tex=="ripple" or tex=="smoke" then NumberSequence.new(.02*h,size*h)
				else NumberSequence.new(size*h,if speed==0 then size*h else .012*h)
			if tex=="glow" then e.ZOffset = .065*h end
			e.Transparency = if tex=="ripple" then NumberSequence.new(.15,1) else fade
			if tex=="leaf" then e.RotSpeed = NumberRange.new(-140,140) end
			e.Parent = a
			l.emitter = e
		end
		return a
	end
	local function light(a:Attachment)
		if view then return end
		local lamp = Instance.new("PointLight")
		lamp.Color,lamp.Range,lamp.Enabled = c,math.min(12,h*.85),false
		lamp.Parent = a
		state.light = lamp
	end
	if k=="fire" then
		add("Crown",top,"glow",.22+.04*n,12,0,c)
		add("Crown",top,"spark",.055,2+n,.38,pale)
		light(add("PoseRoot",detail,"glow",.11+.06*n,13,0,c))
		if n==3 then
			for sign=-1,1,2 do add("PoseRoot",v(.33*sign,.18,0),"star",.044,4,.29,pale) end
		end
	elseif k=="moon" then
		add("Crown",top,"glow",.24,10,0,pale)
		for i=1,n+1 do
			add("Crown",top,"star",.06,12,0,pale,.15,i*2*math.pi/(n+1))
		end
		if n>1 then
			for i=1,n*2 do
				add("PoseRoot",detail,"glow",.135,12,0,c,if n==3 then .31 else .27,i*math.pi/n)
			end
		end
	elseif k=="song" then
		add("PoseRoot",detail,"ripple",.32+.12*n,0,0,pale)
		if n>1 then add("PoseRoot",detail*v(-1,1,1),"ripple",.32+.12*n,0,0,pale) end
		for sign=-1,1,2 do add("Crown",top+v(sign*.095,0,0),"star",.095,3+n,.08,pale) end
	elseif k=="dew" then
		local leaf = if n==2 then "PoseRoot" else "Crown"
		add(leaf,top,"glow",.14,10,0,pale)
		add(leaf,top,"spark",.047,n,-.49,pale)
		if n>1 then
			for sign=-1,1,2 do
				local p = detail*v(sign,1,1)
				add("Crown",p,"bubble",.06,n-1,.25,pale)
				add("Crown",p,"glow",.17,10,0,c)
			end
		end
	elseif k=="silk" then
		light(add(if n==1 then "PoseRoot" else "Crown",top,"glow",.32,11,0,pale))
		for sign=-1,1,2 do
			local x = sign*(if n==2 then .36 else .27)
			local a = add("PoseRoot",v(x,.12,if n==1 then -.17 else 0),"star",.056,n+1,-.25,pale)
			if not view then
				local b = anchor(body,root,"PoseRoot",v(if n==1 then -x*.54 else x*.78,-.24,if n==1 then -.27 else .46))
				silk(a,b,h,pale)
			end
		end
		if n==3 and not view then
			local trail = Instance.new("Trail")
			trail.Attachment0 = anchor(body,root,"PoseRoot",v(-.14,-.18,.51))
			trail.Attachment1 = anchor(body,root,"PoseRoot",v(.14,-.18,.51))
			trail.Color,trail.Transparency = ColorSequence.new(pale),NumberSequence.new(.55,1)
			trail.LightEmission,trail.Lifetime,trail.Enabled = 1,.32,false
			trail.WidthScale = NumberSequence.new(1,0)
			trail.Parent = trail.Attachment0
			state.trail = trail
		end
	elseif k=="void" then
		for sign=-1,1,2 do
			add(if sign<0 then "SleeveL" else "SleeveR",detail*v(sign,1,1),"smoke",.14,2*n,.15,c:Lerp(Color3.new(),.74))
			add("Crown",top+v(sign*.045*n,0,0),"star",.065,n,.12,pale)
		end
	elseif k=="roots" then
		light(add("Crown",top,"glow",.28,12,0,c))
		for sign=-1,1,2 do
			add(if sign<0 then "ArmL" else "ArmR",detail*v(sign,1,1),"glow",.23,12,0,c)
		end
	else
		for sign=-1,1,2 do
			local bone = if k=="dust" then (if sign<0 then "ArmL" else "ArmR")
				elseif (model:GetAttribute("PoseKey") or model.Name):match("^Mossy") then "PoseRoot" else "Crown"
			add(bone,top*v(sign,1,1),if k=="leaves" then "leaf" elseif k=="buds" then "star" else "glow",
				if k=="leaves" then .074 else .045, .38*n, if k=="leaves" then -.48 elseif k=="dust" then -.18 else .15,
				if k=="leaves" then c else pale)
		end
	end
	return state
end

function FormFx.attach(model:Model):State?
	return build(model,nil)
end

-- Mesma fase para a batida e a inclinação dos cristais.
function FormFx.beat(clock:number):number
	return clock*1.32
end

local function project(view:ViewportFrame,l:Layer,clock:number,pulse:number,h:number)
	local camera,img = view.CurrentCamera,l.image
	if not camera or not img then return end
	local bone = l.a.Parent
	if not bone or not bone:IsA("Bone") then img.Visible = false return end
	local p = (bone.TransformedWorldCFrame*l.a.CFrame).Position
	local age = (clock*math.max(.5,l.rate*.35)+l.origin.X*3)%1
	local size,alpha = l.size,.28+.36*pulse
	if l.texture=="ripple" then
		age = FormFx.beat(clock)%1
		size *= age
		alpha = 1-age
	elseif l.speed~=0 then
		p += Vector3.yAxis*l.speed*age*h
		alpha = math.sin(math.pi*age)
	end
	local q = camera.CFrame:PointToObjectSpace(p)
	local bounds = view.AbsoluteSize
	if q.Z>=0 then img.Visible = false return end
	local pixels = bounds.Y/(-2*q.Z*math.tan(math.rad(camera.FieldOfView*.5)))
	local x,y = bounds.X*.5+q.X*pixels,bounds.Y*.5-q.Y*pixels
	img.Visible = q.Z<0 and x>0 and x<bounds.X and y>0 and y<bounds.Y
	if img.Visible then
		local d = size*pixels*h
		img.Position,img.Size = UDim2.fromOffset(x,y),UDim2.fromOffset(d,d)
		img.ImageTransparency = 1-alpha
	end
end

function FormFx.update(s:State,t:number,clock:number,move:number,idle:number)
	if t<s.nextTime then return end
	local body,view = s.body,s.view
	local camera = workspace.CurrentCamera
	local d = if camera and not view then (body.Position-camera.CFrame.Position).Magnitude else 0
	local lod = if d>=170 or body.LocalTransparencyModifier>=.99 or body.Transparency>=.99 then 2 elseif d>=85 then 1 else 0
	s.nextTime = t+(if lod==2 then .16 elseif lod==1 then .1 elseif view then .066 else .033)
	local changed = lod~=s.lod
	s.lod = lod
	if lod==2 and not changed then return end
	local k = s.form.kind
	local pulse = .5+.5*math.sin(clock*(if s.furious then 6.6 else 2.55))
	if k=="fire" then pulse = math.clamp(pulse+.28*math.sin(clock*21),0,1) end
	if s.light then
		s.light.Enabled = lod==0
		s.light.Brightness = (.25+.95*pulse)*(if k=="fire" then s.form.stage*.76 elseif k=="silk" then .45 else 1.3)
	end
	if s.trail then s.trail.Enabled = lod==0 and move>.18 end
	local beat = math.floor(FormFx.beat(clock))
	for _,l in s.layers do
		local e = l.emitter
		if changed and l.image and lod==2 then l.image.Visible = false end
		if changed and e then
			e.Enabled = lod<2 and l.rate>0
			e.Rate = l.rate*(if lod==1 then .35 else 1)
			if lod==2 then e:Clear() end
			local beam = l.a:FindFirstChildOfClass("Beam")
			if beam then beam.Enabled = lod==0 end
		end
		if lod==2 then continue end
		if l.radius>0 then
			local halo = l.texture=="glow"
			local a = l.angle+clock*(if halo then .47 else 1.5)
			local r = l.radius*body.Size.Y
			l.a.CFrame = l.origin*CFrame.new(r*math.cos(a),r*math.sin(a)*(if halo then 1 else .43),if halo then 0 else r*math.sin(a))
			if halo and s.form.stage==3 and e then
				e.LightEmission = pulse
				e.Brightness = .12+1.8*pulse
			end
		elseif e and l.texture=="glow" and l.speed==0 then
			e.Brightness = .34+1.3*pulse
		elseif e and l.texture=="ripple" and beat~=s.lastBeat and (idle>.6 or beat%2==0) then
			e:Emit(1)
		end
		if view then project(view,l,clock,pulse,body.Size.Y) end
	end
	s.lastBeat = beat
end

-- Prévias e revelações sem CreaturePose. Um único relógio, só enquanto houver clones.
local previews:{[Model]:State} = {}
local connection:RBXScriptConnection?
local function visible(view:ViewportFrame):boolean
	if view.AbsoluteSize.Y<=0 then return false end
	local parent:Instance? = view
	while parent do
		if parent:IsA("GuiObject") and not parent.Visible then return false end
		if parent:IsA("LayerCollector") then return parent.Enabled end
		parent = parent.Parent
	end
	return false
end
function FormFx.preview(model:Model)
	if previews[model] then return end
	local view = model:FindFirstAncestorWhichIsA("ViewportFrame")
	local state = build(model,view)
	if not state then return end
	previews[model] = state
	if connection then return end
	connection = RunService.Heartbeat:Connect(function()
		local t = os.clock()
		for m,s in previews do
			if not m.Parent or not s.body.Parent or (s.view and not m:IsDescendantOf(s.view)) then
				for _,l in s.layers do
					if l.image then l.image:Destroy() end
					if l.a.Parent then l.a:Destroy() end
				end
				previews[m] = nil
			elseif t>=s.nextTime and (not s.view or visible(s.view)) then
				FormFx.update(s,t,t,0,1)
			elseif t>=s.nextTime then
				s.nextTime = t+.15
			end
		end
		if not next(previews) and connection then
			connection:Disconnect()
			connection = nil
		end
	end)
end

return FormFx
