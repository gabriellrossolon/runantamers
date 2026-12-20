--!strict
-- Monta a criatura do mundo: modelo real (ReplicatedStorage/Assets/Creatures/<Species>, Meshy)
-- quando existir; senão o placeholder procedural. Ver CreatureVisual.model.

local CreatureVisual = require(game:GetService("ReplicatedStorage").Shared.CreatureVisual)

local CreatureFactory = {}

function CreatureFactory.build(speciesId: string, variant: string?, sizeId: string, stage: number?): Model
	local model = CreatureVisual.model(speciesId, stage)
	model.Name = speciesId
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	CreatureVisual.applyVariants(model, speciesId, variant, sizeId, true)
	return model
end

return CreatureFactory
