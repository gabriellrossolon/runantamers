--!strict
-- A chama se curva no plano da câmera. Os dois lados têm ritmos diferentes.
local Soul = {}
local mint = Color3.fromRGB(125, 255, 242)
local blue = Color3.fromRGB(56, 147, 255)
local violet = Color3.fromRGB(102, 65, 230)

local function tongue(core: BasePart, x: number, height: number, width: number, tint: Color3)
	local base = Instance.new("Attachment")
	local tip = Instance.new("Attachment")
	base.Parent, tip.Parent = core, core
	local beam = Instance.new("Beam")
	beam.Attachment0, beam.Attachment1 = base, tip
	beam.Width0, beam.Width1 = width, .006
	beam.CurveSize0, beam.CurveSize1 = height*.52, height*.4
	beam.Color = ColorSequence.new(tint, mint)
	beam.Transparency = NumberSequence.new(.03, .2)
	beam.LightEmission, beam.LightInfluence = .18, 0
	beam.FaceCamera = true
	beam.Segments = 12
	beam.Enabled = false
	beam.Parent = core
	return {Base=base, Tip=tip, Beam=beam, X=x, Height=height}
end

function Soul.new(core: BasePart)
	local plane = Instance.new("Part")
	plane.Name = "SoulMask"
	plane.Anchored = true
	plane.CanCollide, plane.CanTouch, plane.CanQuery, plane.CastShadow = false, false, false, false
	plane.Transparency = 1
	plane.Size = Vector3.new(1,1,.02)
	plane.Parent = core
	local face = Instance.new("SurfaceGui")
	face.Face = Enum.NormalId.Front
	face.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	face.CanvasSize = Vector2.new(256,256)
	face.Name = "LostSoul"
	face.Enabled = false
	face.LightInfluence = 0
	face.MaxDistance = 90
	local function oval(x: number, y: number, w: number, h: number, angle: number, color: Color3)
		local shape = Instance.new("Frame")
		shape.AnchorPoint = Vector2.one*.5
		shape.Position = UDim2.fromScale(x,y)
		shape.Size = UDim2.fromScale(w,h)
		shape.Rotation = angle
		shape.BorderSizePixel = 0
		shape.BackgroundColor3 = color
		Instance.new("UICorner", shape).CornerRadius = UDim.new(.5,0)
		shape.Parent = face
		return shape
	end
	local body = oval(.5,.5,.86,.86,0,Color3.new(1,1,1))
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0,blue),
		ColorSequenceKeypoint.new(.45,Color3.fromRGB(32,19,94)),
		ColorSequenceKeypoint.new(1,violet),
	})
	gradient.Parent = body
	local eyes = Color3.fromRGB(221,255,255)
	for _, side in {-1,1} do
		local x = .5+.166*side
		oval(x,.49,.16,.28,side*14,mint).BackgroundTransparency = .68
		oval(x,.49,.102,.223,side*14,eyes)
	end
	oval(.5,.685,.082,.115,0,mint)
	face.Parent = plane
	return {Face=face, Plane=plane, Core=core, Next=0, Flames={
		tongue(core,0,1.53,.83,blue),
		tongue(core,-.32,.98,.36,violet),
		tongue(core,.33,.79,.34,blue),
		tongue(core,.12,1.13,.46,violet),
	}}
end

type State = typeof(Soul.new(Instance.new("Part")))
function Soul.step(s: State, visible: boolean, camera: Camera?, t: number, distance: number)
	if not visible or not camera or distance>90 then
		if s.Face.Enabled then
			s.Face.Enabled = false
			for _, f in s.Flames do f.Beam.Enabled = false end
		end
		return
	end
	-- Mantém a máscara no mesmo raio de visão do núcleo, mesmo nas bordas da tela.
	-- Só as ondulações da chama podem pular quadros à distância.
	local center = s.Core.Position
	local toward = camera.CFrame.Position-center
	local view = CFrame.lookAt(center,camera.CFrame.Position,camera.CFrame.UpVector).Rotation
	s.Plane.CFrame = CFrame.new(center+toward.Unit*.54)*view
	if t<s.Next and s.Face.Enabled then return end
	s.Next = t + (if distance>40 then .08 else 0)
	s.Face.Enabled = true
	for i,f in s.Flames do
		local wave = math.sin(t*4.7+i*1.7)
		local curl = .25*math.sin(t*3.6+i)+f.X*.65
		f.Base.CFrame = view*CFrame.new(f.X,.06,0)*CFrame.Angles(0,0,math.pi/2+wave*.44-f.X)
		f.Tip.CFrame = view*CFrame.new(f.X+curl,f.Height*(1+.12*wave),0)*CFrame.Angles(0,0,math.pi/2-.85*wave)
		f.Beam.Enabled = true
	end
end
return Soul
