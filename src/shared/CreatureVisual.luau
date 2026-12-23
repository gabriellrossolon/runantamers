--!strict
-- Visual das criaturas: modelo real (Meshy) de ReplicatedStorage/Assets/Creatures/<Espécie> quando existe,
-- senão placeholder procedural. Também aplica variante elemental e tamanho.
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

-- Prévia para lugares sem a malha importada. Os grupos usam os mesmos pivôs do rig.
local function bloomback(): Model
	local model = Instance.new("Model")
	model.Name = "Bloomback"
	local rgb, vec, at = Color3.fromRGB, Vector3.new, CFrame.new
	local leaf, cream, plum = rgb(115,158,49), rgb(255,216,141), rgb(126,41,142)
	local body = ellipsoid("Body",vec(2.68,2.13,2.88),at(0,1.34,0),leaf)
	body.Parent, body.CanQuery = model, true
	body.PivotOffset = at(0,-1.34,0)
	model.PrimaryPart = body
	local root = Instance.new("Bone")
	root.Name, root.Parent = "PoseRoot", body
	local function group(name: string, pivot: CFrame): Model
		local bone = Instance.new("Bone")
		bone.Name, bone.CFrame, bone.Parent = name, body.CFrame:ToObjectSpace(pivot), root
		local g = Instance.new("Model")
		g.Name, g.WorldPivot, g.Parent = name, pivot, model
		return g
	end
	local head = group("Crown",at(0,1.23,-1.06))
	ellipsoid("Face",vec(1.64,1.15,1.02),at(0,1.32,-1.27),cream).Parent = head
	ellipsoid("Nose",vec(.23,.16,.15),at(0,1.16,-1.78),rgb(65,32,44)).Parent = head
	for _, sign in {-1,1} do
		local side = if sign==1 then "R" else "L"
		local ear = at(sign*.61,1.86,-1.27)*CFrame.Angles(0,0,-sign*.48)
		ellipsoid("Ear",vec(.49,.72,.33),ear,cream).Parent = head
		ellipsoid("Inner",vec(.28,.47,.14),ear*at(0,0,-.13),rgb(189,104,75)).Parent = head
		ellipsoid("Eye",vec(.19,.27,.13),at(sign*.36,1.36,-1.72),rgb(41,20,41)).Parent = head
		ellipsoid("Glint",vec(.065,.07,.05),at(sign*.36-.03,1.42,-1.78),Color3.new(1,1,1)).Parent = head
		for _, front in {true,false} do
			local z = if front then -.68 else .53
			local paw = group((if front then "Foot" else "Rear")..side,at(sign*.71,.6,z))
			ellipsoid("Leg",vec(.59,.88,.62),at(sign*.71,.51,z),cream).Parent = paw
			ellipsoid("Paw",vec(.56,.32,.65),at(sign*.71,.16,z-.06),rgb(136,76,53)).Parent = paw
		end
	end
	local cap = group("Quills",at(0,1.14,.16))
	ellipsoid("Mantle",vec(2.89,2.2,2.63),at(0,1.51,.32),plum).Parent = cap
	for row = 0, 2 do
		for i = -3,3 do
			local angle = i*.45 + (row%2)*.12
			local cf = at(0,1.44,.85-row*.74)*CFrame.Angles(.52-row*.35,0,angle)*at(0,1.13,0)
			local bud = (i+row)%3 == 0
			ellipsoid("Petal",vec(.65,1.05,.67),cf,if bud then rgb(236,83,187) else rgb(176,57,189)).Parent = cap
			if bud then
				ellipsoid("Sepal",vec(.76,.44,.73),cf*at(0,-.16,0),leaf).Parent = cap
			end
		end
	end
	return model
end

function CreatureVisual.procedural(speciesId: string): Model
	if speciesId == "Bloomback" then return bloomback() end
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

