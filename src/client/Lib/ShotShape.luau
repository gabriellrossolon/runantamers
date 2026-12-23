--!strict
-- Silhuetas em escala unitária. A frente é -Z, e as peças só nascem na soltura.
local Shape = {}
local v, cf, rot = Vector3.new, CFrame.new, CFrame.Angles
local rgb = Color3.fromRGB
local neon, slate = Enum.Material.Neon, Enum.Material.Slate
local ball, wedge = Enum.PartType.Ball, Enum.PartType.Wedge
local white = rgb(255,250,216)

local function piece(m: Model, size: Vector3, pose: CFrame, color: Color3, material: Enum.Material, form: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true,false,false,false,false
	p.Shape = form or Enum.PartType.Block
	p.Size, p.CFrame, p.Color, p.Material = size,pose,color,material
	p.Parent = m
	return p
end

-- Blocos de ardósia quebrados, com uma fenda luminosa entre as placas de musgo.
local function rock(m: Model, moss: Color3, lite: boolean)
	piece(m,v(.83,.7,.78),rot(.22,.4,-.24),rgb(83,75,90),slate)
	piece(m,v(.72,.78,.72),cf(.07,.03,.02)*rot(-.24,-.38,.36),rgb(117,108,122),slate)
	piece(m,v(.7,.44,.83),cf(-.1,.16,0)*rot(.36,-.22,-.17),rgb(103,96,111),slate,wedge)
	if lite then return end
	piece(m,v(.53,.13,.56),cf(.06,.388,.06)*rot(-.24,-.38,.36),moss,Enum.Material.Grass)
	piece(m,v(.22,.29,.52),cf(-.35,.14,0)*rot(.54,.25,.6),rgb(66,59,81),slate)
	piece(m,v(.85,.039,.76),rot(-.13,.32,.47),rgb(168,255,70),neon)
end

-- Lâminas curvas compostas por segmentos tangentes.
local function crescent(m: Model, color: Color3, tilt: number, width: number)
	for i=-2,2 do
		local a = i*.53
		piece(m,v(.09,.37-.04*math.abs(i),width*(1-.31*math.abs(i))),
			rot(0,0,tilt)*cf(0,0,.25)*rot(a,0,0)*cf(0,0,-.55),color,neon)
	end
end

function Shape.make(kind: string, size: number, color: Color3, lite: boolean): (Model,Part)
	local m = Instance.new("Model")
	m.Name = "Shot_"..kind
	local core = piece(m,Vector3.one*.08,CFrame.identity,color,neon)
	core.Transparency = 1
	m.PrimaryPart = core
	local pale = color:Lerp(white,.53)
	if kind=="Rock" then
		rock(m,rgb(107,153,44),lite)
	elseif kind=="Note" then
		-- Colcheia dupla virada para a câmera.
		for i=-1,1,2 do
			local x,y = i*.235,i*.065
			piece(m,v(.32,.24,.2),cf(x-.09,y-.29,0)*rot(0,0,.4),pale,neon,ball)
			piece(m,v(.075,.68,.08),cf(x,y+.04,0),color,neon)
		end
		piece(m,v(.56,.145,.09),cf(0,.36,0)*rot(0,0,.27),color,neon)
	elseif kind=="Wind" or kind=="Moon" then
		crescent(m,pale,if kind=="Wind" then 1.05 else .25,.21)
		if kind=="Moon" then
			piece(m,Vector3.one*.23,cf(0,0,.14),color,neon,ball)
		elseif not lite then
			piece(m,v(.07,.9,.08),cf(0,0,-.12)*rot(0,0,1.05),color,neon)
		end
	elseif kind=="Thorn" or kind=="Silk" then
		local silk = kind=="Silk"
		for i=0,2 do
			local pose = rot(0,0,i*2*math.pi/3)
			if silk then
				piece(m,v(.085,.085,1.18),pose*cf(0,.19,0)*rot(.32,0,0),pale,neon)
			else
				piece(m,v(.22,.28,1.15),pose*cf(0,.07,0),if i==0 then pale else color,neon,wedge)
			end
		end
		if silk then piece(m,Vector3.one*.27,cf(0,0,-.51),color,neon,ball) end
	elseif kind=="Seed" then
		piece(m,v(.54,.54,.86),CFrame.identity,rgb(163,98,42),Enum.Material.Wood,ball)
		for i=-1,1,2 do
			piece(m,v(.22,.14,.64),cf(i*.2,0,.44)*rot(0,i*.68,0),color,neon,ball)
		end
	elseif kind=="Spore" then
		piece(m,Vector3.one*.68,CFrame.identity,color,Enum.Material.SmoothPlastic,ball)
		for i=1,5 do
			piece(m,Vector3.one*.21,rot(0,0,i*1.257)*cf(0,.33,0),pale,neon,ball)
		end
	else
		local dark = kind=="Shadow"
		local water = kind=="Water"
		piece(m,v(.68,.68,if water then .97 else .68),CFrame.identity,
			if dark then rgb(28,13,54) else pale,if dark then Enum.Material.SmoothPlastic else neon,ball)
		if dark then
			for i=-1,1,2 do
				piece(m,v(.09,.87,.82),rot(.4,0,i*.76),color,neon,Enum.PartType.Cylinder)
			end
		elseif kind=="Fire" or water then
			for i=0,2 do
				local pose = rot(0,0,i*2*math.pi/3)*cf(0,.16,.31)
				if water then
					piece(m,v(.22,.22,.68),pose*rot(-.38,0,0),color,Enum.Material.Glass,ball)
				else
					piece(m,v(.32,.38,1.14-i*.15),pose*rot(math.pi,0,0),if i==0 then rgb(255,66,12) else color,neon,wedge)
				end
			end
		end
	end
	m:ScaleTo(size)
	return m,core
end

return Shape
