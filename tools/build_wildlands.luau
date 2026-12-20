-- Edit, depois de build_forest. A expansão não depende de scripts em tempo de execução.
assert(not game:GetService("RunService"):IsRunning())
local w = workspace.World
local f = w.Biomes.Forest
local T = workspace.Terrain
local V, CF, A, M = Vector3.new,CFrame.new,CFrame.Angles,Enum.Material
local pi, sin, cos, abs, noise = math.pi,math.sin,math.cos,math.abs,math.noise
local zones = require(game.ReplicatedStorage.Shared.Config.ForestZones:Clone())
local lake=zones.LakeX
local archive = game.ServerStorage.Archive
local function folder(parent,name)
	local o=Instance.new("Folder")
	o.Name=name
	o.Parent=parent
	return o
end
local function fade(a,b,x)
	local t=math.clamp((x-a)/(b-a),0,1)
	return t*t*(3-2*t)
end
local function polar(x,z)
	local r=math.sqrt(x*x+(z-144)^2)
	local a=math.atan2(z-144,x)
	local loop=zones.loopRadius(a)
	local bend=a+.077*sin((r-200)/76)
	local spoke=abs(math.sin(bend*4))*r/4
	if z>144 and abs(x)<r*.36 then spoke=math.huge end
	if z>335 and z<zones.Arena.Z then spoke=math.min(spoke,abs(x)) end
	local road=math.min(abs(r-loop),if r<loop or (z>335 and z<zones.Arena.Z and abs(x)<65) then spoke else math.huge)
	return r,a,road
end
local function profile(x,z,r,a,d)
	local id=zones.sector(x,z)
	local n=noise(x/115,z/115,.4)
	local rough=noise(x/42,z/42,.6)
	local detail=noise(x/16,z/16,.2)
	local dist=d+rough*5
	local shoulder=fade(11,68,dist)
	local y=14+n*14+shoulder*(15+32*n+rough*10)
	local mat=if rough>0 then M.Grass else M.LeafyGrass
	local water=nil
	-- As elevações de cada vale se misturam pelas bordas.
	local blend=1-fade(.55,1,abs(sin(4*(a+.15*noise(x/164,z/164,1.7)))))
	local target=y
	if id=="Peaks" then
		target=35+n*16+shoulder*(43+64*n+rough*20)
		mat=if rough>.19 then M.Rock elseif rough>0 then M.LeafyGrass else M.Grass
	elseif id=="Gorge" then
		target=10+6*n+fade(16,68,dist+18*rough)*(47+30*n+13*rough)
		mat=if target>30 then M.Rock elseif rough>0 then M.LeafyGrass else M.Grass
	elseif id=="Fen" then
		target=9+shoulder*(n*20+rough*6-5)
		mat=if target<9 then M.Mud else M.LeafyGrass
		water=6
	elseif id=="Bloom" then
		target=16+20*n+shoulder*(5+rough*4)
		mat=if rough>.22 then M.LeafyGrass else M.Grass
	elseif id=="Hollow" then
		mat=if rough>0 then M.Slate else M.Ground
		target=10+shoulder*(14+32*n+rough*8)
	elseif id=="Caps" then
		mat=if rough>.1 then M.Mud else M.LeafyGrass
	elseif id=="Ruins" then
		mat=if rough>.24 then M.Limestone else M.LeafyGrass
		target=16+shoulder*(20+24*n)
	end
	y+=(target-y)*blend
	if dist<8+detail*3 then mat=if id=="Ruins" then M.Cobblestone elseif id=="Peaks" then M.LeafyGrass else M.Ground end
	y*=fade(280,391,r)
	if r<300 then mat=if dist<9 then M.Ground else M.Grass end
	if id=="Fen" and r<392 then water=nil end
	-- Lago, praia, cabeceira e degrau da queda.
	local pool=math.sqrt(((x-lake)*1.3)^2+(z-144)^2)+rough*8
	if pool<132 then
		water=10
		y+=(3+10*fade(68,85,pool)-y)*(1-fade(81,132,pool))
		if pool<83 then mat=M.Sand end
	end
	if x>(lake+41) and abs(z-144)<110 then
		local lip=fade((lake+41),(lake+59),x+rough*4)*(1-fade(56,110,abs(z-144)))
		y+=(67+rough*6-y)*lip
		if lip>.1 then mat=M.Rock end
	end
	if r>653 then
		local ridge=fade(653,728,r+18*n)
		y+=(125+36*n+rough*22-y)*ridge
		if ridge>.28 then mat=M.Rock end
	end
	local dz=z-zones.Arena.Z
	local court=math.sqrt(x*x+dz*dz)
	if court<128 then
		y=(y+2)*fade(68,128,court)-2
		if court<53 then mat=if court<42 then M.Slate else M.Rock
		elseif dist<9 then mat=M.Ground else mat=M.LeafyGrass end
	end
	if r>738 then y*=1-fade(738,767,r) end
	return math.max(if court<128 then -2 else 0,y),mat,water
