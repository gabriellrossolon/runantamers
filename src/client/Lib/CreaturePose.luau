--!strict
-- Os pesos vêm dos GLBs. Cada cliente anima apenas os ossos da sua cópia.
local FormFx = require(script.Parent.FormFx)
local Visual = require(script.Parent.CreatureVisual)
local Pose = {}
-- Amplitudes do corpo. Os ossos de cada malha recebem a mesma fase do gesto.
local function profile(idle: number, step: number, dive: number, recoil: number, cast: number, hit: number, fall: number, air: boolean)
	return { Idle=idle, Step=step, Dive=dive, Recoil=recoil, Cast=cast, Hit=hit, Fall=fall, Air=air }
end
local Quad = profile(.014,.018,.05,.07,.06,.075,.14,false)
local Biped = profile(.023,.04,.12,.14,.11,.13,.21,false)
local Round = profile(.038,.065,.16,.18,.14,.17,.27,false)
local Hover = profile(.048,.024,.24,.22,.18,.23,.36,true)
local Fly = profile(.07,.052,.34,.16,.24,.19,.32,true)

local function gaitOf(anatomy: typeof(Quad), reach: number, lift: number, rate: number)
	return { Profile=anatomy, Reach=reach, Lift=lift, Rate=rate }
end
local gait: {[string]: typeof(gaitOf(Quad,0,0,0))} = {
	Bloomback = gaitOf(Round, .114, .068, 3.35),
	Mossy = gaitOf(Quad, .092, .053, 3.9),
	Shroom = gaitOf(Round, .106, .072, 3.45),
	Runebark = gaitOf(Quad, .151, .071, 2.58),
	Grumble = gaitOf(Biped, .142, .083, 2.15),
	Bark = gaitOf(Quad, .112, .064, 3.05),
	Sylvar = gaitOf(Quad, .173, .096, 2.8),
	Void = gaitOf(Hover, .15, 0, 3), Void_Jovem = gaitOf(Hover, .15, 0, 3), Void_Adulto = gaitOf(Hover, .15, 0, 3),
	-- Formas por estágio (PoseKey = nome do modelo, Config/Evolution): a forma muda, o passo também.
	Bark_Jovem = gaitOf(Biped, .118, .058, 3.3), Bark_Adulto = gaitOf(Biped, .138, .068, 2.85),
	Mossy_Jovem = gaitOf(Quad, .122, .052, 3.25), Mossy_Adulto = gaitOf(Quad, .136, .059, 2.95),
	Grumble_Jovem = gaitOf(Biped, .145, .065, 2.55), Grumble_Adulto = gaitOf(Biped, .15, .061, 2.35),
	Shroom_Jovem = gaitOf(Biped, .103, .042, 3.65), Shroom_Adulto = gaitOf(Biped, .13, .064, 3),
	Sylvar_Jovem = gaitOf(Quad, .157, .076, 2.6), Sylvar_Adulto = gaitOf(Quad, .15, .067, 2.35),
	Chime = gaitOf(Round, .104, .044, 3.8), Chime_Jovem = gaitOf(Quad, .126, .058, 3.25), Chime_Adulto = gaitOf(Quad, .144, .067, 2.8),
	Dewy = gaitOf(Round, .105, .038, 3.85), Dewy_Jovem = gaitOf(Quad, .146, .054, 3.65), Dewy_Adulto = gaitOf(Quad, .155, .06, 3.35),
	Wick = gaitOf(Round, .102, .039, 3.9), Wick_Jovem = gaitOf(Biped, .122, .054, 3.3), Wick_Adulto = gaitOf(Biped, .14, .072, 2.86),
	Loom = gaitOf(Hover, .15, 0, 2.6), Loom_Jovem = gaitOf(Quad, .135, .061, 3.1), Loom_Adulto = gaitOf(Quad, .144, .055, 2.8),
	Eclipse = gaitOf(Fly, .15, 0, 2.8), Eclipse_Jovem = gaitOf(Fly, .15, 0, 2.8), Eclipse_Adulto = gaitOf(Fly, .15, 0, 2.6),
}

