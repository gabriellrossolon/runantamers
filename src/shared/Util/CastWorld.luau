--!strict
-- Só o cenário bloqueia disparos. As criaturas têm volumes de acerto próprios.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

return function(character: Model, origin: Vector3, delta: Vector3): RaycastResult?
	local ignore: {Instance} = CollectionService:GetTagged("WildCreature")
	table.insert(ignore, character)
	for _, player in Players:GetPlayers() do
		if player.Character and player.Character ~= character then table.insert(ignore, player.Character) end
	end
	local followers = workspace:FindFirstChild("Followers")
	if followers then table.insert(ignore, followers) end
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	return workspace:Raycast(origin, delta, params)
end