end

local function sculpt()
	local backup=archive:FindFirstChild("BeforeWildlands")
	local cells=Region3int16.new(Vector3int16.new(-256,-4,-220),Vector3int16.new(255,47,291))
	if not backup then
		local snapshot=T:CopyRegion(cells)
		backup=folder(archive,"BeforeWildlands")
		snapshot.Name="Terrain"
		snapshot.Parent=backup
		backup:SetAttribute("Corner",V(-256,-4,-220))
	end
	assert(backup:FindFirstChild("Terrain"))
	local previous=w:FindFirstChild("Wildlands")
	local extent=if previous then previous:GetAttribute("Radius") or 1024 else zones.MapRadius
	extent=math.max(extent,zones.MapRadius)
	for u=-extent,extent-128,128 do
		for v=144-extent,144+extent-128,128 do
			local region=Region3.new(V(u,-16,v),V(u+128,192,v+128))
			local mats,fill=T:ReadVoxels(region,4)
			local changed=false
			for i=1,32 do
				for k=1,32 do
					local x,z=u+i*4-2,v+k*4-2
					local r,a,d=polar(x,z)
					if r>211 and r<extent then
						changed=true
						local y,mat,water=profile(x,z,r,a,d)
						if r>=zones.MapRadius then y,water=-32,nil end
						for j=1,52 do
							local bottom=(j-1)*4-16
							local amount=math.clamp((y-bottom-2*(1-fade(290,360,r)))/4,0,1)
							local material=mat
							if amount==0 then
								if water and bottom<water then
									material=M.Water
									amount=math.clamp((water-bottom)/4,0,1)
								else material=M.Air end
							end
							mats[i][j][k],fill[i][j][k]=material,amount
						end
					end
				end
			end
			if changed then T:WriteVoxels(region,4,mats,fill) end
		end
		task.wait()
	end
	task.wait(1)
end
local ray=RaycastParams.new()
ray.FilterType=Enum.RaycastFilterType.Include
ray.FilterDescendantsInstances={T}
local function ground(x,z)
	local hit=workspace:Raycast(V(x,240,z),V(0,-300,0),ray)
	assert(hit,"Fora do terreno")
	return hit.Position.Y,hit.Material,hit.Normal.Y
end
local rng=Random.new(201226)
local function rand(a,b) return rng:NextNumber(a,b) end
local rgb=Color3.fromRGB
local ball=Enum.PartType.Ball
local art=game.ServerStorage.ArtLibrary
local root=Instance.new("Folder")
root.Name="Wildlands"
for _,id in zones.Outer do folder(root,id) end
folder(root,"Roots")
local function part(dst,name,c,size,mat,color,solid,shape)
	local p=Instance.new("Part")
	p.Name,p.Anchored=name,true
	p.Size,p.CFrame=size,c
	if shape==ball then
		local rounded=Instance.new("SpecialMesh")
		rounded.MeshType=Enum.MeshType.Sphere
		rounded.Parent=p
	elseif shape then p.Shape=shape end
	p.CanCollide,p.CanTouch,p.CanQuery=solid==true,false,solid==true
	p.Material,p.Color=mat,color
	p.Parent=dst
	return p
end
local function beam(dst,name,a,b,w,mat,color,solid)
	return part(dst,name,CFrame.lookAt((a+b)/2,b),V(w,w,(b-a).Magnitude+.2),mat,color,solid)
