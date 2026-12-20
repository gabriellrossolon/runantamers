-- Executar em Edit. Mantém a geometria de colisão, os gatilhos e o destino.
assert(not game:GetService("RunService"):IsRunning())
local V,C,A,M,rgb=Vector3.new,CFrame.new,CFrame.Angles,Enum.Material,Color3.fromRGB
local pi=math.pi
local gold,cream=rgb(227,159,55),rgb(255,234,160)
local palette={
	Forest={M.Wood,rgb(103,60,38),rgb(57,132,69),rgb(151,255,113),rgb(9,64,52),91438805053805,126941874734351},
	Desert={M.Sandstone,rgb(182,102,48),rgb(247,188,96),rgb(255,205,78),rgb(92,38,28),108852916609535,116108475646494},
	Volcano={M.Basalt,rgb(48,39,58),rgb(101,47,49),rgb(255,91,22),rgb(77,12,20),108852916609535,99305580290807},
	Hub={M.Marble,rgb(37,62,110),rgb(119,184,210),rgb(94,230,255),rgb(19,32,87),108852916609535,114251414049828},
}
local function dress(m)
	local id=m.Name:sub(8)
	local material,stone,trim,light,deep,sprite,glyph=table.unpack(palette[id])
	local center=C(m.Veil.Position)*m.Gate.CFrame.Rotation
	local art=Instance.new("Folder")
	art.Name="GatewayArt"
	local function piece(name,c,size,col,mat,round)
		local p=Instance.new("Part")
		p.Name=name
		p.Anchored,p.CanCollide,p.CanTouch,p.CanQuery=true,false,false,false
		p.Material,p.Color,p.Size,p.CFrame=mat or M.SmoothPlastic,col,size,center*c
		p.CastShadow=p.Material~=M.Neon and size.Magnitude>3
		if round then
			local mesh=Instance.new("SpecialMesh")
			mesh.MeshType=Enum.MeshType.Sphere
			mesh.Parent=p
		end
		p.Parent=art
		return p
	end
	local function line(a,b,width,col,mat)
		return piece("Strand",CFrame.lookAt((a+b)/2,b),V(width,width,(a-b).Magnitude+.18),col,mat)
	end
	local function disk(name,x,y,z,r,depth,color,mat)
		local p=piece(name,C(x,y,z)*A(0,pi/2,0),V(depth,r*2,r*2),color,mat)
		p.Shape=Enum.PartType.Cylinder
		return p
	end
	for _,p in m:GetChildren() do
		if p.Name=="Stone" or p.Name=="Keystone" or p.Name=="Base" then
			p.Material,p.Color=material,stone
		elseif p.Name=="Step" then p.Material,p.Color=material,trim
		elseif p.Name=="Gem" or p.Name=="KeyGem" or p.Name=="Rune" then p.Color=light
		elseif p.Name=="Lamp" then
			local c,s=p:GetBoundingBox()
			local params=RaycastParams.new()
			params.FilterType=Enum.RaycastFilterType.Include
			params.FilterDescendantsInstances=if id=="Hub" then {workspace.Terrain,workspace.World.Biomes.Forest.Decor.Trails} else {workspace.Terrain,workspace.World.Hub.Landscape}
			local hit=workspace:Raycast(c.Position+V(0,12,0),V(0,-40,0),params)
			if hit then p:PivotTo(p:GetPivot()+V(0,hit.Position.Y-c.Y+s.Y/2,0)) end
		end
	end
	m.Rune.Transparency=.73
	m.ModelStreamingMode=Enum.ModelStreamingMode.Atomic
	m.Label.CFrame=center*C(0,17.2,0)
	m.Core.Color,m.Core.Material,m.Core.Transparency=deep,M.SmoothPlastic,.025
	m.Veil.Material,m.Veil.Color,m.Veil.Transparency=M.SmoothPlastic,light,.89
	m.Core.PointLight.Color,m.Core.PointLight.Brightness=light,1.4
	m.Core.ParticleEmitter.Enabled=false
	local open=require(game.ReplicatedStorage.Shared.Config.Worlds)[id].Open
	-- Cada camada tem duas faces. A rotação é local e não altera as posições do mapa.
	local function layer(name,asset,diam,z,color,opacity)
		local plane=piece(name,C(0,0,0),V(diam,diam,z*2),color)
		plane.Transparency,plane.CastShadow=1,false
		for _,face in {Enum.NormalId.Front,Enum.NormalId.Back} do
			local d=Instance.new("Decal")
			d.Face,d.Texture,d.Color3=face,"rbxassetid://"..asset,color
			d.ZIndex=math.round(z*100)
			d.Transparency=1-opacity
			d.Parent=plane
		end
	end
	layer("Whorl",135612297166754,15.3,.22,light,.78)
	layer("Script",glyph,15.1,.27,light:Lerp(cream,.28),.8)
	layer("Heart",70376639194265,10,.32,light,.94)
	layer("Ripple",122432846606837,14.8,.37,cream,0)
	local source=piece("Drift",C(0,if id=="Forest" then 5 else -5,0),V(11,1.5,3),light)
	source.Transparency,source.CastShadow=1,false
	local e=Instance.new("ParticleEmitter")
	e.Name="Motes"
	e.Texture="rbxassetid://"..sprite
	e.EmissionDirection=if id=="Forest" then Enum.NormalId.Bottom else Enum.NormalId.Top
	e.Rate=if open then 6 else 3
	e.Lifetime=NumberRange.new(1.5,2.8)
	e.Speed=NumberRange.new(2,5)
	e.LightEmission=.72
	e.LightInfluence=0
	e.SpreadAngle=Vector2.new(23,37)
	e.Rotation=NumberRange.new(-180,180)
	e.RotSpeed=NumberRange.new(-110,110)
	e.Color=ColorSequence.new(light,cream)
	e.Acceleration=if id=="Desert" then V(4,0,0) elseif id=="Volcano" then V(0,4,0) else V(0,0,0)
	e.Size=NumberSequence.new({NumberSequenceKeypoint.new(0,0),NumberSequenceKeypoint.new(.23,if id=="Forest" then .94 else .56),NumberSequenceKeypoint.new(1,0)})
	e.Parent=source
	for _,s in {-1,1} do
		if id=="Forest" then
			local knots={V(8*s,-9.4,-2),V(10*s,-5,-1),V(10.4*s,.4,0),V(8.8*s,6,-.7),V(5*s,9,-1.25),V(0,10,-1)}
			for j=2,#knots do line(knots[j-1],knots[j],2.3,stone,M.Wood) end
			for i=1,3 do
				line(V(10*s,-4,-1),V((7.8+i)*s,-10,-i*.96),.9,stone,M.Wood)
				line(V(9*s,4,0),V((10+i)*s,8+i*.6,0),.8,stone,M.Wood)
			end
			for i=0,7 do
				local x,y=(12.1-i*1.54)*s,8.2+math.sin(i*.36)*2.35
				piece("Crown",C(x,y,.1),V(4.3,3.7,4.7),if i%2==0 then trim else rgb(81,157,66),M.Grass,true)
				piece("Leaf",C(x,y+1.3,-1.8)*A(0,0,s*(i*.09-.95)),V(1.8,3.8,.7),if i%2==1 then rgb(166,216,67) else trim,M.Grass,true)
				if i<3 then
					local len=4.7-i*.81
					piece("Ivy",C(x,y-len/2,-2.1),V(.22,len,.24),trim,M.Grass)
					piece("Bud",C(x,y-len,-2.1),V(.56,.9,.56),light,M.Neon,true)
				end
			end
		elseif id=="Desert" then
			local x=10.5*s
			piece("Pylon",C(x,-1,0),V(3.1,18.6,4),trim,M.Sandstone)
			for i=0,3 do
				piece("Cap",C(x,8.5+i*.72,0),V(3.5-i*.85,.8,4.3-i*.95),gold,M.Metal)
			end
			for _,y in {-8,-6,5,7} do piece("Gilding",C(x,y,0),V(3.4,.48,4.28),gold,M.Metal) end
			piece("Turquoise",C(x,-.5,-2.05),V(1.9,10,.2),rgb(17,108,128),M.Marble)
			for i=-1,1 do piece("Glyph",C(x,-.5+3*i,-2.2)*A(0,0,pi/4),V(1.1,1.1,.2),light,M.Neon) end
			for i=1,5 do
				piece("Wing",C(s*(1.6+i*1.25),9.4+i*.3,-1)*A(0,0,-s*.42),V(1.24,3.9-i*.35,.8),if i%2==0 then gold else trim,M.Metal)
			end
		elseif id=="Volcano" then
			for i=0,4 do
				local a=s*(.18+i*.44)
				local c=A(0,0,a)*C(0,9,0)
				local len=if i==1 then 9 else 4+i%2
				piece("Basalt",c*C(0,len*.32,0)*A(0,pi/4,.08*s),V(2.8,len,2.8),stone,M.Basalt)
				piece("Tip",c*C(0,len*.78,0)*A(0,0,pi/4),V(2.2,2.2,2.3),trim,M.Slate)
				piece("Fissure",c*C(0,len*.36,-2.03),V(.24,len*.73,.16),light,M.Neon)
			end
			for i=1,3 do
				local c=C(s*(7.2+i*1.25),-7,-1.7)*A(0,0,-s*.22)
				piece("Obsidian",c,V(2,4+i,2),stone,M.Basalt)
				piece("Magma",c*C(0,1,-1.04),V(.32,3,.2),light,M.Neon)
			end
		else
			for i=0,4 do
				local c=C((9.3+i*.88)*s,3.7-i*1.7,0)*A(0,0,-s*.62)
				piece("Feather",c,V(1.5,8-i*.85,2),if i%2==0 then gold else trim,M.Metal)
				piece("Filigree",c*C(0,0,-1.05),V(.28,6-i*.8,.15),cream,M.Neon)
			end
			for i=0,4 do
				local c=A(0,0,s*(.31+i*.56))*C(0,9.15,-1.88)
				piece("Index",c,V(.38,1.45,.25),gold,M.Metal)
			end
		end
	end
	if id=="Forest" then
		for i=-1,1 do
			piece("Sprout",C(-i*1.3,11.7,-2.35)*A(0,0,i*.75),V(1.65,4,.65),light,M.Neon,true)
		end
	elseif id=="Desert" then
		disk("Sun",0,10,-2.5,2.55,.6,gold,M.Metal)
		disk("Sunlight",0,10,-2.9,2,.24,light,M.Neon)
		for i=-3,3 do piece("Ray",C(0,10,-2.5)*A(0,0,i*.44)*C(0,3.13,0),V(.48,1.4,.4),gold,M.Metal) end
	elseif id=="Hub" then
		disk("Compass",0,10,-2.45,3.2,.6,gold,M.Metal)
		disk("Enamel",0,10,-2.82,2.87,.24,stone,M.Marble)
		for i=0,7 do
			local c=C(0,10,-3.1)*A(0,0,i*pi/4)
			piece("Star",c*C(0,1.42,0),V(.56,if i%2==0 then 4.1 else 1.6,.28),if i%2==0 then light else cream,M.Neon)
		end
	end
	if id=="Volcano" then
		for _,s in {-1,1} do
			local vent=piece("Vent",A(0,0,s*.62)*C(0,16.4,0),V(1.6,.5,1.6),light)
			vent.Transparency,vent.CastShadow=1,false
			local sparks=e:Clone()
			sparks.Rate=5
			sparks.Lifetime=NumberRange.new(.48,1.25)
			sparks.Color=ColorSequence.new(cream,light)
			sparks.Acceleration=V(-s*2,-2,0)
			sparks.Parent=vent
		end
	end
	local old=m:FindFirstChild(art.Name)
	if old then old:Destroy() end
	art.Parent=m
end
local w=workspace.World
for _,m in {w.Hub.Portals.Portal_Forest,w.Hub.Portals.Portal_Desert,w.Hub.Portals.Portal_Volcano,w.Camp.Portals.Portal_Hub} do
	dress(m)
end
return "OK"
