--!strict
-- Visual das criaturas: modelo real (Meshy) de ReplicatedStorage/Assets/Creatures/<Espécie> quando existe,
-- senão placeholder procedural. Também aplica mutação/tamanho.
-- Compartilhado: servidor monta criaturas do mundo; cliente monta previews (ViewportFrame).
-- Pivô na base (pés): PivotTo(cframeDoChão) apoia no chão. Frente = -Z.
-- Modelos reais: Model com PrimaryPart "Body" (MeshPart + SurfaceAppearance), pivô na base, frente -Z.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(script.Parent.Config)

local CreatureVisual = {}

local function part(props: { [string]: any }): BasePart
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.Massless = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for k, v in props do
		(p :: any)[k] = v
	end
	return p
end

local function ellipsoid(name: string, size: Vector3, cf: CFrame, color: Color3): BasePart
	local p = part({ Name = name, Size = size, CFrame = cf, Color = color })
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	return p
end

function CreatureVisual.procedural(speciesId: string): Model
	local sp = Config.Species.ById[speciesId]
	assert(sp, `Espécie desconhecida: {speciesId}`)
	local v = sp.Visual
	local size = v.Size
	local model = Instance.new("Model")

	local bodyCf = CFrame.new(0, size.Y / 2, 0)
	local body: BasePart
	if v.Shape == "Ball" then
		body = ellipsoid("Body", size, bodyCf, v.Color)
	elseif v.Shape == "Cylinder" then
		body = part({
			Name = "Body",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(size.Y, size.X, size.Z),
			CFrame = bodyCf * CFrame.Angles(0, 0, math.rad(90)),
			Color = v.Color,
		})
	else
		body = part({ Name = "Body", Size = size, CFrame = bodyCf, Color = v.Color })
	end
	body.CanQuery = true
	body.Parent = model

	local eyeY = size.Y * 0.62
	local eyeZ = -size.Z / 2 * 0.92
	local eyeR = math.clamp(math.min(size.X, size.Y) * 0.22, 0.45, 1)
	for _, side in { -1, 1 } do
		local x = side * size.X * 0.2
		ellipsoid("EyeWhite", Vector3.new(eyeR, eyeR * 1.15, eyeR * 0.6), CFrame.new(x, eyeY, eyeZ), Color3.new(1, 1, 1)).Parent = model
		ellipsoid("Pupil", Vector3.new(eyeR * 0.55, eyeR * 0.7, eyeR * 0.4), CFrame.new(x, eyeY, eyeZ - eyeR * 0.2), Color3.fromRGB(25, 20, 30)).Parent = model
	end
	-- Bochechas rosadas: deixa o placeholder fofo.
	for _, side in { -1, 1 } do
		ellipsoid("Cheek", Vector3.new(eyeR * 0.6, eyeR * 0.35, eyeR * 0.2), CFrame.new(side * size.X * 0.33, eyeY - eyeR * 0.75, eyeZ + 0.05), Color3.fromRGB(255, 140, 160)).Parent = model
	end

	if v.Shape == "Ball" then
		part({
			Name = "Accent",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * math.min(size.X, size.Z) * 0.35,
			CFrame = CFrame.new(0, size.Y * 0.98, 0),
			Color = v.Accent,
		}).Parent = model
	elseif v.Shape == "Cylinder" then
		ellipsoid("Accent", Vector3.new(size.X * 1.6, size.Y * 0.45, size.Z * 1.6), CFrame.new(0, size.Y * 0.95, 0), v.Accent).Parent = model
	else
		part({
			Name = "Accent",
			Size = Vector3.new(size.X * 0.6, size.Y * 0.28, 0.2),
			CFrame = CFrame.new(0, size.Y * 0.3, -size.Z / 2 - 0.05),
			Color = v.Accent,
		}).Parent = model
	end

	model.PrimaryPart = body
	model.WorldPivot = CFrame.new()
	return model
end

function CreatureVisual.sparkles(target: BasePart, color: Color3, rate: number): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "Sparkles"
	emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	emitter.Color = ColorSequence.new(color)
	emitter.LightEmission = 1
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	emitter.Lifetime = NumberRange.new(0.6, 1.2)
	emitter.Rate = rate
	emitter.Speed = NumberRange.new(1, 3)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Parent = target
	return emitter
end

-- Aplica mutação, brilho de raridade e tamanho a um modelo já montado (com PrimaryPart).
-- Modelo real da espécie (clone) ou nil.
function CreatureVisual.asset(speciesId: string): Model?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local creatures = assets and assets:FindFirstChild("Creatures")
	local rigs = assets and assets:FindFirstChild("RiggedCreatures")
	local found = (rigs and rigs:FindFirstChild(speciesId)) or (creatures and creatures:FindFirstChild(speciesId))
	if not (found and found:IsA("Model") and found.PrimaryPart) then
		return nil
	end
	local clone = found:Clone()
	for _, d in clone:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
		end
	end
	-- Com PrimaryPart o pivô é PrimaryPart.CFrame * PivotOffset (centro do mesh por padrão).
	-- Força o pivô na base, sem rotação, para PivotTo(chão) apoiar a criatura no chão.
	local body = clone.PrimaryPart :: BasePart
	local center, size = clone:GetBoundingBox()
	local base = CFrame.new(center.Position - Vector3.new(0, size.Y / 2, 0))
	body.PivotOffset = body.CFrame:ToObjectSpace(base)
	return clone
end

-- Ponto único para montar uma criatura (mundo, trabalhador, prévias de UI).
function CreatureVisual.model(speciesId: string): Model
	return CreatureVisual.asset(speciesId) or CreatureVisual.procedural(speciesId)
end

function CreatureVisual.applyVariants(model: Model, speciesId: string, mutationId: string, sizeId: string, effects: boolean?)
	local sp = Config.Species.ById[speciesId]
	local body = model.PrimaryPart :: BasePart
	local mutation = Config.Variants.MutationById[mutationId]
	if mutation and mutation.Color then
		local appearance = body:FindFirstChildOfClass("SurfaceAppearance")
		if appearance then
			-- Modelo texturizado: tinge a textura (Color da peça não afeta SurfaceAppearance).
			appearance.Color = mutation.Color
		else
			body.Color = mutation.Color
			if mutation.Material then
				body.Material = mutation.Material
			end
		end
	end
	if effects ~= false then
		if mutation and mutation.Sparkles then
			CreatureVisual.sparkles(body, mutation.UiColor, 6 + mutation.Multiplier)
		end
		local rarity = Config.Rarities[sp.Rarity]
		if rarity.Index >= 4 then
			local light = Instance.new("PointLight")
			light.Color = rarity.Color
			light.Range = 10
			light.Brightness = 1.2
			light.Parent = body
			CreatureVisual.sparkles(body, rarity.Color, 4)
		end
	end
	local size = Config.Variants.SizeById[sizeId]
	if size and size.Scale ~= 1 then
		model:ScaleTo(size.Scale)
	end
	model:SetAttribute("Species", speciesId)
	model:SetAttribute("Mutation", mutationId)
	model:SetAttribute("Size", sizeId)
	model:SetAttribute("Rarity", sp.Rarity)
end

return CreatureVisual
