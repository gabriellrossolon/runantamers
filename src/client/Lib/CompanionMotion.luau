--!strict
-- Movimento visual independente. Destinos em coordenadas do mundo sobrevivem a giros da câmera.
local Motion = {}
local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

function Motion.new(pos: Vector3, width: number, spd: number?)
	local rng = Random.new()
	return {
		Rng = rng, Width = width, Pace = rng:NextNumber(0.9, 1.12) * (spd or 1), -- SPD da criatura
		Goal = pos, Anchor = pos, Wander = Vector3.zero, NextWander = 0, Velocity = Vector3.zero, Heading = Vector3.zero,
		NextDust = 0, NextLook = 0, NextGoal = 0, NextProbe = 0, Glance = 0,
		Avoid = Vector3.zero, Turn = 0, Engaged = false, Crossing = 0,
	}
end
export type State = typeof(Motion.new(Vector3.zero, 1))

function Motion.roam(s: State, base: Vector3, look: Vector3, velocity: Vector3, side: number, spacing: number, t: number, index: number): Vector3
	local v = flat(velocity)
	-- Ponte da Floresta. Manter a fila até o último companheiro alcançar a margem.
	if math.abs(base.X) <= 10 and base.Z > 14 and base.Z < 90 then
		if math.abs(v.Z) > 3 then
			s.Crossing = math.sign(v.Z)
		elseif s.Crossing == 0 then
			s.Crossing = if look.Z >= 0 then 1 else -1
		end
		s.NextGoal = 0
		s.Heading = Vector3.zAxis * s.Crossing
		return Vector3.new(side * 1.8, base.Y, base.Z - s.Crossing * (5 + (index - 1) * 6))
	end
	s.Crossing = 0
	local running = v.Magnitude > 3
	local drift = flat(base - s.Anchor).Magnitude
	if s.Heading.Magnitude < 0.1 or s.Engaged or drift > 18 or t >= s.NextGoal or (running and drift > 5) then
		local rng = s.Rng
		if running or s.Heading.Magnitude < 0.1 or s.Engaged then
			-- Segue a direção do percurso. Uma virada da câmera não arrasta a equipe.
			local heading = if running and not s.Engaged then v.Unit else look
			local blend = s.Heading:Lerp(heading, 0.55)
			s.Heading = if blend.Magnitude > 0.1 then blend.Unit else heading
		end
		s.Engaged = false
		s.Anchor = base
		local lateral = s.Heading:Cross(Vector3.yAxis) * side
		if not running or t >= s.NextWander then
			s.Wander = Vector3.new(rng:NextNumber(0, 3), 0, rng:NextNumber(-2, 4))
			s.NextWander = t + rng:NextNumber(1.1, 2.4)
		end
		local forward = s.Wander.Z - spacing
		local lead = if running then v * 0.21 else Vector3.zero
		s.Goal = base + lead + lateral * (7 + s.Width + s.Wander.X) + s.Heading * forward
		s.NextGoal = t + (if running then rng:NextNumber(0.16, 0.32) else rng:NextNumber(2.8, 6.2))
	end
	return s.Goal
end

-- Sonda curta para contornar troncos e quinas sem recalcular caminhos para cada pet por quadro.
local function probe(s: State, pos: Vector3, delta: Vector3, params: RaycastParams)
	local origin = pos + Vector3.yAxis * math.clamp(s.Width, 1.2, 3)
	local direction = delta.Unit
	local reach = math.min(delta.Magnitude, 3 + s.Width)
	local hit = workspace:Raycast(origin, direction * reach, params)
	if not hit or hit.Normal.Y > 0.65 then
		s.Avoid = Vector3.zero
		return
	end
	local tangent = hit.Normal:Cross(Vector3.yAxis)
	local preferred = if s.Avoid.Magnitude > 0 then s.Avoid else direction
	if preferred:Dot(tangent) < 0 then tangent = -tangent end
	s.Avoid = flat(tangent + hit.Normal * 0.28)
end

function Motion.step(s: State, pos: Vector3, yaw: number, goal: Vector3, owner: Vector3,
	target: Vector3?, separation: Vector3, params: RaycastParams, t: number, elapsed: number)
	local dt = math.min(elapsed, 0.08)
	local delta = flat(goal - pos)
	local distance = delta.Magnitude
	local combat = target ~= nil
	s.Engaged = combat
	if t >= s.NextProbe then
		s.NextProbe = t + 0.1
		if distance > 1 and not combat then
			probe(s, pos, delta, params)
		else
			s.Avoid = Vector3.zero
		end
	end
	local desired = Vector3.zero
	if distance > (if combat then 0.15 else 0.75) then
		local speed = math.min(if combat then 46 else 24 * s.Pace + math.max(0, distance - 7) * 1.65, distance * (if combat then 8 else 3.2))
		local avoid = not combat and s.Avoid.Magnitude > 0.1
		desired = if avoid then s.Avoid * math.min(speed, 15) else delta.Unit * speed
	end
	if not combat then desired += separation end
	s.Velocity = s.Velocity:Lerp(desired, 1 - math.exp(-dt * (if combat then 16 else 8 * s.Pace)))
	local speed = s.Velocity.Magnitude
	if speed < 0.1 then s.Velocity = Vector3.zero end
	pos += s.Velocity * dt
	local face = s.Velocity
	if target and distance < 5 then
		face = flat(target - pos)
	elseif speed < 1 then
		if t >= s.NextLook then
			s.Glance = s.Rng:NextNumber(-.72, .72)
			s.NextLook = t + s.Rng:NextNumber(2.4, 5)
		end
		face = CFrame.Angles(0, s.Glance, 0):VectorToWorldSpace(flat(owner - pos))
	end
	local angle = if face.Magnitude > 0.05 then math.atan2(-face.X, -face.Z) else yaw
	local diff = math.atan2(math.sin(angle - yaw), math.cos(angle - yaw))
	local step = diff * (1 - math.exp(-dt * (if combat then 15 elseif speed > 1 then 9 else 3)))
	-- Limita a meia-volta sem atrasar a mira em combate.
	local limit = dt * (if speed > 1 then 5.5 else 2.6)
	yaw += if combat then step else math.clamp(step, -limit, limit)
	local moving = math.clamp(speed / 11, 0, 1)
	s.Turn += (math.clamp(diff, -1, 1) * moving - s.Turn) * (1 - math.exp(-dt * 7))
	return pos, yaw, moving
end
return Motion
