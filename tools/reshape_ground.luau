-- Executar uma vez no Studio em Edit. Mantém lagos, encostas e as referências do jogo.
local terrain=workspace.Terrain
local w=workspace.World
local history=game:GetService("ChangeHistoryService")

assert(not w:GetAttribute("GroundV2"),"Terreno já atualizado")
local token=history:TryBeginRecording("SparkTerrain")
local function paint(cx,cz,half,hub)
	local region=Region3.new(Vector3.new(cx-half,-8,cz-half),Vector3.new(cx+half,8,cz+half))
	local m,o=terrain:ReadVoxels(region,4)
	local count=0
	for i,col in ipairs(m) do
		for k,_ in col[1] do
			local x,z=(i-.5)*4-half,(k-.5)*4-half
			local worldZ=z+cz
			local r=math.sqrt(x*x+z*z)
			local camp=not hub and x*x+worldZ*worldZ<35*35
			local level=hub and r<110 or camp
			local grass=col[2][k]==Enum.Material.Grass or col[2][k]==Enum.Material.Ground or col[2][k]==Enum.Material.LeafyGrass
			if level or (grass and o[i][2][k]>.98 and o[i][3][k]==0 and col[3][k]~=Enum.Material.Water) then
				local mat=Enum.Material.Grass
				if not hub then
					local avenue=if worldZ<70 then 0 else 24*math.sin((worldZ-70)/43)
					local fork=math.abs(x-avenue)-math.sin(math.clamp((worldZ-100)/240,0,1)*math.pi)*125
					if (worldZ>10 and worldZ<320 and math.abs(x-avenue)<7+math.noise(x/25,z/25)*3)
						or (worldZ>100 and worldZ<340 and math.abs(fork)<5) or (camp and x*x+worldZ*worldZ<24*24) then
						mat=Enum.Material.Ground
					elseif math.noise(x/38,z/35)>.19 then mat=Enum.Material.LeafyGrass end
				elseif math.noise(x/28,z/28)>.26 then mat=Enum.Material.LeafyGrass end
				col[1][k]=mat
				o[i][1][k]=1
				col[2][k]=mat
				o[i][2][k]=.5
				if level then
					for y=3,4 do col[y][k]=Enum.Material.Air o[i][y][k]=0 end
				end
				count+=1
			end
		end
	end
	terrain:WriteVoxels(region,4,m,o)
	return count
end
local a=paint(0,-3000,240,true)
local b=paint(0,140,348,false)
w:SetAttribute("GroundV2",true)
if token then history:FinishRecording(token,Enum.FinishRecordingOperation.Commit) end
return {a,b}