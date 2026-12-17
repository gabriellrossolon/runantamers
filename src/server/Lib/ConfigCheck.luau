--!strict
-- Valida as configurações na inicialização. Erro aqui = config quebrada; o servidor não sobe.

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)

local ConfigCheck = {}

function ConfigCheck.run(): { string }
	local problems = {}
	local function check(cond: boolean, msg: string)
		if not cond then
			table.insert(problems, msg)
		end
	end

	for _, sp in Config.Species.List do
		check(Config.Rarities[sp.Rarity] ~= nil, `espécie {sp.Id}: raridade {sp.Rarity} inexistente`)
		check(sp.Biome == "Any" or Config.Biomes[sp.Biome] ~= nil, `espécie {sp.Id}: bioma {sp.Biome} inexistente`)
	end
	check(Config.Species.ById.Void ~= nil, "espécie secreta Void ausente")

	for biomeId, biome in Config.Biomes do
		for rarityId, w in biome.RarityWeights do
			check(Config.Rarities[rarityId] ~= nil, `bioma {biomeId}: raridade {rarityId} inexistente`)
			check(w >= 0, `bioma {biomeId}: peso negativo`)
			local has = false
			for _, sp in Config.Species.List do
				if sp.Biome == biomeId and sp.Rarity == rarityId then
					has = true
				end
			end
			check(has, `bioma {biomeId}: nenhuma espécie {rarityId}`)
		end
	end

	for _, sp in Config.Species.List do
		for _, t in { sp.Tastes.Love, sp.Tastes.Like, sp.Tastes.Dislike } do
			local ok = false
			for _, ft in Config.Food.Types do
				ok = ok or ft.Id == t
			end
			check(ok, `espécie {sp.Id}: gosto {t} não é tipo de comida`)
		end
	end
	for id in Config.Food.Starter do
		check(Config.Food.ById[id] ~= nil, `comida inicial {id} inexistente`)
	end
	check(Config.Variants.MutationById.Normal ~= nil and Config.Variants.SizeById.Normal ~= nil, "variantes Normal ausentes")
	return problems
end

return ConfigCheck
