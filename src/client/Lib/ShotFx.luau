--!strict
-- Tiro do ataque básico dos Runans à distância e híbridos (A2, Config/CombatStyles). Só visual: o dano
-- já é do servidor; o tiro sai antes e chega no instante do golpe (BattleHit).
-- Um tipo por espécie (Shot): pedra, espinho, esporo, semente, nota, vento, água, sombra, fogo, lua, seda.

local RunService = game:GetService("RunService")

local Juice = require(script.Parent.Juice)
local Audio = require(script.Parent.Audio)

local Shape = require(script.Parent.ShotShape)
local ShotFx = {}

type ShotDef = {
	Color: Color3, Size: number, Arc: number, Burst: string, Neon: boolean,
	Wobble: number?, Pitch: number,
}

local rgb = Color3.fromRGB

-- Size é a fração da altura do corpo. Arc é a fração da distância de voo.
local SHOTS: { [string]: ShotDef } = {
	Rock = { Color = rgb(130, 119, 113), Size = .43, Arc = 0.22, Burst = "rocks", Neon = false, Pitch = 0.7 },
	Thorn = { Color = rgb(214, 96, 226), Size = .37, Arc = 0.08, Burst = "shards", Neon = true, Pitch = 1.25 },
	Spore = { Color = rgb(240, 118, 104), Size = .38, Arc = 0.24, Burst = "smoke", Neon = true, Wobble = 0.4, Pitch = 0.9 },
	Seed = { Color = rgb(156, 222, 92), Size = .38, Arc = 0.28, Burst = "spark", Neon = false, Pitch = 1.3 },
	Note = { Color = rgb(176, 136, 255), Size = .39, Arc = 0.04, Burst = "star", Neon = true, Wobble = 0.9, Pitch = 1.45 },
	Wind = { Color = rgb(196, 255, 226), Size = .46, Arc = 0, Burst = "wind", Neon = true, Wobble = 0.5, Pitch = 1.35 },
	Water = { Color = rgb(96, 196, 255), Size = .46, Arc = 0.1, Burst = "specs", Neon = true, Pitch = 1.15 },
	Shadow = { Color = rgb(150, 72, 255), Size = .36, Arc = 0.05, Burst = "energy", Neon = true, Pitch = 0.8 },
	Fire = { Color = rgb(255, 136, 44), Size = .39, Arc = 0.08, Burst = "spark", Neon = true, Pitch = 1 },
	Moon = { Color = rgb(255, 228, 146), Size = .42, Arc = 0, Burst = "star", Neon = true, Pitch = 1.2 },
	Silk = { Color = rgb(238, 230, 255), Size = .42, Arc = 0, Burst = "specs", Neon = true, Pitch = 1.5 },
	Orb = { Color = rgb(255, 255, 255), Size = .32, Arc = 0.1, Burst = "spark", Neon = true, Pitch = 1.1 },
}

ShotFx.Speed = 48 -- studs/s: duração do voo = distância / velocidade (limitada abaixo)
ShotFx.MinFlight = 0.14
ShotFx.MaxFlight = 0.38

local flights: { (number) -> boolean } = {}
local running: RBXScriptConnection? = nil

local function step()
	local now = os.clock()
	for i = #flights, 1, -1 do
		if flights[i](now) then
			table.remove(flights, i)
		end
	end
	if #flights == 0 and running then
		running:Disconnect()
		running = nil
	end
end

-- Tempo de voo para a distância (o cliente dispara esse tanto antes do golpe).
function ShotFx.flight(from: Vector3, to: Vector3): number
	return math.clamp((to - from).Magnitude / ShotFx.Speed, ShotFx.MinFlight, ShotFx.MaxFlight)
end

-- Mantém o porte do adulto. Rajadas abrem espaço entre os tiros sem virar uma parede.
function ShotFx.size(kind: string, height: number, volley: boolean?, weight: number?): number
	local def = SHOTS[kind] or SHOTS.Orb
	local power = if weight then .94+.21*weight else 1
	local k = if volley then .78 else 1
	return math.clamp(height*def.Size,1.45,if kind=="Rock" then 6.2 else 4.6)*k*power
end

function ShotFx.origin(kind: string, pivot: CFrame, height: number, aim: Vector3): Vector3
	local delta = (aim-pivot.Position)*Vector3.new(1,0,1)
	local forward = if delta.Magnitude>.01 then delta.Unit else pivot.LookVector
	local reach = math.min(delta.Magnitude*.34,height*.4)
	if kind=="Rock" then
		return pivot.Position+Vector3.yAxis*height*.72+forward*reach+forward:Cross(Vector3.yAxis)*height*.29
	end
	return pivot.Position+Vector3.yAxis*height*.59+forward*reach
