--!strict
-- Cada posto fortalece o Domador. O servidor calcula os bônus a partir dos pontos gastos.
export type Node = {
	Id: string,
	Branch: string,
	Tier: number,
	Col: number, -- posição na fileira (1..3; 2 = centro)
	Max: number, -- postos
	Stat: string,
	Per: number, -- por posto
	Icon: string,
}

local Talents = {}

Talents.TierPoints = { 0, 2, 5 } -- pontos gastos no ramo para abrir cada fileira

Talents.Branches = {
	{ Id = "Tamer", Color = Color3.fromRGB(92, 240, 190), Icon = "Shield" },
	{ Id = "Trail", Color = Color3.fromRGB(255, 192, 92), Icon = "BranchTamer" },
	{ Id = "Arcane", Color = Color3.fromRGB(189, 157, 255), Icon = "BranchArcane" },
}

Talents.Stats = {
	TamerHp = "Pct",
	TamerRegen = "Pct",
	BloomHeal = "Pct",
	LowGuard = "Reduction",
	TamerGuard = "Reduction",
	Sprint = "Pct",
	Gold = "Pct",
	TamerXp = "Pct",
	DodgeRange = "Pct",
	DodgeRecovery = "Reduction",
	SparkDamage = "Pct",
	CometDamage = "Pct",
	SparkCharged = "Pct",
	TorrentDamage = "Pct",
	FinishHits = "Flat", -- antigo Golpe de Graça (sem uso desde a execução pela tecla F)
	EssenceHeal = "Pct", -- Eco Vital: a essência absorvida cura o time (fração da vida máxima)
} :: { [string]: string }

Talents.Nodes = {
	{ Id = "Vigor", Branch = "Tamer", Tier = 1, Col = 1, Max = 3, Stat = "TamerHp", Per = 0.1, Icon = "Vigor" },
	{ Id = "Breath", Branch = "Tamer", Tier = 1, Col = 3, Max = 2, Stat = "TamerRegen", Per = 0.25, Icon = "Breath" },
	{ Id = "Remedy", Branch = "Tamer", Tier = 2, Col = 1, Max = 3, Stat = "BloomHeal", Per = 0.15, Icon = "Heart" },
	{ Id = "Resolve", Branch = "Tamer", Tier = 2, Col = 3, Max = 2, Stat = "LowGuard", Per = 0.1, Icon = "Shield" },
	{ Id = "Stone", Branch = "Tamer", Tier = 3, Col = 2, Max = 2, Stat = "TamerGuard", Per = 0.08, Icon = "Stone" },
	{ Id = "Stride", Branch = "Trail", Tier = 1, Col = 1, Max = 3, Stat = "Sprint", Per = 0.05, Icon = "Sign" },
	{ Id = "Pockets", Branch = "Trail", Tier = 1, Col = 3, Max = 3, Stat = "Gold", Per = 0.05, Icon = "Pockets" },
	{ Id = "Study", Branch = "Trail", Tier = 2, Col = 1, Max = 2, Stat = "TamerXp", Per = 0.1, Icon = "Study" },
	{ Id = "Vault", Branch = "Trail", Tier = 2, Col = 3, Max = 2, Stat = "DodgeRange", Per = 0.1, Icon = "Dodge" },
	{ Id = "Tempo", Branch = "Trail", Tier = 3, Col = 2, Max = 2, Stat = "DodgeRecovery", Per = 0.1, Icon = "Hourglass" },
	{ Id = "Sharp", Branch = "Arcane", Tier = 1, Col = 1, Max = 3, Stat = "SparkDamage", Per = 0.12, Icon = "Sharp" },
	{ Id = "Ember", Branch = "Arcane", Tier = 1, Col = 3, Max = 3, Stat = "CometDamage", Per = 0.08, Icon = "Power" },
	{ Id = "Overload", Branch = "Arcane", Tier = 2, Col = 1, Max = 2, Stat = "SparkCharged", Per = 0.15, Icon = "Overload" },
	{ Id = "Tide", Branch = "Arcane", Tier = 2, Col = 3, Max = 3, Stat = "TorrentDamage", Per = 0.08, Icon = "Spell" },
	{ Id = "Mercy", Branch = "Arcane", Tier = 3, Col = 2, Max = 1, Stat = "EssenceHeal", Per = 0.1, Icon = "Mercy" },
} :: { Node }

Talents.ById = {} :: { [string]: Node }
for _, node in Talents.Nodes do
	Talents.ById[node.Id] = node
end

Talents.BranchById = {} :: { [string]: any }
for i, branch in Talents.Branches do
	branch.Order = i
	Talents.BranchById[branch.Id] = branch
end

-- Pontos gastos (no total ou num ramo).
function Talents.spent(ranks: { [string]: number }?, branch: string?): number
	local n = 0
	for id, rank in ranks or {} do
		local node = Talents.ById[id]
		if node and (branch == nil or node.Branch == branch) then
			n += rank
		end
	end
	return n
end

-- Por que o nó não pode subir agora (nil = pode). Não olha os pontos livres.
function Talents.blocker(ranks: { [string]: number }?, id: string): string?
	local node = Talents.ById[id]
	if not node then
		return "Unknown"
	end
	local rank = (ranks and ranks[id]) or 0
	if rank >= node.Max then
		return "Maxed"
	end
	if Talents.spent(ranks, node.Branch) < (Talents.TierPoints[node.Tier] or 0) then
		return "Locked"
	end
	return nil
end

-- Soma de um atributo pelas escolhas.
function Talents.bonus(ranks: { [string]: number }?, stat: string): number
	local total = 0
	for id, rank in ranks or {} do
		local node = Talents.ById[id]
		if node and node.Stat == stat then
			total += node.Per * math.min(rank, node.Max)
		end
	end
	return total
end

return Talents
