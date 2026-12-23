--!strict
-- Monta o boneco de treino (espantalho de palha numa mola) em peças low poly, no estilo da vila.
-- Estrutura (o cliente balança só o corpo, em volta do topo da mola):
--   TrainingDummy (Model, PrimaryPart = Root: invisível, no chão, recebe o prompt e a mira)
--     Stand (Model): tábua da base + mola de ferro (fixos)
--     Body  (Model, PrimaryPart = Pivot no topo da mola): poste, saco, alvo, braços, cabeça, chapéu
-- Frente = -Z do CFrame recebido.

local DummyFactory = {}

local rgb = Color3.fromRGB
local WOOD = rgb(150, 98, 55)
local WOOD_DARK = rgb(105, 66, 38)
local SACK = rgb(205, 168, 112)
local SACK_LIGHT = rgb(226, 194, 140)
local STRAW = rgb(244, 206, 96)
local STRAW_DARK = rgb(214, 168, 62)
local STITCH = rgb(58, 38, 28)
local RED = rgb(214, 72, 60)
local CREAM = rgb(255, 240, 214)
local IRON = rgb(74, 72, 76)
local PATCH = rgb(118, 160, 96)
local ROPE = rgb(170, 122, 70)

type Props = { [string]: any }

local function part(parent: Instance, name: string, props: Props): BasePart
	local shape = props.Shape
	local p: BasePart
	if props.Wedge then
		p = Instance.new("WedgePart")
	else
		p = Instance.new("Part")
		if shape then
			(p :: Part).Shape = shape
		end
	end
	p.Name = name
	p.Anchored = true
	p.CanCollide = props.CanCollide == true
	p.CanTouch = false
	p.CanQuery = props.CanQuery ~= false
	p.CastShadow = props.CastShadow ~= false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = props.Material or Enum.Material.SmoothPlastic
	p.Color = props.Color or WOOD
	p.Size = props.Size
	p.CFrame = props.CFrame
	p.Parent = parent
	return p
end

-- Cilindro em pé (o eixo do cilindro do Roblox é X; giramos para Y).
local function upright(at: Vector3): CFrame
	return CFrame.new(at) * CFrame.Angles(0, 0, math.rad(90))
end

-- Disco virado para a frente (-Z), para o alvo no peito.
local function facing(at: Vector3, rot: CFrame): CFrame
	return CFrame.new(at) * rot * CFrame.Angles(0, math.rad(90), 0)
end

-- Tufo de palha: 3 lascas abertas em leque, saindo na direção `dir` (local).
local function tuft(parent: Instance, origin: CFrame, length: number)
	for i, yaw in { -0.45, 0, 0.45 } do
		local cf = origin * CFrame.Angles(0, yaw, (i - 2) * 0.35) * CFrame.new(length / 2, 0, 0)
		part(parent, "Straw", {
			Size = Vector3.new(length, 0.18, 0.32), CFrame = cf,
			Color = if i == 2 then STRAW else STRAW_DARK, Material = Enum.Material.SmoothPlastic, CastShadow = false,
		})
	end
end

-- Costura em X (olho).
local function stitchX(parent: Instance, at: CFrame, size: number)
	for _, r in { 45, -45 } do
		part(parent, "Stitch", {
			Size = Vector3.new(size, 0.12, 0.08), CFrame = at * CFrame.Angles(0, 0, math.rad(r)), Color = STITCH, CastShadow = false,
		})
	end
end

-- Espantalho modelado (Meshy, low poly facetado): ServerStorage.Props.TrainingDummy, com as
-- MeshParts "Stand" (base de cogumelo) e "Body" (resto), base em y = 0 e frente em -Z.
-- Sem o modelo no place, cai no boneco de peças (buildParts).
local TEMPLATE_PATH = { "Props", "TrainingDummy" }
local SWAY_HEIGHT = 1.6 -- topo da base: o corpo balança em volta daqui

local function template(): Model?
	local node: Instance? = game:GetService("ServerStorage")
	for _, name in TEMPLATE_PATH do
		node = node and node:FindFirstChild(name)
	end
	if node and node:IsA("Model") and node:FindFirstChild("Stand") and node:FindFirstChild("Body") then
		return node
	end
	return nil
end

