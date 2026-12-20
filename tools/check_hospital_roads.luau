-- Em Edit, amostrar o eixo e duas faixas da largura de passagem.
local hub = workspace.World.Hub
local params = RaycastParams.new()
params.RespectCanCollide = true
local samples, blocked = 0, {}
for _,root in {hub.Hospital.VilaDasErvas,hub.Roads.VilaDasErvas} do
	for _,p in root:GetChildren() do
		assert(p.Anchored and not p.CanCollide and not p.CanTouch and not p.CanQuery,p:GetFullName())
		if p.Name ~= "Paving" or p.Transparency==1 then continue end
		for i=0,math.floor(p.Size.Z) do
			for _,offset in {-1.65,0,1.65} do
				local origin=p.CFrame*Vector3.new(offset,6,i-p.Size.Z/2)
				local hit=workspace:Raycast(origin,Vector3.new(0,-10,0),params)
				if not hit or hit.Position.Y>1.3 then
					table.insert(blocked,string.format("%.1f %.1f %s",origin.X,origin.Z,
						if hit then hit.Instance:GetFullName() else "sem piso"))
				end
				samples+=1
			end
		end
	end
end
assert(samples>0)
return {samples=samples,blocked=blocked}