function Pose.new(model: Model)

	local name = model:GetAttribute("Species") or model.Name
	-- Modelo do estágio (ex.: "Bark_Jovem"); CreatureVisual.asset grava. Sem ele, a própria espécie.
	local key = model:GetAttribute("PoseKey") or name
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
	local style = gait[key] or gait[name] or gait.Shroom
	local state = {
		Side=0, Shot=0, Throw=0, Projectile=false, HitAt=-10, Down=0, PowerAt=-10, Windup=1,
		GroundOffset=0, Fx=nil :: FormFx.State?, Cast="", Contact=0, Duration=1,
		Name=name, Key=key, Flyer=style.Profile.Air, Body=body, Bones=bones, Groups=groups, Basis=basis, Inverse=basis:Inverse(),
		Height=0, Style=style,
		Stride=math.random()*2*math.pi, Move=0, PivotStep=0, Extension=1, NextUpdate=0, Rate=.94+math.random()*.12,
	}
	local function refreshSize()
		state.Height = model:GetExtentsSize().Y
		state.Fx = FormFx.attach(model)
	end
	state.GroundOffset = Visual.fitGallery(model, refreshSize)
	refreshSize()
	return state
end
export type State = typeof(Pose.new(Instance.new("Model")))

-- A fase acompanha a distância. Limitar a cadência evita pernas girando no sprint.
function Pose.advance(s: State, distance: number, dt: number, rotation: number?, side: number?): boolean
	s.Side += ((side or 0)-s.Side)*(1-math.exp(-dt*24))
	local reach = math.max(.001,s.Height*s.Style.Reach)
	-- Mesmo com o centro parado, cada pata percorre um arco ao virar.
	local arc = 0
	if rotation and not s.Flyer and math.abs(rotation) > .12*dt then
		arc = rotation*s.Height*(if s.Bones.RearL then .38 else .23)
	end
	distance += math.abs(arc)
	local pivot = if distance > .0001 then arc/distance else 0
	s.PivotStep += (pivot-s.PivotStep)*(1-math.exp(-dt*20))
	local speed = distance/math.max(dt,.001)
	local old = s.Stride
	local cap = s.Style.Rate*s.Rate
	local target = math.clamp(speed/(reach*cap*3.2),0,1)
	-- Acima da cadência de trote só o alcance cresce. Idle e flexão ficam em [0,1].
	s.Extension = math.clamp(speed/(4*reach*cap),1,1.18)
	s.Move += (target-s.Move)*(1-math.exp(-dt*18))
	local cycles = distance/(4*reach*s.Extension*math.max(.08,s.Move))
	s.Stride = (old + 2*math.pi*math.min(cycles,dt*cap))%(2*math.pi)
	-- Voador não pisa: sem "contato" (nada de poeira de passos).
	return not s.Flyer and math.sin(old)*math.sin(s.Stride)<0
end

local function apply(s: State, bone: Bone, pose: CFrame)
	-- A raiz do GLB vem rotacionada 180 graus no importador do Studio.
	bone.Transform = s.Inverse*pose*s.Basis
	local group = s.Groups[bone]
	if group then group:PivotTo(bone.WorldCFrame * bone.Transform) end
end

local function foot(s: State, bone: Bone, phase: number, move: number, strike: number, side: number, lateral: number)
	local u = (phase/(2*math.pi))%1
	-- Contato linear do calcanhar à ponta. Retorno em arco só durante o balanço.
	local swing = math.max(0,2*u-1)
	local z = if u<.5 then 4*u-1 else 1-2*swing*swing*(3-2*swing)
	local lift = math.sin(math.pi*swing)^2
	local flex = math.sin(2*math.pi*swing)*move
	local h = s.Height
	-- Durante o apoio, compensa a rotação do corpo. As patas da frente
	-- e de trás se deslocam em sentidos opostos.
	local pivot = s.PivotStep
	local stride = z*move*s.Extension*s.Style.Reach
	local travel = stride*(math.sqrt(math.max(0,1-s.Side*s.Side))*(1-math.abs(pivot))+side*pivot*(if lateral==0 then 1 else .6)) - .075*strike
	local rise = lift*move*s.Style.Lift + .046*strike
	apply(s,bone,CFrame.new(h*stride*(pivot*lateral-s.Side*(1-math.abs(pivot))),h*rise,h*travel)*CFrame.Angles(-.115*flex+.12*strike,0,0))
end