local function buildMesh(src: Model, at: CFrame): Model
	local model = Instance.new("Model")
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	model.Name = "TrainingDummy"
	local _, size = src:GetBoundingBox()
	local root = part(model, "Root", {
		Size = Vector3.new(3.2, size.Y, 3.2), CFrame = at * CFrame.new(0, size.Y / 2, 0), CanCollide = false, CastShadow = false,
	})
	root.Transparency = 1
	model.PrimaryPart = root
	local origin = src:GetPivot()
	local function place(mesh: BasePart, parent: Instance)
		local p = mesh:Clone()
		p.CFrame = at * origin:ToObjectSpace(mesh.CFrame)
		p.Anchored = true
		p.CanTouch = false
		p.Parent = parent
	end
	local stand = Instance.new("Model")
	stand.Name = "Stand"
	stand.Parent = model
	place(src:FindFirstChild("Stand") :: BasePart, stand)
	local body = Instance.new("Model")
	body.Name = "Body"
	body.Parent = model
	local pivot = part(body, "Pivot", {
		Size = Vector3.new(0.4, 0.4, 0.4), CFrame = at * CFrame.new(0, SWAY_HEIGHT, 0), CanQuery = false, CastShadow = false,
	})
	pivot.Transparency = 1
	body.PrimaryPart = pivot
	place(src:FindFirstChild("Body") :: BasePart, body)
	return model
end

function DummyFactory.build(at: CFrame): Model
	local src = template()
	local model = if src then buildMesh(src, at) else DummyFactory.buildParts(at)
	model:SetAttribute("Dummy", true)
	model:SetAttribute("SpawnId", "Dummy")
	model:SetAttribute("Base", at)
	return model
end

