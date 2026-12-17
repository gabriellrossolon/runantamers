--!strict
-- Os pesos vêm dos GLBs. Cada cliente anima apenas os ossos da sua cópia.
local Pose = {}
-- Alcance de meia passada e altura do pé relativos à altura do bicho, ciclos/s.
local gait = {
	Mossy = { .092, .053, 3.9 },
	Shroom = { .106, .072, 3.45 },
	Grumble = { .142, .083, 2.15 },
	Bark = { .112, .064, 3.05 },
	Sylvar = { .173, .096, 2.8 },
	Void = { .15, 0, 3 },
}
local spirits = { Oculus=true, Phantom=true, Djinn=true, Ignis=true }
-- Voadores: pairam acima do chão e batem as asas (ossos WingL/WingR; a lua do Void é o Crown).
local flyers = { Void=true }


function Pose.new(model: Model)
	local name = model:GetAttribute("Species") or model.Name
	local body = model.PrimaryPart
	local root = body and body:FindFirstChild("PoseRoot")
	local bones: {[string]: Bone} = {}
	local basis = CFrame.identity
	if root and root:IsA("Bone") then
		basis = root.CFrame.Rotation
		for _,bone in root:GetChildren() do
			if bone:IsA("Bone") then bones[bone.Name] = bone end
		end
	end
	return {
		Name=name, Body=body, Bones=bones, Basis=basis, Inverse=basis:Inverse(),
		Height=model:GetExtentsSize().Y, Style=gait[name] or gait.Shroom,
		Stride=math.random()*2*math.pi, Move=0, NextUpdate=0, Rate=.94+math.random()*.12,
	}
end
export type State = typeof(Pose.new(Instance.new("Model")))

-- A fase acompanha a distância. Limitar a cadência evita pernas girando no sprint.
function Pose.advance(s: State, distance: number, dt: number): boolean
	local reach = s.Height*s.Style[1]
	local speed = distance/math.max(dt,.001)
	local old = s.Stride
	local target = math.clamp(speed/(reach*10),0,1)
	s.Move += (target-s.Move)*(1-math.exp(-dt*18))
	local cycles = distance/(4*reach*math.max(.32,target))
	s.Stride = (old + 2*math.pi*math.min(cycles,dt*s.Style[3]*s.Rate))%(2*math.pi)
	-- Voador não pisa: sem "contato" (nada de poeira de passos).
	return not flyers[s.Name] and math.sin(old)*math.sin(s.Stride)<0
end

local function apply(s: State, bone: Bone, pose: CFrame)
	-- A raiz do GLB vem rotacionada 180 graus no importador do Studio.
	bone.Transform = s.Inverse*pose*s.Basis
end

local function foot(s: State, bone: Bone, phase: number, move: number, strike: number)
	local u = (phase/(2*math.pi))%1
	-- Contato linear do calcanhar à ponta. Retorno em arco só durante o balanço.
	local swing = math.max(0,2*u-1)
	local z = if u<.5 then 4*u-1 else 1-2*swing*swing*(3-2*swing)
	local lift = math.sin(math.pi*swing)^2
	local flex = math.sin(2*math.pi*swing)*move
	local h = s.Height
	local travel = z*move*s.Style[1] - .075*strike
	local rise = lift*move*s.Style[2] + .046*strike
	apply(s,bone,CFrame.new(0,h*rise,h*travel)*CFrame.Angles(-.19*flex+.18*strike,0,0))
end

