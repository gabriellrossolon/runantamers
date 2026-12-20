--!strict
-- Os pesos vêm dos GLBs. Cada cliente anima apenas os ossos da sua cópia.
local Pose = {}
-- Alcance de meia passada e altura do pé relativos à altura do bicho, ciclos/s.
local gait = {
	Bloomback = { .114, .068, 3.35 },
	Mossy = { .092, .053, 3.9 },
	Shroom = { .106, .072, 3.45 },
	Runebark = { .145, .09, 2.2 },
	Grumble = { .142, .083, 2.15 },
	Bark = { .112, .064, 3.05 },
	Sylvar = { .173, .096, 2.8 },
	Void = { .15, 0, 3 },
}
local spirits = { Oculus=true, Phantom=true, Djinn=true, Ignis=true }
-- O Void levita com o manto e a lua em movimento.
local flyers = { Void=true }


function Pose.new(model: Model)
	local name = model:GetAttribute("Species") or model.Name
	local body = model.PrimaryPart
	local root = body and body:FindFirstChild("PoseRoot")
	local bones: {[string]: Bone} = {}
	local groups: {[Bone]: Model} = {}
	local basis = CFrame.identity
	if root and root:IsA("Bone") then
		basis = root.CFrame.Rotation
		for _,bone in root:GetChildren() do
			if bone:IsA("Bone") then
				bones[bone.Name] = bone
				if name=="Bloomback" and body and not body:IsA("MeshPart") then
					local group = model:FindFirstChild(bone.Name)
					if group and group:IsA("Model") then groups[bone] = group end
				end
			end
		end
	end
	return {
		Cast="", Contact=0, Duration=1,
		Name=name, Body=body, Bones=bones, Groups=groups, Basis=basis, Inverse=basis:Inverse(),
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
	local group = s.Groups[bone]
	if group then group:PivotTo(bone.WorldCFrame * bone.Transform) end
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

-- Levitação do guardião.
local function fly(s: any, t: number, clock: number, attack: number, brace: number, glance: number): (number,number,number,number)
	local bones, h = s.Bones, s.Height
	local move = s.Move
	local tired = brace
	local bob = math.sin(clock*2.1)
	local height = h*(.36 - .24*tired + .05*attack) + h*.048*bob*(1-.6*tired)
	if t >= s.NextUpdate then
		local cam,body = workspace.CurrentCamera,s.Body
		local dist = if cam and body then (body.Position-cam.CFrame.Position).Magnitude else 0
		s.NextUpdate = t+(if dist<85 then 0 elseif dist<170 then .05 else .16)
		local sweep = .1*math.sin(clock*2.1-.65) + .2*move + .35*attack - .12*tired
		if bones.SleeveL then apply(s,bones.SleeveL,CFrame.Angles(-.24*move,.22*attack,-sweep)) end
		if bones.SleeveR then apply(s,bones.SleeveR,CFrame.Angles(-.24*move,-.22*attack,sweep)) end
		if bones.Tail then
			apply(s,bones.Tail,CFrame.Angles(-.38*move-.24*attack+.1*bob,0,.19*math.sin(clock*2.1-1.3)))
		end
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
	if name=="Runebark" then
		local left = s.Contact-t
		local casting = s.Cast~="" and left>-.48 and (brace>0 or left<=0)
		local wind = if casting then math.clamp(1-left/s.Duration,0,1)*math.clamp(left/.17,0,1) else 0
		local strike = if casting then math.max(0,1-math.abs(left)/.4)^2 else attack
		local quake = s.Cast=="Quake"
		local lift = if quake then .72 else .44
		if bones.Crown then
			apply(s,bones.Crown,CFrame.Angles(.055*breath+lift*wind-.34*strike-.22*brace,glance*.31,.04*support))
			for _,sign in {-1,1} do
				local side = if sign==1 then "R" else "L"
				local arm,rear = bones["Arm"..side], bones["Rear"..side]
				local a = s.Stride+(if sign==1 then 0 else math.pi)
				if rear then foot(s,rear,a+math.pi,move,0) end
				if arm then
					if casting or attack>.05 then
						local w = if s.Cast=="Crush" then (if sign==1 then 1 else .08) elseif quake then .85 else .33
						apply(s,arm,CFrame.new(0,s.Height*.14*w*wind,-.13*s.Height*strike*w)
							*CFrame.Angles(w*wind*1.21+.19*strike,0,sign*wind*w*.24))
					else
						foot(s,arm,a,move,0)
					end
				end
			end
		end
		return s.Height*(.047*wind-.034*strike),.15*wind-.12*strike,.035*support,if s.Cast=="Crush" then -.21*wind else 0
	end
	if flyers[name] then return fly(s,t,clock,attack,brace,glance) end
	if spirits[name] then return .19+.038*breath,-.12*move,.045*breath,glance*.4 end
	if name=="Bloomback" then
		local sniff = idle * math.max(0, math.sin(clock*1.65))^6
		local left = s.Contact-t
		local wind = if left > 0 then math.clamp(1-left/math.max(.01,s.Duration),0,1) else 0
		local release = if s.Cast ~= "" and left <= 0 then math.max(0,1+left/.34)^2 else 0
		local tuck = math.max(attack,brace,wind,if s.Cast=="BudShell" then release else 0)
		nod -= .19*sniff + .27*tuck
		nod += .055*math.cos(2*s.Stride)*move
		roll = -.045*support
		sway += .11*glance
		if bones.Quills and t >= s.NextUpdate then
			local flare = .035*breath + .13*tuck + .12*release
			apply(s,bones.Quills,CFrame.new(0,s.Height*flare*.28,0)
				*CFrame.Angles(-flare+.035*wave,.045*glance,-.05*support))
		end
	elseif golem then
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