function DummyFactory.buildParts(at: CFrame): Model
	local model = Instance.new("Model")
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- chega inteiro no cliente
	model.Name = "TrainingDummy"
	local root = part(model, "Root", {
		Size = Vector3.new(3.2, 8.6, 3.2), CFrame = at * CFrame.new(0, 4.3, 0), CanCollide = false, CastShadow = false,
	})
	root.Transparency = 1
	model.PrimaryPart = root

	-- Base: tábua com bordas e mola.
	local stand = Instance.new("Model")
	stand.Name = "Stand"
	stand.Parent = model
	part(stand, "Plank", {
		Size = Vector3.new(4.4, 0.5, 4.4), CFrame = at * CFrame.new(0, 0.25, 0), Color = WOOD,
		Material = Enum.Material.WoodPlanks, CanCollide = true,
	})
	part(stand, "Rim", {
		Size = Vector3.new(4.8, 0.3, 4.8), CFrame = at * CFrame.new(0, 0.15, 0), Color = WOOD_DARK, CanCollide = false,
	})
	-- Mola: anéis finos e inclinados alternados (lê como espiral) em volta de um eixo escuro.
	part(stand, "Core", {
		Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.4, 0.45, 0.45), CFrame = upright((at * CFrame.new(0, 1.2, 0)).Position),
		Color = rgb(52, 50, 54), Material = Enum.Material.Metal,
	})
	for i = 0, 4 do
		part(stand, "Coil", {
			Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.13, 1.25, 1.25),
			CFrame = CFrame.new((at * CFrame.new(0, 0.62 + i * 0.27, 0)).Position) * at.Rotation
				* CFrame.Angles(0.14 * ((i % 2) * 2 - 1), 0, math.rad(90)),
			Color = IRON, Material = Enum.Material.Metal,
		})
	end

	-- Corpo (balança em volta do topo da mola).
	local body = Instance.new("Model")
	body.Name = "Body"
	body.Parent = model
	local pivot = part(body, "Pivot", {
		Size = Vector3.new(0.9, 0.3, 0.9), CFrame = at * CFrame.new(0, 1.85, 0), Color = IRON, Material = Enum.Material.Metal,
	})
	body.PrimaryPart = pivot
	local function local3(x: number, y: number, z: number): Vector3
		return (at * CFrame.new(x, y, z)).Position
	end
	local rot = at.Rotation
	part(body, "Post", {
		Shape = Enum.PartType.Cylinder, Size = Vector3.new(6.1, 0.6, 0.6),
		CFrame = upright(local3(0, 4.9, 0)), Color = WOOD, Material = Enum.Material.Wood, CanCollide = true,
	})
	-- Saco do tronco, cinto de corda e remendo.
	part(body, "Sack", {
		Size = Vector3.new(2.7, 2.9, 1.9), CFrame = CFrame.new(local3(0, 4.35, 0)) * rot, Color = SACK, Material = Enum.Material.Fabric,
	})
	part(body, "SackTop", {
		Wedge = true, Size = Vector3.new(2.7, 0.5, 0.95), CFrame = CFrame.new(local3(0, 6.05, -0.47)) * rot, Color = SACK_LIGHT,
		Material = Enum.Material.Fabric,
	})
	part(body, "SackTopBack", {
		Wedge = true, Size = Vector3.new(2.7, 0.5, 0.95),
		CFrame = CFrame.new(local3(0, 6.05, 0.47)) * rot * CFrame.Angles(0, math.pi, 0), Color = SACK_LIGHT, Material = Enum.Material.Fabric,
	})
	part(body, "Belt", {
		Size = Vector3.new(2.85, 0.32, 2.05), CFrame = CFrame.new(local3(0, 3.15, 0)) * rot, Color = ROPE, Material = Enum.Material.Fabric,
	})
	part(body, "Knot", {
		Size = Vector3.new(0.45, 0.45, 0.3), CFrame = CFrame.new(local3(0.7, 3.15, -1.08)) * rot * CFrame.Angles(0, 0, math.rad(45)),
		Color = ROPE, Material = Enum.Material.Fabric,
	})
	part(body, "Patch", {
		Size = Vector3.new(0.7, 0.7, 0.08), CFrame = CFrame.new(local3(-0.85, 3.75, 0.98)) * rot * CFrame.Angles(0, 0, 0.2),
		Color = PATCH, Material = Enum.Material.Fabric,
	})
	-- Alvo no peito (vermelho, creme, vermelho).
	for i, ring in { { 1.7, RED }, { 1.15, CREAM }, { 0.55, RED } } do
		part(body, "Target", {
			Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.08 + i * 0.03, ring[1], ring[1]),
			CFrame = facing(local3(0, 4.55, -0.96 - i * 0.025), rot), Color = ring[2] :: Color3, CastShadow = false,
		})
	end
	-- Braços: travessa de madeira, mangas de saco e palha saindo das pontas.
	part(body, "Arms", {
		Shape = Enum.PartType.Cylinder, Size = Vector3.new(5.6, 0.42, 0.42), CFrame = CFrame.new(local3(0, 5.45, 0)) * rot,
		Color = WOOD, Material = Enum.Material.Wood,
	})
	for _, side in { -1, 1 } do
		part(body, "Sleeve", {
			Size = Vector3.new(1.4, 0.85, 0.85), CFrame = CFrame.new(local3(side * 1.75, 5.45, 0)) * rot * CFrame.Angles(side * 0.1, 0, 0),
			Color = SACK_LIGHT, Material = Enum.Material.Fabric,
		})
		part(body, "Cuff", {
			Size = Vector3.new(0.22, 0.95, 0.95), CFrame = CFrame.new(local3(side * 2.45, 5.45, 0)) * rot, Color = ROPE,
			Material = Enum.Material.Fabric,
		})
		tuft(body, CFrame.new(local3(side * 2.55, 5.45, 0)) * rot * CFrame.Angles(0, if side > 0 then 0 else math.pi, 0), 0.95)
	end
	-- Gola de palha.
	for i = 0, 5 do
		local yaw = i * math.pi / 3
		tuft(body, CFrame.new(local3(0, 6.2, 0)) * rot * CFrame.Angles(0, yaw, -0.5), 0.75)
	end
	-- Cabeça de saco com olhos costurados em X e sorriso.
	local head = local3(0, 7.15, 0)
	part(body, "Head", {
		Shape = Enum.PartType.Ball, Size = Vector3.new(2.15, 2.15, 2.15), CFrame = CFrame.new(head) * rot,
		Color = SACK_LIGHT, Material = Enum.Material.Fabric,
	})
	local face = CFrame.new(head) * rot * CFrame.new(0, 0, -1.02)
	stitchX(body, face * CFrame.new(-0.42, 0.22, 0.02), 0.5)
	stitchX(body, face * CFrame.new(0.42, 0.22, 0.02), 0.5)
	for _, seg in { { -0.36, -0.28, -0.4 }, { 0, -0.4, 0 }, { 0.36, -0.28, 0.4 } } do
		part(body, "Smile", {
			Size = Vector3.new(0.4, 0.11, 0.08), CFrame = face * CFrame.new(seg[1], seg[2], 0.06 - math.abs(seg[1]) * 0.12) * CFrame.Angles(0, 0, seg[3]),
			Color = STITCH, CastShadow = false,
		})
	end
	part(body, "Cheek", {
		Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.05, 0.32, 0.32), CFrame = facing((face * CFrame.new(-0.68, -0.18, 0.12)).Position, rot),
		Color = rgb(240, 140, 120), CastShadow = false,
	})
	part(body, "Cheek", {
		Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.05, 0.32, 0.32), CFrame = facing((face * CFrame.new(0.68, -0.18, 0.12)).Position, rot),
		Color = rgb(240, 140, 120), CastShadow = false,
	})
	-- Chapéu de palha levemente torto, com fita vermelha.
	local hat = CFrame.new(local3(0, 8.12, 0.05)) * rot * CFrame.Angles(math.rad(-6), 0, math.rad(8))
	part(body, "HatBrim", {
		Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.16, 3.3, 3.3), CFrame = hat * CFrame.Angles(0, 0, math.rad(90)),
		Color = STRAW, Material = Enum.Material.SmoothPlastic,
	})
	part(body, "HatCrown", {
		Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.85, 1.55, 1.55), CFrame = hat * CFrame.new(0, 0.48, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = STRAW_DARK, Material = Enum.Material.SmoothPlastic,
	})
	part(body, "HatBand", {
		Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.24, 1.6, 1.6), CFrame = hat * CFrame.new(0, 0.2, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = RED,
	})
	return model
end

return DummyFactory
