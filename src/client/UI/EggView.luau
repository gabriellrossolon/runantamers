--!strict
-- Ovo 3D numa ViewportFrame (bolsa, loja, HUD, cena): o próprio modelo do Meshy (Assets.Eggs.<tipo>)
-- girando e balançando de leve. Um só laço de animação para todas as vistas; some sozinha ao destruir.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Build = require(script.Parent.Build)

local EggView = {}

type View = { Frame: ViewportFrame, Egg: Model, Phase: number, Speed: number }
local views: { [ViewportFrame]: View } = {}

-- Modelo do ovo do tipo (nil se o asset ainda não chegou).
function EggView.template(typeId: string): Model?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("Eggs")
	local egg = folder and (folder:FindFirstChild(typeId) or folder:FindFirstChild("Forest"))
	return if egg and egg:IsA("Model") then egg else nil
end

-- Cópia solta do ovo (mundo): pivô na base.
function EggView.clone(typeId: string): Model?
	local template = EggView.template(typeId)
	if not template then
		return nil
	end
	local egg = template:Clone()
	for _, d in egg:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
		end
	end
	return egg
end

local function frame(view: View)
	local cam = view.Frame.CurrentCamera
	local _, size = view.Egg:GetBoundingBox()
	if cam then
		cam.CFrame = CFrame.lookAt(Vector3.new(0, size.Y * 0.5, size.Y * 2.35), Vector3.new(0, size.Y * 0.47, 0))
	end
end

function EggView.viewport(typeId: string, props: { [string]: any }?, speed: number?): ViewportFrame
	local vp = Build.new("ViewportFrame", {
		Name = "EggView",
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(175, 180, 205),
		LightColor = Color3.fromRGB(255, 250, 235),
		LightDirection = Vector3.new(-0.6, -1, -0.8),
	})
	for k, v in props or {} do
		(vp :: any)[k] = v
	end
	local cam = Instance.new("Camera")
	cam.FieldOfView = 30
	cam.Parent = vp
	vp.CurrentCamera = cam
	local egg = EggView.clone(typeId)
	if egg then
		egg:PivotTo(CFrame.new())
		egg.Parent = vp
		local view = { Frame = vp, Egg = egg, Phase = math.random() * 6, Speed = speed or 1 }
		views[vp] = view
		frame(view)
		vp.Destroying:Connect(function()
			views[vp] = nil
		end)
	end
	return vp
end

-- Troca o tipo de uma vista existente.
function EggView.set(vp: ViewportFrame, typeId: string)
	local view = views[vp]
	if view then
		view.Egg:Destroy()
	end
	local egg = EggView.clone(typeId)
	if not egg then
		views[vp] = nil
		return
	end
	egg:PivotTo(CFrame.new())
	egg.Parent = vp
	local fresh = { Frame = vp, Egg = egg, Phase = if view then view.Phase else 0, Speed = if view then view.Speed else 1 }
	views[vp] = fresh
	frame(fresh)
end

RunService.RenderStepped:Connect(function()
	local t = os.clock()
	for vp, view in views do
		if vp.Visible and vp.Parent then
			local p = t * view.Speed + view.Phase
			view.Egg:PivotTo(CFrame.Angles(0, p * 0.9, 0) * CFrame.Angles(math.sin(p * 2.1) * 0.06, 0, math.sin(p * 1.7) * 0.08))
		end
	end
end)

return EggView
