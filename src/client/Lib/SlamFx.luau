--!strict
-- O perímetro fica fixo. Os quatro setores acendem no tempo do servidor.
local Particles = require(script.Parent.CombatParticles)
local Juice = require(script.Parent.Juice)
local Audio = require(script.Parent.Audio)

local SlamFx = {}
local white = Color3.new(1, 1, 1)
type Warning = {
	ring: Part, fill: Part, marks: { Part }, arrows: { Part },
	radius: number, impact: number, duration: number, lit: number, cue: boolean,
}
local active: { [string]: Warning } = {}

function SlamFx.color(heavy: boolean): Color3
	return if heavy then Color3.fromRGB(255, 42, 112) else Color3.fromRGB(255, 91, 42)
end

local function neon(name: string, color: Color3, size: Vector3, cf: CFrame, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Material = Enum.Material.Neon
	p.Color, p.Size, p.CFrame = color, size, cf
	p.Parent = parent
	return p
end

function SlamFx.clear(id: string)
	local w = active[id]
	if w then
		active[id] = nil
		w.ring:Destroy()
	end
end

local function update(w: Warning, now: number)
	local left = w.impact - now
	local progress = math.clamp(1 - left / w.duration, 0, 1)
	local diameter = math.max(0.1, 2 * w.radius * progress)
	w.fill.Size = Vector3.new(0.18, diameter, diameter)
	w.fill.Transparency = 0.74 - 0.32 * progress ^ 4
	local lit = math.floor(progress * 6)
	for j = w.lit + 1, lit do
		for i = j, 24, 6 do
			local mark = w.marks[i]
			mark.Color = w.ring.Color:Lerp(white, 0.46)
			mark.Transparency = 0
		end
	end
	w.lit = lit
	-- As pontas do golpe pesado convergem para o centro sem mudar a área de dano.
	for i, arrow in w.arrows do
		local side = if i % 2 == 0 then 1 else -1
		local frame = CFrame.new(w.ring.Position) * CFrame.Angles(0, math.floor((i - 1) / 2) * math.pi / 2, 0)
		arrow.CFrame = frame * CFrame.new(side * 0.49, 0.16, -w.radius * (0.86 - 0.52 * progress ^ 2))
			* CFrame.Angles(0, side * math.pi / 4, 0)
	end
	if left <= 0.28 and w.cue then
		w.cue = false
		if left > 0.08 then
			Audio.play("Notify", { pitch = if #w.arrows > 0 then 1.05 else 1.35, volume = 0.38 })
		end
	end
end

function SlamFx.step(now: number)
	for id, w in active do
		if now > w.impact + 0.45 then
			SlamFx.clear(id)
		else
			update(w, now)
		end
	end
end

function SlamFx.start(payload: any, mine: boolean): Part
	SlamFx.clear(payload.SpawnId)
	local radius: number = payload.Radius
	local color = SlamFx.color(payload.Heavy)
	local center = CFrame.new(payload.Position + Vector3.yAxis * 0.12)
	local flat = center * CFrame.Angles(0, 0, math.pi / 2)
	local ring = neon("SlamRing", color, Vector3.new(0.14, radius * 2, radius * 2), flat, Juice.folder())
	ring.Shape = Enum.PartType.Cylinder
	ring.Transparency = 0.79
	local fill = neon("SlamFill", color, Vector3.one, flat, ring)
	fill.Shape = Enum.PartType.Cylinder
	local w: Warning = {
		ring = ring, fill = fill, marks = {}, arrows = {}, radius = radius,
		impact = payload.Impact, duration = payload.Delay, lit = 0, cue = mine,
	}
	for i = 1, 24 do
		local cf = center * CFrame.Angles(0, i * math.pi / 12, 0) * CFrame.new(0, 0.1, -radius)
		local mark = neon("Tick", color, Vector3.new(radius * 0.22, 0.16, if i % 6 == 0 then 0.55 else 0.25), cf, ring)
		mark.Transparency = 0.16
		w.marks[i] = mark
	end
	if payload.Heavy then
		for i = 1, 8 do
			w.arrows[i] = neon("Chevron", color:Lerp(white, 0.42), Vector3.new(1.6, 0.12, 0.34), center, ring)
			w.arrows[i].Transparency = 0.12
		end
	end
	active[payload.SpawnId] = w
	update(w, workspace:GetServerTimeNow())
	return ring
end

-- A segunda onda acompanha a batida pesada, sem peças retangulares no chão.
function SlamFx.crown(pos: Vector3, radius: number, color: Color3)
	task.delay(.115,function()
		Particles.shockwave(pos, color:Lerp(white,.38), radius*1.32)
	end)
end

return SlamFx
