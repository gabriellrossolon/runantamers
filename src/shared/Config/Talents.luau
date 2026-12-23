--!strict
-- Árvore do Domador. Cada posto fortalece o Domador; o servidor calcula os bônus a partir dos pontos gastos.
-- Revista em 21/12/2026 (dono): "pontos básicos que aumentam o dano de toda magia" + "caminhos de
-- especialidade em elementos, com passivas únicas que combam com as magias daquele elemento".
--   * Aba Domador: Sobrevivência, Exploração e Magia (bônus para todas as magias).
--   * Aba Elementos: um caminho por elemento de magia (Ígneo, Abissal, Silvestre, Arcano). Primeiro a
--     afinidade (mais poder nas magias do elemento); depois duas PASSIVAS, que mudam como as magias
--     daquele elemento funcionam (Kind = "Passive", números em Talents.Passives).
-- Números PROVISÓRIOS.

export type Node = {
	Id: string,
	Branch: string,
	Tier: number,
	Col: number, -- posição na fileira (1..3; 2 = centro)
	Max: number, -- postos
	Stat: string, -- atributo somado (Talents.bonus); nas passivas, o próprio Id
	Per: number, -- por posto
	Icon: string,
	Kind: string?, -- "Passive" = habilidade única (sem número por posto)
}

local Talents = {}

-- Pontos gastos no ramo para abrir cada fileira (padrão). Ramos podem ter os seus (Branch.TierPoints).
Talents.TierPoints = { 0, 2, 5 }

Talents.Pages = { "Tamer", "Elements" }

Talents.Branches = {
	{ Id = "Tamer", Page = "Tamer", Color = Color3.fromRGB(92, 240, 190), Icon = "Shield" },
	{ Id = "Trail", Page = "Tamer", Color = Color3.fromRGB(255, 192, 92), Icon = "BranchTamer" },
	{ Id = "Arcane", Page = "Tamer", Color = Color3.fromRGB(189, 157, 255), Icon = "BranchArcane" },
	-- Caminhos elementais: afinidade (3 postos) abre a 1ª passiva; mais 1 ponto abre a 2ª.
	{ Id = "PathIgneous", Page = "Elements", Element = "Igneous", Color = Color3.fromRGB(255, 120, 60), Icon = "El_Igneous", TierPoints = { 0, 2, 3 } },
	{ Id = "PathAbyssal", Page = "Elements", Element = "Abyssal", Color = Color3.fromRGB(70, 160, 255), Icon = "El_Abyssal", TierPoints = { 0, 2, 3 } },
	{ Id = "PathSylvan", Page = "Elements", Element = "Sylvan", Color = Color3.fromRGB(120, 220, 90), Icon = "El_Sylvan", TierPoints = { 0, 2, 3 } },
	{ Id = "PathArcane", Page = "Elements", Element = "Arcane", Color = Color3.fromRGB(235, 110, 215), Icon = "El_Arcane", TierPoints = { 0, 2, 3 } },
} :: { any }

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
	SpellDamage = "Pct", -- dano de todas as magias (Pulso incluído)
	SpellCooldown = "Reduction", -- recarga de todas as magias
	SparkCharged = "Pct", -- tiro carregado do Pulso
	ReactionDamage = "Pct", -- reações elementais (explosão e multiplicador)
	IgneousDamage = "Pct", -- poder das magias de cada elemento (Florescer conta como Silvestre: cura)
	AbyssalDamage = "Pct",
	SylvanDamage = "Pct",
	ArcaneDamage = "Pct",
	FinishHits = "Flat", -- antigo Golpe de Graça (sem uso desde a execução pela tecla F)
	EssenceHeal = "Pct", -- Eco Vital: a essência absorvida cura o time (fração da vida máxima)
} :: { [string]: string }

-- Passivas elementais. Só mecânica, servidor (TamerMagic e CombatService). PROVISÓRIO.
Talents.Passives = {
	-- Ígneo
	Combustion = { Bonus = 0.6 }, -- Pulso em alvo Queimando: +60% de dano
	EmberHeart = { Refund = 0.5 }, -- Cometa em alvo Queimando: devolve metade da recarga
	-- Abissal
	LivingTide = { Heal = 0.012 }, -- cada jato da Torrente cura Domador e Runan em campo (fração da vida máx.)
	Drench = { Charges = 3 }, -- o 1º jato da Torrente já deixa o alvo Molhado
	-- Silvestre
	HungryRoots = { Leech = 0.25 }, -- alvo Enraizado: seu Runan cura 25% do dano que causa
	SacredGrove = { Charges = 3 }, -- Florescer também enraíza o selvagem (cargas Silvestres)
	-- Arcano
	Resonance = { Refund = 0.5 }, -- Faísca em alvo Eletrizado: devolve metade da recarga
	ArcanePulse = { Charges = 1 }, -- Pulso carregado põe cargas Arcanas (eletriza com o Pulso)
} :: { [string]: { [string]: number } }

local function node(id: string, branch: string, tier: number, col: number, max: number, stat: string, per: number, icon: string): Node
	return { Id = id, Branch = branch, Tier = tier, Col = col, Max = max, Stat = stat, Per = per, Icon = icon }
end
local function passive(id: string, branch: string, tier: number, icon: string): Node
	return { Id = id, Branch = branch, Tier = tier, Col = 2, Max = 1, Stat = id, Per = 1, Icon = icon, Kind = "Passive" }