end
local function mesh(dst,key,x,z,h,tint)
	local y=ground(x,z)
	local m=assert(art:FindFirstChild(key,true),key):Clone()
	m:ScaleTo(m:GetScale()*h/m:GetExtentsSize().Y)
	m:PivotTo(CF(x,y,z)*A(0,rand(0,6.28),0))
	local c,size=m:GetBoundingBox()
	m:PivotTo(m:GetPivot()+V(x-c.X,y+size.Y/2-c.Y,z-c.Z))
	local trunk
	for _,p in m:GetDescendants() do
		if p:IsA("MeshPart") then
			p.Anchored,p.CanCollide,p.CanTouch,p.CanQuery=true,false,false,false
			if p.Name=="Trunk" then trunk=p end
			if tint and (p.Name:find("Foliage") or p.Name=="Rock" or key=="Crystal") then
				p.TextureID=""
				p.Color=tint:Lerp(rgb(44,40,64),rand(0,.19))
			end
			p.CastShadow=h>5
			p.Parent=m
		end
	end
	local pack=m:FindFirstChild("world")
	if pack then pack:Destroy() end
	if trunk then
		m:PivotTo(m:GetPivot()+V(x-trunk.Position.X,0,z-trunk.Position.Z))
		local w=h*.095
		part(m,"TrunkHit",CF(trunk.Position.X,y+h*.23,trunk.Position.Z),V(w,h*.46,w),M.Wood,rgb(95,60,39),true).Transparency=1
	end
	m:SetAttribute("SeatY",y)
	m:SetAttribute("Foot",V(x,y,z))
	m.Parent=dst
	return m
end
local function sparks(dst,x,y,z,col,r)
	local p=part(dst,"Drift",CF(x,y,z),V(r,3,r),M.SmoothPlastic,col,false)
	p.Transparency=1
	local e=Instance.new("ParticleEmitter")
	e.Texture="rbxassetid://17087151546"
	e.Color=ColorSequence.new(col)
	e.LightEmission=.9
	e.Rate=5
	e.Speed=NumberRange.new(.3,1.5)
	e.Lifetime=NumberRange.new(3,5)
	e.SpreadAngle=Vector2.new(75,75)
	e.Size=NumberSequence.new({NumberSequenceKeypoint.new(0,0),NumberSequenceKeypoint.new(.5,.56),NumberSequenceKeypoint.new(1,0)})
	e.Parent=p
	return e
end
local function mushroom(dst,x,z,h)
	local y=ground(x,z)
	local c=CF(x,y,z)*A(0,rand(0,6.28),0)
	local col=if rand(0,1)<.5 then rgb(201,64,102) else rgb(144,78,196)
	part(dst,"Stem",c*CF(0,h*.36,0)*A(0,0,pi/2),V(.72,.18,.18)*h,M.SmoothPlastic,rgb(240,200,161),h>9,Enum.PartType.Cylinder)
	part(dst,"Gills",c*CF(0,h*.71,0),V(.93,.14,.93)*h,M.Neon,rgb(255,177,109),false,ball)
	part(dst,"Cap",c*CF(0,h*.8,0),V(1,.36,1)*h,M.SmoothPlastic,col,true,ball)
	for i=1,5 do
		part(dst,"Spot",c*A(0,i*1.257,0)*CF(0,.93*h,.31*h)*A(-.26,0,0),V(.14,.05,.12)*h,M.SmoothPlastic,rgb(255,226,182),false,ball)
	end
end
local function ruins(dst,x,z,angle,height)
	local c=CF(x,0,z)*A(0,angle,0)
	local rock,ivy=rgb(143,153,130),rgb(61,115,61)
	local top=math.max(ground(x,z)+height,ground(x+13*cos(angle),z-13*sin(angle))+12,ground(x-13*cos(angle),z+13*sin(angle))+12)
	for _,s in {-1,1} do
		local foot=(c*CF(13*s,0,0)).Position
		local y=ground(foot.X,foot.Z)
		local h=math.max(4,top-y)
		part(dst,"Pillar",c*CF(13*s,y+h/2,0),V(5,h,5),M.Limestone,rock,true)
		for _,v in {y+1,top-1} do
			part(dst,"Cornice",c*CF(13*s,v,0),V(7,2,7),M.Slate,rock,true)
		end
		beam(dst,"Corbel",(c*CF(s*12,top-8,0)).Position,(c*CF(s*5,top,0)).Position,3.6,M.Rock,rock,true)
	end
	part(dst,"Lintel",c*CF(0,top+2,0),V(35,4,6),M.Limestone,rock,true)
	part(dst,"Moss",c*CF(0,top+4,0),V(34,1,6.2),M.Grass,ivy,false)
	for i=1,8 do
		local len=rand(2,11)
		part(dst,"Ivy",c*CF(rand(-16,16),top+4-len/2,3.1),V(rand(.3,1.3),len,.5),M.Grass,ivy,false)
	end
