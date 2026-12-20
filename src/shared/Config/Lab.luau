--!strict
-- Laboratório de Fusão (dono, 20/12/2026; exceção no MVP). GACHA de fusão. Tudo PROVISÓRIO: odds,
-- custos e pool ainda vão ser decididos pelo dono.
--   * Duas cápsulas: Runan A + Runan B (nível ≥ MinLevel). Os dois somem.
--   * Custo: 1 Núcleo Rúnico + essência (Gold) pela raridade do Runan mais raro (Cost).
--   * Resultado SORTEADO: primeiro a raridade (Odds, pela raridade mais alta dos pais), depois a
--     espécie no pool daquela raridade. Mesmo elemento dos pais pesa mais (ElementWeight).
--   * O resultado nasce com nível = média dos pais, 1★, e potencial nunca abaixo do melhor dos pais.
--   * As chances aparecem na tela do laboratório (transparência de gacha).
-- ANTES DO LANÇAMENTO (dono): mais espécies + espécies EXCLUSIVAS de fusão (FusionOnly abaixo; não
-- aparecem na natureza). Por enquanto o pool usa as espécies que já existem.
-- Se um dia o Núcleo for vendido por Robux: exigir PolicyService (ArePaidRandomItemsRestricted) e
-- manter as odds visíveis (get_best_practices "Paid random items").

local Lab = {}

Lab.Tag = "FusionLab" -- console do laboratório (CollectionService), no Hub
Lab.Range = 14
Lab.MinLevel = 15
Lab.Cooldown = 4 -- s entre fusões
Lab.Core = "Core" -- id do material (data.Materials): Núcleo Rúnico
Lab.CoreMax = 99

-- Onde o Núcleo cai: chefe sempre; selvagens Raros ou melhores com chance.
Lab.CoreDrop = { Boss = 1, RareChance = 0.05 }
Lab.RareTiers = { Rare = true, Epic = true, Legendary = true, Secret = true }

Lab.Tiers = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Secret" }

-- Essência pela raridade mais alta dos pais.
Lab.Cost = { Common = 400, Uncommon = 600, Rare = 1500, Epic = 3000, Legendary = 6000, Secret = 9000 }

-- Chances (%) da raridade do resultado, pela raridade mais alta dos pais.
Lab.Odds = {
	Common = { Common = 60, Uncommon = 30, Rare = 9, Epic = 1 },
	Uncommon = { Common = 25, Uncommon = 45, Rare = 25, Epic = 5 },
	Rare = { Uncommon = 30, Rare = 50, Epic = 18, Legendary = 2 },
	Epic = { Rare = 40, Epic = 50, Legendary = 10 },
	Legendary = { Epic = 50, Legendary = 50 },
	Secret = { Epic = 40, Legendary = 50, Secret = 10 },
} :: { [string]: { [string]: number } }

-- Pool: espécies dos biomas liberados + as exclusivas de fusão. Excluídas: chefes.
Lab.Biomes = { Forest = true }
Lab.Exclude = { Runebark = true }
Lab.FusionOnly = {} :: { [string]: boolean } -- [espécie] = true (vindas só do gacha; ainda nenhuma)
Lab.ElementWeight = 2 -- espécie do mesmo elemento de um dos pais pesa ×2

function Lab.highest(a: string, b: string): string
	local ia, ib = table.find(Lab.Tiers, a) or 1, table.find(Lab.Tiers, b) or 1
	return Lab.Tiers[math.max(ia, ib)]
end

-- Espécies sorteáveis de uma raridade (lista de Config.Species passada por quem chama).
function Lab.pool(species: { any }, tier: string): { string }
	local out = {}
	for _, sp in species do
		if sp.Rarity == tier and not Lab.Exclude[sp.Id] and (Lab.Biomes[sp.Biome] or Lab.FusionOnly[sp.Id]) then
			table.insert(out, sp.Id)
		end
	end
	return out
end

-- Odds efetivas: raridade sem espécie no pool passa a chance para a mais próxima abaixo que tenha
-- (senão acima). Assim a tela mostra exatamente o que pode sair.
function Lab.odds(species: { any }, parentTier: string): { [string]: number }
	local raw = Lab.Odds[parentTier] or Lab.Odds.Common
	local out: { [string]: number } = {}
	for i, tier in Lab.Tiers do
		local chance = raw[tier]
		if chance and chance > 0 then
			local target: string? = nil
			for j = i, 1, -1 do
				if #Lab.pool(species, Lab.Tiers[j]) > 0 then
					target = Lab.Tiers[j]
					break
				end
			end
			if not target then
				for j = i + 1, #Lab.Tiers do
					if #Lab.pool(species, Lab.Tiers[j]) > 0 then
						target = Lab.Tiers[j]
						break
					end
				end
			end
			if target then
				out[target] = (out[target] or 0) + chance
			end
		end
	end
	return out
end

return Lab