-- Voo: altura de cruzeiro (fração da altura do bicho), batida de asa em repouso e em movimento (Hz).
local function fly(s: any, t: number, clock: number, attack: number, brace: number, glance: number): (number,number,number,number)
	local bones, h = s.Bones, s.Height
	local move = s.Move
	-- Atordoado/preparando: desce perto do chão e as asas quase param.
	local tired = brace
	local hz = (2.6 + 2.2*move)*(1 - .6*tired) + 3*attack
	s.Wing = (s.Wing or 0) + 2*math.pi*hz*math.min(t - (s.WingT or t), .1)
	s.WingT = t
	local beat = math.sin(s.Wing)
	local bob = math.sin(clock*2.1)
	local height = h*(.36 - .24*tired + .05*attack) + h*.045*bob + h*.02*beat*(1 - tired)
	if t >= s.NextUpdate then
		local cam,body = workspace.CurrentCamera,s.Body
		local dist = if cam and body then (body.Position-cam.CFrame.Position).Magnitude else 0
		s.NextUpdate = t+(if dist<85 then 0 elseif dist<170 then .05 else .16)
		-- Asas: arco amplo para cima/baixo; no bote recolhem para trás; cansadas caem.
		local spread = (.55 + .2*move)*(1 - .55*tired) * (1 - .5*attack)
		local wing = beat*spread + .25*attack - .35*tired
		if bones.WingL then apply(s,bones.WingL,CFrame.Angles(0,.35*attack,wing)) end
		if bones.WingR then apply(s,bones.WingR,CFrame.Angles(0,-.35*attack,-wing)) end
		if bones.Crown then
			-- A lua segue o corpo com atraso (inércia) e olha em volta.
			apply(s,bones.Crown,CFrame.Angles(.14*math.sin(clock*2.1 - .9) - .25*attack + .2*tired, glance*.5, .12*math.sin(clock*1.3)))
		end
	end
	-- Inclina para frente ao voar e mergulha no bote.
	return height, -.2*move - .3*attack + .1*tired, .06*math.sin(clock*1.7)*(1 - tired), glance*.35
end

function Pose.sample(s: State,t: number,attack: number,brace: number,phase: number): (number,number,number,number)
	local name, bones = s.Name,s.Bones
	local clock = t*s.Rate+phase
	local golem, deer = name=="Grumble",name=="Sylvar"
	local move = s.Move*(1-.75*brace)*(1-.6*attack)
	local idle = (1-move)*(1-brace)*(1-attack)
	local breath = math.sin(clock*(if golem then 1.55 else 2.55))
	local glance = math.noise(clock*.41,phase)*idle
	local wave = math.cos(s.Stride)*move
	local support = math.sin(s.Stride)*move
	local nod = .04*breath-.16*brace-.22*attack
	local sway = glance*.23
	local roll,yaw = 0,0
	if flyers[name] then return fly(s,t,clock,attack,brace,glance) end
	if spirits[name] then return .19+.038*breath,-.12*move,.045*breath,glance*.4 end
	if golem then
		roll,yaw = -.036*support,.082*wave-.17*attack
		sway -= roll
	elseif name=="Mossy" then
		nod += .24*math.sin(clock*3.6)+.19*wave
		sway += .23*support
	elseif name=="Shroom" then
		roll = -.047*support
		sway -= .11*math.sin(s.Stride-.45)*move+.075*breath
	elseif deer then
		nod -= .38*idle*math.max(0,math.sin(clock*.82))^6
		nod += .075*math.sin(2*s.Stride)*move
	else
		sway += .08*support
		nod -= .18*attack
	end
	if bones.Crown and t>=s.NextUpdate then
		local cam,body = workspace.CurrentCamera,s.Body
		local dist = if cam and body then (body.Position-cam.CFrame.Position).Magnitude else 0
		s.NextUpdate = t+(if dist<85 then 0 elseif dist<170 then .05 else .16)
		apply(s,bones.Crown,CFrame.Angles(nod,glance*.64-yaw*.55,sway))
		if bones.Tail then
			apply(s,bones.Tail,CFrame.Angles(.16*breath,.43*math.sin(clock*4)+.14*support,0))
		end
		for _,sign in {-1,1} do
			local side = if sign==1 then "R" else "L"
			local angle = s.Stride+(if sign==1 then 0 else math.pi)
			local front,rear,arm = bones["Foot"..side],bones["Rear"..side],bones["Arm"..side]
			if front then foot(s,front,angle,move,if sign==1 then attack else 0) end
			if rear then
				-- Marche à quatre temps, puis trot diagonal.
				foot(s,rear,angle+math.pi-(1-move)*1.15,move,0)
			end
			if arm then
				local punch = if sign==1 then attack else -.32*attack
				local swing = -sign*wave*(if golem then .38 else .55)
				apply(s,arm,CFrame.Angles(swing+punch*.98-brace*.32,0,sign*(.07+.045*breath+.14*brace)))
			end
		end
	end
	return 0,0,roll,yaw
end
return Pose
