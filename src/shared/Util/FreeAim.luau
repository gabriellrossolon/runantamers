--!strict
-- Teste geométrico compartilhado. O servidor refaz a busca sem receber alvo do cliente.
local CollectionService = game:GetService("CollectionService")
local spellAim = require(script.Parent.SpellAim)
local spell = require(script.Parent.Parent.Config.Combat).Spell

local castWorld = require(script.Parent.CastWorld)

return function(character: Model, origin: Vector3, dir: Vector3, locked: Model?): (Model?, number, Vector3?)
	local wall = castWorld(character, origin, dir * spell.Range)
	local distance = if wall then wall.Distance else spell.Range
	if locked then
		local size = locked:GetExtentsSize()
		local center = locked:GetPivot().Position + Vector3.yAxis * size.Y * .45
		local hit, depth = spellAim(origin, dir, center, size)
		if hit and depth < distance then return locked, depth, nil end
		return nil, distance, if wall then wall.Normal else nil
	end
	local best: Model? = nil
	for _, m in CollectionService:GetTagged("WildCreature") do
		if not m:IsA("Model") or not m:IsDescendantOf(workspace) or m:GetAttribute("ReservedBy") then continue end
		local base = (m:GetAttribute("Base") :: CFrame?) or m:GetPivot()
		if (base.Position - origin).Magnitude > spell.Range + 12 then continue end
		local size = m:GetExtentsSize()
		local hit, depth = spellAim(origin, dir, base.Position + Vector3.yAxis * size.Y * 0.45, size)
		if hit and depth <= distance then
			best, distance = m, depth
		end
	end
	return best, distance, if wall and not best then wall.Normal else nil
end