-- Levitação do guardião.
local function fly(s: State, t: number, clock: number, attack: number, brace: number, glance: number): (number,number,number,number)
	local bones, h = s.Bones, s.Height
	local move = s.Move
	local tired = brace
	local cocoon = s.Key=="Loom"
	local p = s.Style.Profile
	local flap = if p == Fly then math.sin(clock*7.4) else 0
	local bob = math.sin(clock*2.1)+flap*.23
	local height = h*(.36 - .19*tired + .05*attack) + h*p.Idle*bob*(1-.6*tired)
	if t >= s.NextUpdate then
		local cam,body = workspace.CurrentCamera,s.Body
		local dist = if cam and body then (body.Position-cam.CFrame.Position).Magnitude else 0
		s.NextUpdate = t+(if dist<85 then 0 elseif dist<170 then .05 else .16)
		local sweep = .18*flap + .1*math.sin(clock*2.1-.65) + .2*move + .35*attack - .12*tired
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
	return s.GroundOffset+height, -.2*move + .1*tired, .06*math.sin(clock*1.7)*(1 - tired), if cocoon then .54*math.sin(clock*.64) else glance*.35
end

local function sampleRig(s: State,t: number,attack: number,brace: number,phase: number): (number,number,number,number)
	local name, bones = s.Name,s.Bones
	local clock = t*s.Rate+phase
	local golem, deer = name=="Grumble",name=="Sylvar"
	local move = s.Move*(1-.75*brace)*(1-.6*attack)
	local idle = (1-move)*(1-brace)*(1-attack)
	if s.Fx then FormFx.update(s.Fx,t,clock,move,idle) end
	local breath = math.sin(clock*(if golem then 1.55 else 2.55))
	local glance = math.noise(clock*.41,phase)*idle
	local wave = math.cos(s.Stride)*move
	local support = math.sin(s.Stride)*move
	local nod = .04*breath-.16*brace-.22*attack
	local sway = glance*.23
	local roll,yaw,hop = 0,0,0
	if name=="Runebark" then
		local left = s.Contact-t
		local casting = s.Cast~="" and left>-.48 and (brace>0 or left<=0)
		local wind = if casting then math.clamp(1-left/s.Duration,0,1)*math.clamp(left/.17,0,1) else 0
		local strike = if casting then math.max(0,1-math.abs(left)/.4)^2 else attack
		local quake = s.Cast=="Quake"
		local lift = if quake then .72 else .44
		if bones.Crown then
			apply(s,bones.Crown,CFrame.Angles(.055*breath+lift*wind-.24*strike-.17*brace,glance*.31,.04*support))
			for sign=-1,1,2 do
				local side = if sign==1 then "R" else "L"
				local arm,rear = bones["Arm"..side], bones["Rear"..side]
				local a = s.Stride+(if sign==1 then 0 else math.pi)
				if rear then foot(s,rear,a+math.pi,move,0,sign,-.8) end
				if arm then
					if casting or attack>.05 then
						local w = if s.Cast=="Crush" then (if sign==1 then 1 else .08) elseif quake then .85 else .33
						apply(s,arm,CFrame.new(0,s.Height*.14*w*wind,-.13*s.Height*strike*w)
							*CFrame.Angles(w*wind*.94+.09*strike,0,sign*wind*w*.24))
					else
						foot(s,arm,a,move,0,sign,.8)
					end
				end
			end
		end
		-- O tronco volta ao plano das patas no impacto. A cabeça e os braços
		-- completam o golpe sem empurrar os quatro apoios para baixo do chão.
		return s.GroundOffset+s.Height*.056*wind,.15*wind,.018*support,if s.Cast=="Crush" then -.21*wind else 0
	end
	if s.Flyer then return fly(s,t,clock,attack,brace,glance) end
	if name=="Bloomback" then
		local sniff = idle * math.max(0, math.sin(clock*1.65))^6
		local left = s.Contact-t
		local wind = if left > 0 then math.clamp(1-left/math.max(.01,s.Duration),0,1) else 0
		local release = if s.Cast ~= "" and left <= 0 then math.max(0,1+left/.34)^2 else 0
		local tuck = math.max(attack,brace,wind,release)
		nod -= .19*sniff + .27*tuck
		nod += .055*math.cos(2*s.Stride)*move
		roll = -.045*support
		sway += .11*glance
		if bones.Quills and t >= s.NextUpdate then
			local flare = .035*breath + .13*tuck + .12*release
			apply(s,bones.Quills,CFrame.new(0,s.Height*flare*.28,0)
				*CFrame.Angles(-flare+.035*wave,.045*glance,-.05*support))
		end
	elseif s.Key=="Bark_Adulto" then
		-- Crown divide o rosto na altura da testa. O tronco acompanha o
		-- olhar e o golpe como uma peça só, sem torcer a pele sobre os olhos.
		yaw = .115*glance + .035*wave - .105*attack
	elseif name=="Chime" then
		local beat = FormFx.beat(clock)*2*math.pi
		nod += idle*.102*math.cos(beat)
		sway += idle*.08*math.sin(beat*.5)
	elseif name=="Dewy" then
		local bounce = math.max(0,math.sin(clock*1.65))^8*idle
		hop = s.Height*(.06*bounce+.032*move*math.sin(s.Stride)^4)
		nod += .09*bounce-.08*support
	elseif golem then
		roll,yaw = -.036*support,.082*wave-.17*attack
		-- Recolhe o ombro direito e gira o tronco junto com o braço.
		yaw += .26*s.Throw-.21*s.Shot
		roll += .09*s.Throw-.085*s.Shot
		sway -= roll
	elseif s.Key=="Mossy" then -- só o filhote; Jovem/Adulto (quadrúpedes maiores) usam o passo genérico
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
		if s.Key=="Bark_Adulto" then
			bones.Crown.Transform = CFrame.identity
		else
			apply(s,bones.Crown,CFrame.Angles(nod,glance*.64-yaw*.55,sway))
		end
		if bones.Tail then
			apply(s,bones.Tail,CFrame.Angles(.09*breath,(if name=="Dewy" or name=="Loom" then .16 else .34)*math.sin(clock*4)+.1*support,0))
		end
		for sign=-1,1,2 do
			local side = if sign==1 then "R" else "L"
			local angle = s.Stride+(if sign==1 then 0 else math.pi)
			local front,rear,arm = bones["Foot"..side],bones["Rear"..side],bones["Arm"..side]
			if front then foot(s,front,angle,move,if sign==1 then attack else 0,sign,if rear then .8 else 0) end
			if rear then
				-- Marche à quatre temps, puis trot diagonal.
				foot(s,rear,angle+math.pi-(1-move)*1.15,move,0,sign,-.8)
			end
			if arm then
				local punch = if sign==1 then attack else -.32*attack
				local swing = -sign*wave*(if golem then .3 else .44)
				local lift = swing+punch*(if golem then .82 else .9)+brace*.41
				local open = .07+.045*breath+.14*brace
				if golem then
					lift += if sign==1 then 1.38*s.Shot-.94*s.Throw else .48*s.Throw-.24*s.Shot
					open += .22*s.Throw
				else
					lift += .46*s.Shot
				end
				apply(s,arm,CFrame.Angles(lift,0,sign*open))
			end
		end
	end
	return s.GroundOffset+hop,0,roll,yaw