end

-- Ocorre só na confirmação de dano. O clarão central já vem do kit de combate.
function ShotFx.contact(kind: string, pos: Vector3, ground: Vector3, size: number, final: boolean)
	local def = SHOTS[kind] or SHOTS.Orb
	local k = math.clamp(size*.38,.6,1.75)
	Juice.burst(pos,def.Color,if final then 7 else 3,def.Burst,k)
	if kind=="Rock" and final then
		Juice.groundBreak(ground,rgb(138,124,108),math.clamp(size*1.16,3,7))
		Audio.playAt("DodgeLand",ground,{volume=.65,pitch=.72})
	end
end

function ShotFx.launch(kind: string, from: Vector3, to: Vector3, duration: number, target: Model?, loud: boolean, size: number, fan: number?, light: boolean?)
	local def = SHOTS[kind] or SHOTS.Orb
	if (to-from).Magnitude < .01 or duration <= 0 then return end
	local k = size*(if light then .83 else 1)
	local model,part = Shape.make(kind,k,def.Color,light==true)
	model:PivotTo(CFrame.lookAt(from,to))
	local width = k*(if kind=="Rock" then .22 elseif kind=="Silk" then .08 else .16)
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, width, 0)
	a0.Parent = part
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -width, 0)
	a1.Parent = part
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = a0, a1
	trail.Lifetime = if kind=="Rock" then .12 else .16
	trail.LightEmission = if def.Neon then 1 else 0.3
	trail.FaceCamera = true
	trail.Color = ColorSequence.new(def.Color:Lerp(Color3.new(1, 1, 1), 0.5), def.Color)
	trail.Transparency = NumberSequence.new(if kind=="Rock" then .55 else .26,1)
	trail.WidthScale = NumberSequence.new(1, 0)
	trail.Parent = part
	if def.Neon and not light then
		local glow = Instance.new("PointLight")
		glow.Color = def.Color
		glow.Range = 7
		glow.Brightness = 1.6
		glow.Parent = part
	end
	model.Parent = Juice.folder()
	-- Fragmentos no ponto de soltura.
	if not light then Juice.burst(from,def.Color,3,def.Burst,math.min(k*.25,1)) end
	if loud then
		Audio.playAt(if kind=="Rock" then "DodgeWhoosh" else "LassoThrow",from,{volume=.42,pitch=def.Pitch})
	end
	local offset = if target then to-target:GetPivot().Position else Vector3.zero
	local arc = math.min((to-from).Magnitude*def.Arc,math.max(2,k*.93))
	local side = (to - from).Unit:Cross(Vector3.yAxis)
	local start = os.clock()
	local previous = from
	table.insert(flights, function(now: number): boolean
		if not model.Parent or (target and not target.Parent) then
			model:Destroy()
			return true
		end
		if target then
			to = target:GetPivot().Position + offset
		end
		local a = math.clamp((now - start) / duration, 0, 1)
		local p = from:Lerp(to, a) + Vector3.yAxis * (4*a*(1-a)*arc)
		if def.Wobble then
			p += side * math.sin(a * math.pi * 3) * def.Wobble * (1 - a)
		end
		if fan then
			p += side * math.sin(a * math.pi) * fan
		end
		-- BattleHit/SkillUsed confirmam o impacto. Ao chegar não há direção para lookAt.
		if a >= 1 then
			model:PivotTo(CFrame.new(to)*part.CFrame.Rotation)
			for _,piece in model:GetChildren() do
				if piece:IsA("BasePart") then piece.Transparency = 1 end
			end
			trail.Enabled = false
			local lamp = part:FindFirstChildOfClass("PointLight")
			if lamp then lamp.Enabled = false end
			game:GetService("Debris"):AddItem(model,trail.Lifetime)
			return true
		end
		local direction = p-previous
		local cam = workspace.CurrentCamera
		local pose = if direction.Magnitude>.001 then CFrame.lookAlong(p,direction) else CFrame.new(p)*part.CFrame.Rotation
		if kind=="Note" and cam then
			pose = CFrame.new(p)*cam.CFrame.Rotation*CFrame.Angles(0,0,.25*math.sin(a*6))
		elseif kind=="Rock" then
			pose *= CFrame.Angles(-a*5,a*2.3,a*1.3)
		elseif kind=="Moon" or kind=="Wind" then
			pose *= CFrame.Angles(0,0,a*1.6-.8)
		else
			pose *= CFrame.Angles(0,0,a*5)
		end
		model:PivotTo(pose)
		previous = p
		return false
	end)
	if not running then
		running = RunService.Heartbeat:Connect(step)
	end
end

return ShotFx
