--!strict
-- Estrelas das criaturas (Config/Stars): texto para placas/cartas e aura progressiva no mundo.
-- Só visual (cliente). Reaproveitável em qualquer espécie, sem mexer na malha (GDD §13):
--   1★  nada
--   2★  brilhos em volta do corpo
--   3★  + círculo rúnico girando no chão
--   4★  + chamas de aura subindo dos pés e luz suave
--   5★  tudo dourado + coroa de faíscas acima da cabeça
-- StarFx.apply(model, n) é idempotente: trocar as estrelas (fusão) refaz a aura.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Juice = require(script.Parent.Juice)

local StarFx = {}

local Stars = Config.Stars
local FOLDER = "StarAura"

local function hex(c: Color3): string
	return string.format("#%02X%02X%02X", math.floor(c.R * 255), math.floor(c.G * 255), math.floor(c.B * 255))
end

-- "★★★" na cor do patamar, com as que faltam até `slots` apagadas (RichText).
function StarFx.rich(n: number?, slots: number?): string
	local stars = Stars.clamp(n or 1)
	local lit = `<font color="{hex(Stars.color(stars))}">{string.rep("★", stars)}</font>`
	local rest = (slots or 0) - stars
	if rest > 0 then
		lit ..= `<font color="#5A5670">{string.rep("★", rest)}</font>`
	end
	return lit
end

function StarFx.plain(n: number?): string
	return string.rep("★", Stars.clamp(n or 1))
end

local function seq(a: number, b: number, c: number?): NumberSequence
	if c then
		return NumberSequence.new({ NumberSequenceKeypoint.new(0, a), NumberSequenceKeypoint.new(0.5, b), NumberSequenceKeypoint.new(1, c) })
	end
	return NumberSequence.new(a, b)
end

local function emitter(parent: Attachment, props: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.LightEmission = 1
	e.LightInfluence = 0
	for k, v in props do
		(e :: any)[k] = v
	end
	e.Parent = parent
	return e
end

-- Aura no modelo (selvagem ou companheiro). Escala pelo tamanho do modelo.
function StarFx.apply(model: Model, n: number?)
	local root = model.PrimaryPart
	local old = root and root:FindFirstChild(FOLDER)
	if old then
		old:Destroy()
	end
	local stars = Stars.clamp(n or 1)
	if not root or stars < 2 then
		return
	end
	local _, ext = model:GetBoundingBox()
	local k = math.clamp(math.max(ext.X, ext.Z, ext.Y * 0.7) / 4, 0.6, 3)
	local color = Stars.color(stars)
	local pivotY = model:GetPivot().Position.Y
	local feetY = pivotY - root.Position.Y -- o pivô das criaturas fica nos pés

	local holder = Instance.new("Folder")
	holder.Name = FOLDER
	holder.Parent = root

	local body = Instance.new("Attachment")
	body.Name = "Body"
	body.Position = Vector3.new(0, feetY + ext.Y * 0.5, 0)
	body.Parent = root
	body:SetAttribute("StarAura", true)
	-- O Folder guarda referência; os attachments ficam no root (precisam ser filhos de BasePart).
	local feet = Instance.new("Attachment")
	feet.Name = "StarFeet"
	feet.Position = Vector3.new(0, feetY + 0.15, 0)
	feet.Parent = root
	local tag = Instance.new("ObjectValue")
	tag.Name = "Attachments"
	tag.Value = body
	tag.Parent = holder
	local tag2 = Instance.new("ObjectValue")
	tag2.Name = "Attachments2"
	tag2.Value = feet
	tag2.Parent = holder
	holder.Destroying:Connect(function()
		body:Destroy()
		feet:Destroy()
	end)

	-- 2★+: brilhos de estrela em volta do corpo.
	emitter(body, {
		Name = "Glints",
		Texture = Juice.PFX.sparkle,
		Color = ColorSequence.new(Color3.new(1, 1, 1), color),
		Size = seq(0, 0.45 * k, 0),
		Transparency = seq(0.1, 0.6),
		Lifetime = NumberRange.new(0.6, 1.1),
		Speed = NumberRange.new(0.2, 0.8),
		SpreadAngle = Vector2.new(180, 180),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-90, 90),
		Shape = Enum.ParticleEmitterShape.Sphere,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
		Rate = 2 + stars,
	})
	-- 3★+: círculo rúnico deitado no chão, girando e pulsando.
	if stars >= 3 then
		emitter(feet, {
			Name = "Runes",
			Texture = Juice.PFX.ritual,
			Color = ColorSequence.new(color),
			Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
			EmissionDirection = Enum.NormalId.Top,
			Speed = NumberRange.new(0.01),
			Size = seq(ext.X * 0.55 + 1.2 * k, ext.X * 0.75 + 1.8 * k),
			Transparency = seq(1, 0.45, 1),
			Lifetime = NumberRange.new(2.4),
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(40, 40),
			Rate = 0.85,
			LightEmission = 0.8,
		})
	end
	-- 4★+: chamas de aura subindo e uma luz.
	if stars >= 4 then
		emitter(feet, {
			Name = "Aura",
			Texture = Juice.PFX.glow,
			Color = ColorSequence.new(color, Color3.new(1, 1, 1)),
			EmissionDirection = Enum.NormalId.Top,
			Shape = Enum.ParticleEmitterShape.Disc,
			ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
			Speed = NumberRange.new(1.5 * k, 3.5 * k),
			Size = seq(0.9 * k, 0.4 * k, 0),
			Transparency = seq(0.35, 1),
			Lifetime = NumberRange.new(0.8, 1.3),
			Rate = 10,
		})
		local light = Instance.new("PointLight")
		light.Name = "StarLight"
		light.Color = color
		light.Range = 6 + 4 * k
		light.Brightness = 0.9
		light.Shadows = false
		light.Parent = body
	end
	-- 5★: coroa de faíscas acima da cabeça.
	if stars >= 5 then
		local crown = Instance.new("Attachment")
		crown.Name = "StarCrown"
		crown.Position = Vector3.new(0, feetY + ext.Y + 0.6, 0)
		crown.Parent = root
		local tag3 = Instance.new("ObjectValue")
		tag3.Name = "Attachments3"
		tag3.Value = crown
		tag3.Parent = holder
		holder.Destroying:Connect(function()
			crown:Destroy()
		end)
		emitter(crown, {
			Name = "Crown",
			Texture = Juice.PFX.sparkle,
			Color = ColorSequence.new(Color3.fromRGB(255, 240, 170), color),
			Shape = Enum.ParticleEmitterShape.Cylinder,
			ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface,
			EmissionDirection = Enum.NormalId.Top,
			Speed = NumberRange.new(0.4, 1),
			Size = seq(0.5 * k, 0),
			Transparency = seq(0, 1),
			Lifetime = NumberRange.new(0.7, 1),
			Rate = 14,
		})
	end
end

return StarFx