end
-- Relógios locais, independentes do relógio dos golpes selvagens.
function Pose.prepare(s: State, now: number, duration: number, projectile: boolean?)
	s.Projectile = projectile==true
	s.Windup = math.max(.01,duration)
	s.PowerAt = now+duration
end

function Pose.sample(s: State,t: number,attack: number,brace: number,phase: number): (number,number,number,number)
	local p = s.Style.Profile
	local left = s.PowerAt-t
	local charge = math.clamp(1-left/s.Windup,0,1)*math.clamp(left/.09,0,1)
	local release = if left<=0 then math.max(0,1+left/.26)^2 else 0
	local age = math.clamp((t-s.HitAt)/.32,0,1)
	local hit = math.sin(age*math.pi*2)*(1-age)^2
	local down = s.Down
	if s.Projectile and left>0 then
		s.Throw = charge
		s.Shot = math.max(s.Shot,math.clamp(1-left/.1,0,1)^2)
	end
	local drive = math.max(attack,if s.Projectile then 0 else release*.65)*(1-down)
	local y,pitch,roll,yaw = sampleRig(s,t,drive,math.max(brace,charge,down),phase)
	local gaitRoll = p.Step*math.sin(s.Stride)*s.Move
	local rest = p.Idle*math.sin(t*s.Rate*2.1+phase)*(1-s.Move)
	local recoil = p.Recoil*s.Shot + p.Hit*hit
	if p.Air then
		y += s.Height*(charge*p.Cast*.5-down*.25)
	else
		y += s.Height*p.Step*s.Move*math.sin(s.Stride)^2*.42
	end
	return y,pitch+(charge-release)*p.Cast-drive*p.Dive+recoil,
		roll+(rest+gaitRoll)*(1-down)-s.Side*.07+recoil*.42+p.Fall*down,yaw
end
return Pose
