--!strict
-- Símbolos locais, separados do rig para não alterar a caixa usada pelo combate.
local Juice = require(script.Parent.Juice)
local Signals = {}
type Signal = { kind: string, start: number, duration: number, height: number, parts: {Model} }
local active: {[Model]: Signal} = {}
local ink = Color3.fromRGB(34, 23, 54)
local gold = Color3.fromRGB(255, 157, 18)
local ice = Color3.fromRGB(62, 213, 255)
local white = Color3.fromRGB(255, 251, 207)

local function piece(group: Model, cf: CFrame, size: Vector3, color: Color3, round: boolean?)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Material = if color == ink then Enum.Material.SmoothPlastic else Enum.Material.Neon
	p.CFrame, p.Size, p.Color = cf, size, color
	if round then
		if size.X == size.Y and size.X == size.Z then
			p.Shape = Enum.PartType.Ball
		else
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = p
		end
	end
	p.Parent = group
end

local function gem(group: Model, x: number, y: number, w: number, h: number, color: Color3, angle: number?)
	local cf = CFrame.new(x,y,0) * CFrame.Angles(0,0,angle or 0)
	piece(group, cf, Vector3.new(w+.15,h+.15,.46), ink, true)
	piece(group, cf * CFrame.new(0,0,.12), Vector3.new(w,h,.47), color, true)
	piece(group, cf * CFrame.new(-w*.12,h*.16,.32), Vector3.new(w*.29,h*.29,.09), white, true)
end

local function build(kind: string): Model
	local group = Instance.new("Model")
	group.Name = "Signal_" .. kind
	if kind == "Stun" then
		-- Cada ponta usa dois triângulos com o eixo de espessura voltado para a câmera.
		for _, border in {true,false} do
			local h = if border then .75 else .59
			local z = if border then 0 else .09
			for i=1,5 do
				local base = CFrame.new(0,0,z) * CFrame.Angles(0,0,i*math.pi*.4)
				for _, side in {-1,1} do
					local triangle = Instance.new("WedgePart")
					triangle.Anchored = true
					triangle.CanCollide, triangle.CanQuery, triangle.CanTouch, triangle.CastShadow = false,false,false,false
					triangle.Size = Vector3.new(.14,h,h*.34)
					triangle.CFrame = base * CFrame.new(side*h*.17,h*.31,0) * CFrame.Angles(0,-side*math.pi/2,0)
					triangle.Color = if border then ink else gold
					triangle.Material = if border then Enum.Material.SmoothPlastic else Enum.Material.Neon
					triangle.Parent = group
				end
			end
		end
		piece(group,CFrame.new(0,0,.16),Vector3.new(.33,.33,.12),white,true)
	elseif kind == "Notice" then
		-- Gancho arredondado e ponto separado.
		for _, back in {true,false} do
			local d = if back then .52 else .35
			for i=0,12 do
				local a = math.rad(164 - 255*i/12)
				piece(group,CFrame.new(.52*math.cos(a),.49+.51*math.sin(a),if back then 0 else .14),
					Vector3.one*d,if back then ink else gold,true)
			end
		end
		gem(group,0,-.82,.38,.38,gold)
	else
		local color = if kind == "Flee" then ice else Color3.fromRGB(255,63,61)
		gem(group,0,.46,.6,1.75,color)
		gem(group,0,-.93,.56,.56,color)
		if kind == "Flee" then
			gem(group,.88,.44,.35,.83,ice,-.62)
			gem(group,1.12,-.31,.26,.55,ice,-1.14)
		else
			for _, side in {-1,1} do
				gem(group,.85*side,.78,.22,.66,gold,-.74*side)
			end
		end
	end
	group.WorldPivot = CFrame.identity
	group.Parent = Juice.folder()
	return group
end

function Signals.clear(model: Model)
	local s = active[model]
	if not s then return end
	for _, group in s.parts do group:Destroy() end
	active[model] = nil
end

function Signals.show(model: Model, kind: string, duration: number)
	if kind ~= "Stun" and (model:GetAttribute("Stunned") or model:GetAttribute("ReservedBy")) then return end
	local old = active[model]
	if old and kind == "Notice" then return end
	Signals.clear(model)
	local camera = workspace.CurrentCamera
	if kind ~= "Stun" and camera and (camera.CFrame.Position-model:GetPivot().Position).Magnitude > 110 then return end
	local parts = {}
	for i=1, if kind == "Stun" then 3 else 1 do parts[i] = build(kind) end
	active[model] = {kind=kind, start=os.clock(), duration=duration, height=model:GetExtentsSize().Y, parts=parts}
	Signals.step(model, os.clock())
end

function Signals.step(model: Model, t: number): boolean
	local s = active[model]
	local camera = workspace.CurrentCamera
	if not s or not camera then return false end
	local age = math.max(0,t-s.start)
	if age >= s.duration or (s.kind ~= "Stun" and model:GetAttribute("ReservedBy")) then
		Signals.clear(model)
		return false
	end
	local stun = s.kind == "Stun"
	local center = model:GetPivot().Position + Vector3.yAxis * s.height
	local distance = (camera.CFrame.Position-center).Magnitude
	local size = math.clamp(distance/20,1,2.5) * (if stun then .82 else 1)
	center += Vector3.yAxis * (if stun then .92 + .48*size else .55 + 1.42*size)
	local pop = math.min(1,age/.13) + .18*math.sin(math.clamp((age-.13)/.2,0,1)*math.pi)
	local shrink = math.clamp((s.duration-age)/.18,0,1)
	for i, group in s.parts do
		local a = age*3.6 + i*math.pi*2/3
		local offset = if stun then camera.CFrame:VectorToWorldSpace(Vector3.new(1.65*math.cos(a),.75*math.sin(a),1.05*math.sin(a)) * size)
			else Vector3.yAxis * (.18*math.sin(age*7) + .46*(1-shrink))
		local tilt = if stun then a*.55 elseif s.kind == "Notice" then .29*math.sin(age*5)
			else .16*math.sin(29*age)*math.exp(-age*3)
		local scale = math.max(.04,size*pop*shrink)
		if math.abs(group:GetScale()-scale) > .025 then group:ScaleTo(scale) end
		group:PivotTo(CFrame.new(center+offset)*camera.CFrame.Rotation*CFrame.Angles(0,0,tilt))
	end
	return true
end

return Signals