end
local function falls()
	local dst=root.Falls
	for i=-5,5 do
		local z=144+i*4
		local y=ground((lake+63),z)
		local col=if i%3==0 then rgb(191,246,255) else rgb(93,202,235)
		local a,b=V((lake+63),y+.6,z),V((lake+39)+rand(-3,2),10,z)
		local lip=V((lake+47),y-1,z)
		beam(dst,"Rapids",a,lip,4.6,M.Glass,col,false).Transparency=.14
		beam(dst,"Cascade",lip,b,4.6,M.SmoothPlastic,col,false).Transparency=.19
		part(dst,"Foam",CF(b),V(rand(13,23),rand(4,8),10),M.SmoothPlastic,rgb(210,249,255),false,ball)
	end
	sparks(dst,(lake+37),13,144,rgb(184,247,255),40)
	for _,s in {-1,1} do
		for i=1,4 do mesh(dst,"RF_Cliff_End_01",(lake+59)+i*4,144+s*(26+i*9),rand(16,32)) end
	end
end
local function fog(dst,x,y,z)
	local p=part(dst,"Mist",CF(x,y+4,z),V(65,4,65),M.SmoothPlastic,rgb(255,255,255),false)
	p.Transparency=1
	local e=Instance.new("ParticleEmitter")
	e.Texture="rbxasset://textures/particles/smoke_main.dds"
	e.Color=ColorSequence.new(rgb(204,229,222))
	e.Speed=NumberRange.new(2,4)
	e.EmissionDirection=Enum.NormalId.Right
	e.Size=NumberSequence.new(34,54)
	e.Lifetime=NumberRange.new(6,10)
	e.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,1),NumberSequenceKeypoint.new(.4,.8),NumberSequenceKeypoint.new(1,1)})
	e.Rate=1.6
	e.Parent=p
end
local function plant(id,x,z,d,y,wet)
	local dst=root[id]
	local roll=rand(0,1)
	local pine,birch,oak,dead="RF_Tree_Pine_01","RF_Tree_Birch_01","RF_Tree_Broadleaf_01","RF_Tree_Dead_01"
	if wet then
		if id=="Fen" then
			if roll<.32 then mesh(dst,dead,x,z,rand(19,37))
			else
				for j=1,4 do mesh(dst,"RF_Plant_Cattails_01",x+rand(-4,4),z+rand(-4,4),rand(4,8)) end
			end
			if roll<.36 then sparks(dst,x,y+2,z,rgb(213,255,81),38) end
		end
		return
	end
	if id=="Caps" and roll<.46 then
		mushroom(dst,x,z,math.min(d*1.3,rand(16,44)))
		for i=1,2 do mushroom(dst,x+rand(-12,12),z+rand(-12,12),rand(4,10)) end
		if roll<.1 then sparks(dst,x,y+6,z,rgb(255,164,224),34) end
	elseif id=="Peaks" then
		mesh(dst,pine,x,z,rand(41,84),rgb(43,107,87))
		if roll<.18 then fog(dst,x,y,z) end
		if roll>.69 then mesh(dst,"RF_Rock_Boulder_03",x+9,z+6,rand(5,16)) end
	elseif id=="Bloom" then
		mesh(dst,if roll<.26 then birch else oak,x,z,rand(23,46),if roll<.22 then rgb(150,193,81) elseif roll<.55 then rgb(250,153,178) else rgb(255,202,214))
		if roll<.34 then
			local p=sparks(dst,x,y+18,z,rgb(255,170,195),30)
			p.EmissionDirection=Enum.NormalId.Bottom
			p.Speed=NumberRange.new(2,4)
			p.LightEmission=.25
			p.RotSpeed=NumberRange.new(-90,90)
		end
		for j=1,3 do mesh(dst,"RF_Bush_Flowering_02",x+rand(-11,11),z+rand(-11,11),rand(2,5)) end
	elseif id=="Gorge" then
		local h=rand(69,107)
		local tree=mesh(dst,pine,x,z,h,rgb(44,112,68))
		local trunk=tree:FindFirstChild("Trunk")
		if trunk then trunk.TextureID="" trunk.Color=rgb(146,65,41) end
		if roll<.28 then mesh(dst,"RF_Log_Broken_02",x+10,z+9,rand(3,6)) end
	elseif id=="Hollow" then
		local h=rand(45,72)
		local tree=mesh(dst,if roll<.33 then dead else oak,x,z,h,rgb(38,68,69))
		local bark=rgb(60,49,54)
		if roll>.33 then
			for j=1,4 do
				local c=CF(x,y,z)*A(0,j*1.57+x,0)
				local v=(c*CF(0,0,h*.24)).Position
				local len=rand(.32,.59)*h
				part(tree,"Liana",CF(v.X,y+h*.78-len/2,v.Z),V(.53,len,.53),M.Grass,rgb(45,80,50),false)
				local p=(c*CF(0,0,h*.2)).Position
				beam(tree,"Root",V(x,y+h*.085,z),V(p.X,ground(p.X,p.Z)-.4,p.Z),h*.046,M.Wood,bark,false)
			end
		elseif roll<.12 then fog(dst,x,y,z) end
	elseif id=="Fen" then
		mesh(dst,if roll<.5 then dead else oak,x,z,rand(29,44),rgb(89,124,54))
		sparks(dst,x,y+2,z,rgb(218,255,104),35)
	else
		mesh(dst,if roll>.72 then birch else oak,x,z,rand(29,57))
		if roll<.35 then mesh(dst,"RF_Rock_Boulder_03",x+7,z+9,rand(6,16)) end
	end
