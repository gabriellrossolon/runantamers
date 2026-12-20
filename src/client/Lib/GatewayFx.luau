--!strict
-- Camadas montadas por tools/dress_portals. Só o cliente anima o cenário.
local Fx = {}
type Layer = {part: BasePart, base: CFrame, size: Vector3, faces: {Decal}}
export type State = {
	layers: {[string]: Layer}, motes: ParticleEmitter, vents: {ParticleEmitter},
	phase: number, charge: number, wave: number, surge: number, elapsed: number,
	open: boolean, id: string, close: boolean, baseRate: number,
}
local speed: {[string]: number} = {Forest=.54, Volcano=1.14, Desert=-.38, Hub=-.67}

function Fx.bind(model: Model, id: string, open: boolean): State?
	local art = model:FindFirstChild("GatewayArt")
	if not art then return nil end
	local layers: {[string]: Layer} = {}
	local vents: {ParticleEmitter} = {}
	for _,part in art:GetChildren() do
		if not part:IsA("BasePart") then continue end
		if part.Name == "Vent" then
			local vent = part:FindFirstChildOfClass("ParticleEmitter")
			if vent then table.insert(vents,vent) end
		end
		if part.Name ~= "Whorl" and part.Name ~= "Script" and part.Name ~= "Heart" and part.Name ~= "Ripple" then continue end
		local faces: {Decal} = {}
		for _,d in part:GetChildren() do
			if d:IsA("Decal") then table.insert(faces,d) end
		end
		layers[part.Name] = {part=part, base=part.CFrame, size=part.Size, faces=faces}
	end
	local drift = art:FindFirstChild("Drift")
	local motes = drift and drift:FindFirstChildOfClass("ParticleEmitter")
	if not motes then return nil end
	return {layers=layers, motes=motes, vents=vents, baseRate=motes.Rate, id=id, open=open,
		phase=0, charge=0, wave=1, surge=0, elapsed=0, close=false}
end

function Fx.pulse(s: State, travel: boolean)
	s.wave=0
	s.surge=if travel then 1 else .5
	s.motes:Emit(if travel then 26 else 9)
end

local function draw(layer: Layer?, angle: number, scale: number, alpha: number)
	if not layer then return end
	layer.part.CFrame=layer.base*CFrame.Angles(0,0,angle)
	if scale~=1 then
		layer.part.Size=Vector3.new(layer.size.X*scale,layer.size.Y*scale,layer.size.Z)
	end
	for _,face in layer.faces do face.Transparency=1-math.clamp(alpha,0,1) end
end

function Fx.step(s: State, distance: number, dt: number, hide: number, light: PointLight?, shake: number)
	s.elapsed+=dt
	if distance>55 and s.elapsed<1/24 then return end
	dt=math.min(s.elapsed,.12)
	s.elapsed=0
	local visible=distance<195
	s.motes.Enabled=visible and hide<.6
	for _,vent in s.vents do vent.Enabled=visible end
	if not visible then return end
	local near=math.clamp((34-distance)/24,0,1)
	s.charge+=(near-s.charge)*(1-math.exp(-dt*5))
	if distance<23 and not s.close then
		s.close=true
		Fx.pulse(s,false)
	elseif distance>30 then s.close=false end
	s.wave=math.min(1,s.wave+dt*1.22)
	s.surge=math.max(0,s.surge-dt*1.6)
	local power=s.charge*(if s.open then 1 else .45)
	s.phase+=(speed[s.id] or .5)*dt*(1+1.35*power+5*s.surge)
	local a=s.phase
	local beat=.5+.5*math.sin(a*4)
	local glow=if s.id=="Volcano" then .65*beat+.35*math.sin(a*14)^2 else beat
	local opacity=(1-hide)*(if s.open then 1 else .74)
	local spin=if s.id=="Hub" then -a*.32 else -a*.48
	draw(s.layers.Whorl,a,1,opacity*(.58+.24*power+.12*glow))
	draw(s.layers.Script,spin+shake*math.sin(a*31)*.08,1,opacity*(.76+.22*power))
	draw(s.layers.Heart,0,.72+.24*glow+.26*power+1.1*s.surge,opacity*(.78+.2*power))
	draw(s.layers.Ripple,0,.16+.96*s.wave,opacity*math.sin(s.wave*math.pi))
	if light then light.Brightness=(1.1+glow*.75+power*1.7+s.surge*3)*opacity end
	s.motes.Rate=s.baseRate*(1+power*1.8)
end

return Fx
