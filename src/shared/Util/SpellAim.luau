--!strict
-- Mesma geometria para a mira do cliente e a validação independente no servidor.
local spell = require(script.Parent.Parent.Config.Combat).Spell
return function(origin: Vector3, direction: Vector3, center: Vector3, size: Vector3)
	local offset = center - origin
	local depth = offset:Dot(direction)
	local miss = (offset - direction * depth).Magnitude
	local radius = size.Magnitude * 0.35
	local hit = depth > 0 and depth <= spell.Range and miss <= radius + spell.HitPadding
	-- Acertou ou não, e a distância que o projétil percorre (até o alvo ou o alcance máximo).
	return hit, if hit then depth else spell.Range
end