end
-- Raízes expostas saem de troncos antigos e formam arcos na aproximação.
local function grove()
	local dst=root.Roots
	local bark=rgb(89,49,31)
	local function rootSpan(a,b,r)
		local p=part(dst,"Bark",CF((a+b)/2,b)*A(0,pi/2,0),V((b-a).Magnitude+r*.45,r,r),M.Wood,bark,false,Enum.PartType.Cylinder)
		part(dst,"Knot",CF(a),V(r,r,r),M.Wood,bark,false,ball)
	end
	local function base(x,z)
		return V(x,ground(x,z),z)
	end
	local cz=zones.Arena.Z
	for _,side in {-1,1} do
		for i=1,11 do
			local angle=(i-1)*.26+.23
			local radius=rand(76,104)
			local x,z=side*math.sin(angle)*radius,cz-math.cos(angle)*radius
			local foot=base(x,z)
			local height=rand(52,86)
			local tree=mesh(dst,"RF_Tree_Broadleaf_01",x,z,height,rgb(86,137,52))
			local trunk=tree:FindFirstChild("Trunk")
			if trunk then trunk.TextureID="" trunk.Color=bark end
			for j=1,3 do
				local theta=angle+j*2.094
				local tip=base(x+18*cos(theta),z+18*sin(theta))
				local knee=foot:Lerp(tip,.53)+V(0,rand(2,9),0)
				rootSpan(foot+V(0,12,0),knee,5)
				rootSpan(knee,tip,3.7)
			end
			local pt=base(x*.87,cz+(z-cz)*.87)
			mesh(dst,"RF_Plant_BroadLeaf_02",pt.X,pt.Z,rand(6,11))
			sparks(dst,pt.X,pt.Y+3,pt.Z,rgb(225,248,108),17)
		end
		for i=1,3 do
			local z=cz-132+19*i
			local a=base(side*(19+i),z)
			local b=a+V(-side*5,15,-3)
			local high=V(0,ground(0,z)+21+i*2,z)
			rootSpan(a,b,6)
			rootSpan(b,high,4.6)
			for k=1,4 do
				local point=b:Lerp(high,k/5)
				local endPos=point-V(0,rand(4,9),0)
				beam(dst,"Tendril",point,endPos,.25,M.Grass,rgb(80,135,55),false)
				part(dst,"Sap",CF(endPos),V(.54,1.1,.54),M.Neon,rgb(208,255,107),false,ball)
			end
		end
	end
