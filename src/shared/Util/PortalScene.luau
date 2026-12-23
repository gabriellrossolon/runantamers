--!strict
local cfg = require(script.Parent.Parent.Config.Portal)
local Scene = {}

-- Só cenário estático. Avatares, criaturas e efeitos locais mudam durante a viagem.
function Scene.scan(position: Vector3): ({ [string]: number }, { Instance })
	local counts: { [string]: number } = {}
	local nearby: { Instance } = {}
	local world = workspace:FindFirstChild("World")
	if not world then return counts, nearby end
	for _, name in { "Camp", "Hub", "Meadow", "Biomes", "Wildlands" } do
		local area = world:FindFirstChild(name)
		if not area then continue end
		for _, part in area:GetDescendants() do
			if not part:IsA("BasePart") or not part.Anchored then continue end
			local distance = (part.Position - position).Magnitude
			if distance <= cfg.CoreRadius then
				counts[name] = (counts[name] or 0) + 1
			end
			if distance <= cfg.AssetRadius then table.insert(nearby, part) end
		end
	end
	return counts, nearby
end

function Scene.complete(expected: { [string]: number }, current: { [string]: number }): boolean
	for name, required in expected do
		if (current[name] or 0) < required then return false end
	end
	return true
end

return Scene