-- Modelo real da espécie (clone) ou nil.
-- stage (evolução, Config/Evolution): usa "<Espécie>_<Estágio>" se existir; senão o modelo base.
function CreatureVisual.asset(speciesId: string, stage: number?): Model?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local creatures = assets and assets:FindFirstChild("Creatures")
	local rigs = assets and assets:FindFirstChild("RiggedCreatures")
	local found: Instance? = nil
	local s = Config.Evolution.clamp(stage)
	if s > 1 and Config.Evolution.hasModel(speciesId, s) then
		local name = Config.Evolution.modelName(speciesId, s)
		found = (rigs and rigs:FindFirstChild(name)) or (creatures and creatures:FindFirstChild(name))
	end
	found = found or (rigs and rigs:FindFirstChild(speciesId)) or (creatures and creatures:FindFirstChild(speciesId))
	if not (found and found:IsA("Model") and found.PrimaryPart) then
		return nil
	end
	local clone = found:Clone()
	-- Lib/CreaturePose anima pela forma do estágio (ex.: Bark vira bípede no Jovem).
	clone:SetAttribute("PoseKey", found.Name)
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
function CreatureVisual.model(speciesId: string, stage: number?): Model
	local model = CreatureVisual.asset(speciesId, stage) or CreatureVisual.procedural(speciesId)
	-- applyVariants lê o estágio para o tamanho extra da evolução.
	local s = Config.Evolution.clamp(stage)
	model:SetAttribute("Stage", s)
	model:SetAttribute("StageModel", s > 1 and Config.Evolution.hasModel(speciesId, s) or nil)
	return model
end

-- Aplica variante elemental, brilho de raridade e tamanho a um modelo já montado (com PrimaryPart).
-- variant = elemento da variante (Config/Variants) ou nil. A tinta vale em todo lugar (mundo e
-- prévias de UI); o resto do visual da variante (contorno, luz, aura) é do cliente: Lib/VariantFx,
-- que lê o atributo "Variant".
function CreatureVisual.applyVariants(model: Model, speciesId: string, variant: string?, sizeId: string, effects: boolean?)
	local sp = Config.Species.ById[speciesId]
	local body = model.PrimaryPart :: BasePart
	local def = Config.Variants.find(speciesId, variant)
	local look = if def then Config.Variants.Looks[def.Element] else nil
	-- Skin recolorida (Shared/VariantSkins/<Espécie>_<Elemento>, gerada por tools/variant_skins.py):
	-- troca a textura inteira. Sem ela, só tinge a textura original.
	local skins = script.Parent:FindFirstChild("VariantSkins")
	-- Skin é da textura do modelo base: no estágio evoluído usa "<Espécie>_<Estágio>_<Elemento>" se houver.
	local stageNo = Config.Evolution.clamp(model:GetAttribute("Stage"))
	local skinName = if stageNo > 1 and model:GetAttribute("StageModel")
		then `{Config.Evolution.modelName(speciesId, stageNo)}_{if def then def.Element else ""}`
		else `{speciesId}_{if def then def.Element else ""}`
	local skin = if def and skins then skins:FindFirstChild(skinName) else nil
	local appearance = body:FindFirstChildOfClass("SurfaceAppearance")
	if skin and appearance then
		appearance:Destroy()
		skin:Clone().Parent = body
		model:SetAttribute("VariantSkin", true)
	elseif look then
		if appearance then
			-- Modelo texturizado: tinge a textura (Color da peça não afeta SurfaceAppearance).
			appearance.Color = look.Tint
		elseif not (body:IsA("MeshPart") and body.TextureID ~= "") then
			body.Color = body.Color:Lerp(look.Fill, 0.6)
		end
	end
	local rarityId = if def then def.Tier else sp.Rarity
	if effects ~= false and not def then
		local rarity = Config.Rarities[rarityId]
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
	local stage = Config.Evolution.Stages[Config.Evolution.clamp(model:GetAttribute("Stage"))]
	local scale = (if size then size.Scale else 1) * stage.Scale
	if scale ~= 1 then
		model:ScaleTo(scale)
	end
	model:SetAttribute("Species", speciesId)
	model:SetAttribute("Variant", if def then def.Element else nil)
	model:SetAttribute("Size", sizeId)
	model:SetAttribute("Rarity", rarityId)
	model:SetAttribute("Element", if def then def.Element else sp.Element)
end

return CreatureVisual