end
local function dress()
	falls()
	for i=0,4 do
		local z=471+i*23
		ruins(root.Ruins,4*sin(i),z,rand(-.17,.17),rand(26,33))
	end
	for i=1,4 do
		local x,z=(if i%2==0 then 1 else -1)*rand(63,105),rand(502,583)
		ruins(root.Ruins,x,z,rand(-1,1),rand(17,27))
	end
	for u=-672,672,32 do
		for v=-672,672,32 do
			local x,z=u+rand(-13,13),144+v+rand(-13,13)
			local r,a,d=polar(x,z)
			if zones.inRoots(x,z) or r<280 or r>694 or d<15 or (abs(x)<45 and z>448 and z<590) then continue end
			local y,mat,normal=ground(x,z)
			if normal<.71 or ((x-(lake+4))^2+(z-144)^2<90^2) then continue end
			local id=zones.sector(x,z)
			if rand(0,1)<.12 then continue end
			if r<345 and rand(0,1)<.55 then id=if x>0 then "Falls" else "Ruins" end
			plant(id,x,z,d,y,mat==M.Water)
		end
		if u%128==0 then task.wait() end
	end
	for i=1,2430 do
		local x,z=rand(-660,660),rand(-516,804)
		local r,a,d=polar(x,z)
		if zones.inRoots(x,z) or r<255 or r>666 or d<9 then continue end
		local y,mat,normal=ground(x,z)
		if mat==M.Water or normal<.78 then continue end
		local dst=root[zones.sector(x,z)]
		local roll=rand(0,1)
		if dst==root.Hollow and roll<.4 then mesh(dst,"RF_Plant_BroadLeaf_02",x,z,rand(4,8),rgb(52,109,80))
		elseif roll<.15 then mesh(dst,"RF_Rock_Boulder_03",x,z,rand(3,11))
		elseif roll<.28 then mesh(dst,"RF_Stump_01",x,z,rand(2,5))
		else mesh(dst,if roll>.64 then "RF_Grass_LargePatch_01" else "RF_Plant_BroadLeaf_01",x,z,rand(1.6,4.5)) end
	end
end
local function shoreline()
	local dst=folder(root.Falls,"Banks")
	rng=Random.new(829)
	for _,side in {-1,1} do
		for i=1,11 do
			local z=144+side*(30+i*4.2)
			local x=(lake+35)+math.sin(i*.62)*6
			mesh(dst,"RF_Rock_Boulder_03",x,z,rand(7,18))
			mesh(dst,"RF_Plant_BroadLeaf_02",x-5,z,rand(5,9))
			if i%3==0 then
				mesh(dst,"RF_Tree_Broadleaf_01",x+3,z,rand(27,45))
			end
		end
		for i=0,15 do
			if (i+side)%6<3 or i==15 then continue end
			local a=.52+i*.157+rand(-.055,.055)
			local x,z=lake+rand(47,55)*math.cos(a),144+side*rand(64,76)*math.sin(a)
			local y,mat=ground(x,z)
			if mat==M.Water then
				for j=1,3 do mesh(dst,"RF_Plant_Cattails_01",x+j,z+side*rand(-2,2),rand(3,6)) end
			else mesh(dst,"RF_Bush_Flowering_01",x,z,rand(3,6)) end
		end
		for i=1,5 do
			local x,z=rand((lake+59),(lake+64)),144+side*rand(26,58)
			mesh(dst,"RF_Bush_Flowering_01",x,z,rand(7,13))
		end
	end
	fog(dst,(lake+35),10,144)
end
local function finish()
	for _,p in f.Decor.Trails:GetChildren() do
		if p.Name=="TrailSign" or p.Name=="Band" or p.Name=="Inlay" then p:Destroy() end
	end
	for _,m in f:GetDescendants() do
		local seat=m:GetAttribute("SeatY")
		if seat then
			local c=m:GetPivot()
			if polar(c.X,c.Z)>204 then
				local y=ground(c.X,c.Z)
				m:PivotTo(c+V(0,y-seat,0))
				m:SetAttribute("SeatY",y)
			end
		end
	end
	for _,p in f.SpawnPoints:GetChildren() do
		local x,z=p.Position.X,p.Position.Z
		if polar(x,z)>204 then p.Position=V(x,ground(x,z)+.5,z) end
		assert(zones.habitat(p.Position)==p:GetAttribute("Subbiome"),p.Name)
	end
	local old=w:FindFirstChild("Wildlands")
	if old then assert(old:GetAttribute("Generated")) old:Destroy() end
	root:SetAttribute("Generated",true)
	root:SetAttribute("Radius",zones.MapRadius)
	root.Parent=w
	return #root:GetDescendants()
end
sculpt()
dress()
shoreline()
grove()
return finish()