end

Talents.Nodes = {
	-- Sobrevivência
	node("Vigor", "Tamer", 1, 1, 3, "TamerHp", 0.12, "Vigor"),
	node("Breath", "Tamer", 1, 3, 2, "TamerRegen", 0.25, "Breath"),
	node("Remedy", "Tamer", 2, 1, 3, "BloomHeal", 0.15, "Heart"),
	node("Resolve", "Tamer", 2, 3, 2, "LowGuard", 0.1, "Shield"),
	node("Stone", "Tamer", 3, 1, 2, "TamerGuard", 0.1, "Stone"),
	node("Mercy", "Tamer", 3, 3, 1, "EssenceHeal", 0.1, "Mercy"),
	-- Exploração
	node("Stride", "Trail", 1, 1, 3, "Sprint", 0.06, "Sign"),
	node("Pockets", "Trail", 1, 3, 3, "Gold", 0.08, "Pockets"),
	node("Study", "Trail", 2, 1, 2, "TamerXp", 0.12, "Study"),
	node("Vault", "Trail", 2, 3, 2, "DodgeRange", 0.1, "Dodge"),
	node("Tempo", "Trail", 3, 2, 2, "DodgeRecovery", 0.1, "Hourglass"),
	-- Magia (todas as magias)
	node("Sharp", "Arcane", 1, 1, 3, "SpellDamage", 0.1, "Sharp"),
	node("Focus", "Arcane", 1, 3, 3, "SpellCooldown", 0.06, "Focus"),
	node("Overload", "Arcane", 2, 1, 2, "SparkCharged", 0.2, "Overload"),
	node("Catalyst", "Arcane", 2, 3, 2, "ReactionDamage", 0.15, "Sparkle"),
	node("Archmage", "Arcane", 3, 2, 2, "SpellDamage", 0.15, "Spell"),
	-- Caminhos elementais
	node("IgneousAffinity", "PathIgneous", 1, 2, 3, "IgneousDamage", 0.1, "El_Igneous"),
	passive("Combustion", "PathIgneous", 2, "Power"),
	passive("EmberHeart", "PathIgneous", 3, "Hourglass"),
	node("AbyssalAffinity", "PathAbyssal", 1, 2, 3, "AbyssalDamage", 0.1, "El_Abyssal"),
	passive("LivingTide", "PathAbyssal", 2, "Heart"),
	passive("Drench", "PathAbyssal", 3, "Bubble"),
	node("SylvanAffinity", "PathSylvan", 1, 2, 3, "SylvanDamage", 0.1, "El_Sylvan"),
	passive("HungryRoots", "PathSylvan", 2, "Claws"),
	passive("SacredGrove", "PathSylvan", 3, "Vigor"),
	node("ArcaneAffinity", "PathArcane", 1, 2, 3, "ArcaneDamage", 0.1, "El_Arcane"),
	passive("Resonance", "PathArcane", 2, "Overload"),
	passive("ArcanePulse", "PathArcane", 3, "Instinct"),
} :: { Node }

Talents.ById = {} :: { [string]: Node }
for _, n in Talents.Nodes do
	Talents.ById[n.Id] = n
end

Talents.BranchById = {} :: { [string]: any }
for i, branch in Talents.Branches do
	branch.Order = i
	Talents.BranchById[branch.Id] = branch
end

-- Pontos no ramo para abrir a fileira `tier` (o ramo pode ter a sua tabela).
function Talents.tierNeed(branchId: string, tier: number): number
	local branch = Talents.BranchById[branchId]
	local list = (branch and branch.TierPoints) or Talents.TierPoints
	return list[tier] or 0
end

-- Quantas fileiras o ramo tem.
function Talents.tiers(branchId: string): number
	local branch = Talents.BranchById[branchId]
	return #((branch and branch.TierPoints) or Talents.TierPoints)
end

-- Pontos gastos (no total ou num ramo).
function Talents.spent(ranks: { [string]: number }?, branch: string?): number
	local n = 0
	for id, rank in ranks or {} do
		local nd = Talents.ById[id]
		if nd and (branch == nil or nd.Branch == branch) then
			n += rank
		end
	end
	return n
end

-- Por que o nó não pode subir agora (nil = pode). Não olha os pontos livres.
function Talents.blocker(ranks: { [string]: number }?, id: string): string?
	local nd = Talents.ById[id]
	if not nd then
		return "Unknown"
	end
	local rank = (ranks and ranks[id]) or 0
	if rank >= nd.Max then
		return "Maxed"
	end
	if Talents.spent(ranks, nd.Branch) < Talents.tierNeed(nd.Branch, nd.Tier) then
		return "Locked"
	end
	return nil
end

-- Soma de um atributo pelas escolhas.
function Talents.bonus(ranks: { [string]: number }?, stat: string): number
	local total = 0
	for id, rank in ranks or {} do
		local nd = Talents.ById[id]
		if nd and nd.Stat == stat then
			total += nd.Per * math.min(rank, nd.Max)
		end
	end
	return total
end

-- Tem a passiva?
function Talents.has(ranks: { [string]: number }?, id: string): boolean
	return ranks ~= nil and (ranks[id] or 0) >= 1
end

return Talents
