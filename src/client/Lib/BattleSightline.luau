--!strict
-- As copas da floresta têm CanQuery=false. O tronco invisível é estreito
-- demais para detectar as raízes que encobrem o jogador em terceira pessoa.
local Sightline = {}
local faded: { [BasePart]: number } = {}
local nextCheck = 0

local function obstructs(origin: Vector3, target: Vector3, tree: BasePart): boolean
	local line = target - origin
	local flat = line * Vector3.new(1, 0, 1)
	local t = math.clamp((tree.Position - origin):Dot(flat) / math.max(flat:Dot(flat), 0.001), 0, 1)
	local offset = origin + line * t - tree.Position
	local height = offset.Y / tree.Size.Y
	if height < -0.55 or height > 0.5 then return false end
	local radius = math.min(tree.Size.X, tree.Size.Z) * (if height < -0.16 then 0.18 else 0.42)
	return offset.X ^ 2 + offset.Z ^ 2 < radius ^ 2
end

function Sightline.step(now: number, enemy: Model?, fighter: Vector3?)
	if now < nextCheck then return end
	nextCheck = now + (if enemy then .08 else .14)
	local blocked: { [BasePart]: boolean } = {}
	local camera = workspace.CurrentCamera
	local world = workspace:FindFirstChild("World")
	local biomes = world and world:FindFirstChild("Biomes")
	if camera and world then
		local origin = camera.CFrame.Position
		local target = if enemy and enemy.Parent then enemy:GetPivot().Position + Vector3.yAxis * 2 else nil
		local landscapes: { Instance } = {}
		local meadow = world:FindFirstChild("Meadow")
		if meadow then table.insert(landscapes, meadow) end
		if biomes then
			for _, biome in biomes:GetChildren() do
				local landscape = biome:FindFirstChild("Landscape")
				if landscape then table.insert(landscapes, landscape) end
			end
		end
		for _, landscape in landscapes do
			for _, prop in landscape:GetChildren() do
				if not prop.Name:match("^Tree") then continue end
				local anchor = prop:FindFirstChild("TrunkHit") or prop:FindFirstChild("Mesh")
				if not anchor or not anchor:IsA("BasePart") then continue end
				if (anchor.Position-origin).Magnitude > 110 then continue end
				for _, mesh in prop:GetDescendants() do
					if mesh:IsA("BasePart") and mesh.Transparency < 1
						and (obstructs(origin, camera.Focus.Position, mesh)
						or (target and obstructs(origin, target, mesh))
						or (fighter and obstructs(origin, fighter, mesh))) then
						blocked[mesh] = true
						if not faded[mesh] then
							faded[mesh] = mesh.LocalTransparencyModifier
							mesh.LocalTransparencyModifier = math.max(0.92, faded[mesh])
						end
					end
				end
			end
		end
	end
	for mesh, original in faded do
		if not blocked[mesh] then
			if mesh.Parent then mesh.LocalTransparencyModifier = original end
			faded[mesh] = nil
		end
	end
end

return Sightline
