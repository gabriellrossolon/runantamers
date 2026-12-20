-- Executar em Edit na vila. A mestra usa o mesmo rig e o mesmo prompt dos demais NPCs.
local h=workspace.World.Hub
local existing=h.NPCs:FindFirstChild("Mestra")
local m=h.NPCs.Mercadora:Clone()
local c=CFrame.lookAt(Vector3.new(30,.4,-3012),Vector3.new(0,.4,-2997))
local V,C,A=Vector3.new,CFrame.new,CFrame.Angles
local rgb=Color3.fromRGB
local ink,violet,gold,glow=rgb(46,36,93),rgb(116,74,180),rgb(245,185,74),rgb(154,233,255)
m.Name="Mestra"
m.Humanoid.DisplayName="Lyra"
m:SetAttribute("NpcKind","Mentor")
m:SetAttribute("LocKey","npc.mentor")
local prompt=m.HumanoidRootPart.NpcPrompt
prompt.ActionText="npc.mentor"
prompt:SetAttribute("Kind","Mentor")
prompt:SetAttribute("LocKey","npc.mentor")
local colors=m:FindFirstChildOfClass("BodyColors")
colors.TorsoColor3=violet
colors.LeftLegColor3=ink
colors.RightLegColor3=ink
colors.LeftArmColor3=violet
colors.RightArmColor3=violet
m:PivotTo(c)
m:PivotTo(m:GetPivot()+V(0,.4-m.LeftFoot.Position.Y+m.LeftFoot.Size.Y/2,0))
local function piece(name,cf,size,col,mat,head)
	local p=Instance.new("Part")
	p.Name,p.Size,p.Color,p.Material=name,size,col,mat
	p.Anchored,p.CanTouch,p.CanCollide,p.CanQuery=not head,false,false,false
	p.CFrame=(head and head.CFrame or c)*cf
	p.Parent=m
	if head then
		local weld=Instance.new("WeldConstraint")
		weld.Part0,weld.Part1,weld.Parent=head,p,p
		p.Massless=true
	end
	return p
end
local function circle(name,pos,d,h,col,mat,anchor)
	local p=piece(name,C(pos)*A(0,0,math.pi/2),V(h,d,d),col,mat,anchor)
	p.Shape=Enum.PartType.Cylinder
end
local M=Enum.Material
circle("Brim",V(0,.49,0),2.68,.13,ink,M.Fabric,m.Head)
for i=0,5 do circle("Hat",V(.013*i*i,.64+.18*i,0),1.35-.19*i,.21,if i==0 then gold else ink,M.Fabric,m.Head) end
piece("Jewel",C(0,.72,-.7)*A(0,0,.785),V(.35,.35,.16),glow,M.Neon,m.Head)
piece("Belt",C(0,-.64,0),V(1.96,.22,1.08),gold,M.Metal,m.UpperTorso)
piece("Brooch",C(0,.32,-.56)*A(0,0,.785),V(.49,.49,.14),glow,M.Neon,m.UpperTorso)
for _,side in {-1,1} do
	local x=side*3.8
	circle("Pedestal",V(x,1.1,.4),2,2.2,ink,M.Marble)
	circle("Rim",V(x,2.32,.4),2.3,.24,gold,M.Metal)
	for i=1,3 do
		local b=C(x,2.44+(i-.5)*.34,.4)*A(0,.35*side*i,0)
		piece("Book",b,V(1.52,.34,1.06),if i==2 then violet else ink,M.Fabric)
		piece("Paper",b*C(0,0,-.03),V(1.45,.21,1.05),rgb(255,231,183),M.Wood)
	end
	local p=piece("Crystal",C(x,4.34,.4)*A(.615,0,.785),V(1.03,1.03,1.03),glow,M.Neon)
	local l=Instance.new("PointLight",p)
	l.Range,l.Brightness,l.Color=6,.85,glow
end
local book=C(0,.035,-2.6)
piece("Mat",book,V(6,.06,3.8),gold,M.Fabric)
piece("Velvet",book*C(0,.026,0),V(5.75,.05,3.55),ink,M.Fabric)
for i=0,3 do piece("Sigil",book*C(0,.06,0)*A(0,i*.785,0),V(.14,.04,2.82),glow,M.Neon) end
if existing then assert(existing:GetAttribute("NpcKind")=="Mentor") existing:Destroy() end
m.ModelStreamingMode=Enum.ModelStreamingMode.Atomic
m.Parent=h.NPCs
return {m:HasTag("NPC"),m:GetPivot().Position,m.LeftFoot.Position.Y-m.LeftFoot.Size.Y/2}
