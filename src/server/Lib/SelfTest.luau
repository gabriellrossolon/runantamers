--!strict
-- Testes rápidos (ARCHITECTURE.md §29). Rodam só no Studio, ao iniciar o servidor, e só avisam no
-- Output (nunca derrubam o jogo). Cobrem as peças puras: máquina de estados, Trove, fórmulas e
-- estratégias de poder. Falhou = "[SelfTest] FALHOU ..." no Output.

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Formulas = require(Shared.Util.Formulas)
local StateMachine = require(Shared.Util.StateMachine)
local Trove = require(Shared.Util.Trove)

local SelfTest = {}

type Case = { Name: string, Run: () -> () }

local function expect(cond: any, msg: string)
	if not cond then
		error(msg, 2)
	end
end

local cases: { Case } = {
	{
		Name = "StateMachine: transições válidas, inválidas e ordem Exit/Enter",
		Run = function()
			local log = {}
			local fsm = StateMachine.new("T", {
				A = { To = { "B" }, Exit = function() table.insert(log, "exitA") end },
				B = { To = { "A" }, Enter = function(_, from) table.insert(log, `enterB<{from}`) end },
				C = { To = {} },
			}, "A", {})
			expect(fsm:is("A"), "estado inicial")
			expect(not fsm:transition("C"), "A -> C não deveria ser permitido")
			expect(fsm:transition("B"), "A -> B deveria passar")
			expect(log[1] == "exitA" and log[2] == "enterB<A", "ordem Exit/Enter")
			fsm:destroy()
			expect(not fsm:transition("A"), "máquina destruída não transiciona")
		end,
	},
	{
		Name = "StateMachine: recursos do estado são limpos ao sair",
		Run = function()
			local cleaned = 0
			local fsm
			fsm = StateMachine.new("T", {
				Idle = { To = { "Run" } },
				Run = {
					To = { "Idle" },
					Enter = function()
						fsm:own(function() cleaned += 1 end)
					end,
				},
			}, "Idle", {})
			fsm:transition("Run")
			expect(cleaned == 0, "não limpa antes de sair")
			fsm:transition("Idle")
			expect(cleaned == 1, "limpa ao sair do estado")
			fsm:destroy()
			expect(cleaned == 1, "não limpa duas vezes")
		end,
	},
	{
		Name = "Trove: limpeza idempotente e cancela atraso",
		Run = function()
			local trove = Trove.new()
			local calls = 0
			trove:add(function() calls += 1 end)
			local fired = false
			trove:delay(0.05, function() fired = true end)
			trove:clean()
			trove:clean()
			expect(calls == 1, "função de limpeza roda uma vez")
			task.wait(0.1)
			expect(not fired, "atraso cancelado não dispara")
		end,
	},
	{
		Name = "Formulas: vida, poder e recompensas válidas para todas as espécies",
		Run = function()
			local biome = next(Config.Biomes) :: string
			for _, sp in Config.Species.List do
				local options: { string | false } = { false }
				for _, v in Config.Variants.Elemental[sp.Id] or {} do
					table.insert(options, v.Element)
				end
				for _, opt in options do
					local variant = if opt then opt else nil
					local label = variant or "-"
					for _, size in Config.Variants.Sizes do
						local rec = { Species = sp.Id, Element = variant, Size = size.Id }
						local hp = Formulas.creatureMaxHp(rec)
						local power = Formulas.creaturePower(rec)
						expect(hp > 0 and hp == hp, `vida inválida {sp.Id}/{label}/{size.Id}`)
						expect(power > 0 and power == power, `poder inválido {sp.Id}/{label}/{size.Id}`)
						expect(Formulas.sellPrice(rec) >= 0, `preço negativo {sp.Id}`)
						expect(Formulas.wildMaxHp(sp.Id, size.Id, biome) > 0, `vida selvagem {sp.Id}`)
					end
					local reward = Formulas.defeatReward(sp.Id, variant, biome)
					expect(reward >= 0 and reward == math.floor(reward), `recompensa {sp.Id}/{label}`)
				end
			end
		end,
	},
	{
		Name = "Skills: toda espécie tem 3 poderes com Kind conhecido, assinatura no F e textos",
		Run = function()
			local kinds = {
				Projectile = true, Area = true, Dash = true, Heal = true, Shield = true,
				Beam = true, Erupt = true, Hex = true, Rain = true, Zone = true, Summon = true, Regen = true,
			}
			local Locale = require(game:GetService("ReplicatedStorage").Shared.Locale)
			for _, sp in Config.Species.List do
				local list = Config.Skills.forSpecies(sp.Id)
				expect(#list == Config.Skills.SlotCount, `{sp.Id}: {#list} poderes`)
				for slot = 1, Config.Skills.SlotCount do
					local skill = Config.Skills.ById[list[slot]] :: any
					expect(skill ~= nil, `{sp.Id} sem poder no slot {slot}`)
					expect(kinds[skill.Kind], `{sp.Id}: Kind desconhecido em {list[slot]}`)
					expect(Config.Combat.SkillWindup[skill.Kind] ~= nil, `{list[slot]}: sem carga para {skill.Kind}`)
					expect((slot == 3) == (skill.Heavy == true), `{sp.Id}: assinatura fora do slot 3 ({list[slot]})`)
					expect(Locale.t(`skill.{skill.Id}`) ~= `skill.{skill.Id}`, `{skill.Id} sem nome`)
				end
			end
		end,
	},
	{
		Name = "Formulas: indicador da domesticação fica entre 0 e 1",
		Run = function()
			for i = 0, 50 do
				local v = Formulas.indicator(i * 0.137, 0, 1.3)
				expect(v >= 0 and v <= 1, `indicador fora da faixa: {v}`)
			end
		end,
	},
}

table.insert(cases, {
	Name = "DataService: migração v2 -> atual mantém criaturas (Mini/Giant viram Small/Colossal; mutação sai)",
	Run = function()
		local DataService = require(script.Parent.Parent.Services.DataService) :: any
		local data = DataService.migrate({
			Version = 2,
			Gold = 10,
			Creatures = {
				a = { Species = "Mossy", Mutation = "Normal", Size = "Mini", Fusion = 3 },
				b = { Species = "Shroom", Mutation = "Golden", Size = "Giant", Fusion = 1 },
				c = { Species = "Bark", Mutation = "Normal", Size = "Normal", Fusion = 1 },
			},
			Equipped = { "a", "b" },
			Bestiary = { Mossy = { Count = 1, Variants = { ["Normal|Mini"] = true } } },
		})
		expect(data.Creatures.a and data.Creatures.a.Size == "Small", "Mini deveria virar Small")
		expect(data.Creatures.b and data.Creatures.b.Size == "Colossal", "Giant deveria virar Colossal")
		expect(data.Creatures.c and data.Creatures.c.Size == "Normal", "Normal continua")
		expect(data.Creatures.a.Fusion == nil, "fusão deveria sair")
		expect(data.Creatures.a.Level == 1 and data.Creatures.a.Xp == 0, "v6: criatura antiga começa no Nv. 1 com 0 XP")
		expect(data.Bestiary.Mossy.Variants["Sylvan|Small"], "bestiário renomeado (tamanho e, na v5, mutação vira elemento)")
		expect(data.Creatures.b.Mutation == nil and data.Creatures.b.Element == nil, "mutação sai e não vira variante")
		expect(#data.Equipped == 2 and data.Version == Config.Data.SchemaVersion, "time e versão")
		expect(data.Starter == "Hatched", "quem já tem criaturas não ganha o ovo inicial de novo")
	end,
})

table.insert(cases, {
	Name = "Ovos: perfil novo, chances efetivas somam 100, sorteio segue as chances, pools e migração",
	Run = function()
		local DataService = require(script.Parent.Parent.Services.DataService) :: any
		local Eggs = Config.Eggs
		local fresh = DataService.migrate({ Version = 3, Creatures = {}, Equipped = {} })
		expect(fresh.Starter == "Gift", "sem criaturas, o ovo fica com o Ancião (tutorial)")
		expect(fresh.Eggs and fresh.Eggs.Unlocked == 1 and next(fresh.Eggs.Bag) == nil, "perfil novo: 1 incubadora e bolsa vazia")
		-- v12 -> v13: o ovo do Ancião que estava na bolsa antiga vira um Ovo do Domador na bolsa nova.
		local old = DataService.migrate({ Version = 12, Starter = "Egg", Creatures = {}, Equipped = {} })
		expect(old.Eggs.Bag.Starter == 1, "Starter=Egg migra para Bag.Starter")
		for _, def in Eggs.List do
			local odds = Eggs.odds(def.Id)
			local sum = 0
			for tier, pct in odds do
				sum += pct
				expect(pct > 0 and Config.Rarities[tier] ~= nil, `{def.Id}: raridade {tier}`)
			end
			expect(math.abs(sum - 100) < 0.001, `{def.Id}: chances somam {sum}`)
			for _, e in Eggs.pool(def.Id) do
				expect(not Eggs.Exclude[e.Species], `{def.Id}: {e.Species} não pode sair de ovo`)
				if def.Element then
					expect(Formulas.elementOf({ Species = e.Species, Element = e.Element }) == def.Element, `{def.Id}: {e.Species} fora do elemento`)
				end
			end
		end
		-- Sorteio do Ovo da Floresta segue as chances efetivas (±2,5 pontos em 6000 tiros).
		local random = Random.new(11)
		local counts: { [string]: number } = {}
		local N = 6000
		for _ = 1, N do
			local species, element, size = Eggs.roll("Forest", random)
			expect(Config.Species.ById[species] ~= nil and Config.Variants.SizeById[size] ~= nil, "resultado inválido")
			expect(element == nil or Config.Variants.find(species, element) ~= nil, "variante inválida")
			local tier = Config.Species.ById[species].Rarity
			counts[tier] = (counts[tier] or 0) + 1
		end
		for tier, pct in Eggs.odds("Forest") do
			local share = (counts[tier] or 0) / N * 100
			expect(math.abs(share - pct) < 2.5, `Floresta {tier}: {share}% longe de {pct}%`)
		end
		-- Ovo do Domador: sempre tamanho Normal, sem variante, só da lista fechada.
		for _ = 1, 300 do
			local species, element, size = Eggs.roll("Starter", random)
			expect(table.find(Eggs.Types.Starter.Pool :: { string }, species) and element == nil and size == "Normal", "Ovo do Domador fora da regra")
		end
		-- Perfil sujo: tipo inexistente sai, bolsa respeita o teto, incubadora trancada esvazia.
		local dirty = Eggs.restore({ Bag = { Forest = 99, Nope = 3 }, Unlocked = 1, Slots = { ["2"] = { Type = "Forest", Ends = 1 }, ["1"] = { Type = "Nope", Ends = 1 } } })
		expect(dirty.Bag.Forest == Eggs.BagMax and dirty.Bag.Nope == nil, "bolsa limpa e com teto")
		expect(next(dirty.Slots) == nil, "incubadora trancada ou tipo inválido esvazia")
	end,
})

table.insert(cases, {
	Name = "Runebark",
	Run = function()
		local boss = Config.Runebark
		expect(Config.Food.ById[boss.Fruit].Quality == 4, "fruta do miniboss")
		expect(boss.Phase > Config.Combat.stunThreshold("Secret") and boss.Phase > Config.Combat.stunThreshold("Common"), "fúria antes do atordoamento")
		expect(Config.ForestZones.habitat(Config.ForestZones.Arena) == nil, "arena reservada")
		local seen = {}
		for turn=1,4 do
			local move, radius, delay = boss.pattern(turn,false)
			local _, furyRadius, furyDelay = boss.pattern(turn,true)
			expect(radius>0 and furyRadius>=radius and furyDelay<=delay, "padrão de fúria")
			seen[move] = true
		end
		expect(seen.Quake and seen.Thorns and seen.Crush, "três ataques do miniboss")
	end,
})

table.insert(cases, {
	Name = "Elementos: ciclo fechado, toda espécie com elemento, raros só em Épico+",
	Run = function()
		local E = Config.Elements
		local seen = {}
		for _, el in E.List do
			expect(E.ById[el.Beats] ~= nil, `{el.Id} vence elemento inexistente`)
			expect(E.relation(el.Id, el.Beats) == "Strong", `{el.Id} forte contra {el.Beats}`)
			expect(E.relation(el.Beats, el.Id) == "Weak", `{el.Beats} fraco contra {el.Id}`)
			expect(E.relation(el.Id, el.Id) == "Neutral", `{el.Id} neutro contra si`)
			seen[el.Beats] = (seen[el.Beats] or 0) + 1
		end
		for _, el in E.List do
			expect(seen[el.Id] == 1, `{el.Id} precisa ser vencido por exatamente um`)
		end
		local top = { Epic = true, Legendary = true, Secret = true }
		for _, sp in Config.Species.List do
			local el = E.ById[sp.Element or ""]
			expect(el ~= nil, `{sp.Id} sem elemento válido`)
			expect(not el.Rare or top[sp.Rarity], `{sp.Id} ({sp.Rarity}) com elemento raro {el.Id}`)
		end
		expect(E.multiplier("Abyssal", "Igneous") > 1 and E.multiplier("Igneous", "Abyssal") < 1, "multiplicadores")
	end,
})

table.insert(cases, {
	Name = "Variantes: elemento válido e diferente da espécie, raridade ≥ espécie, raro só em Épico+, visual e sorteio",
	Run = function()
		local V, E = Config.Variants, Config.Elements
		local top = { Epic = true, Legendary = true, Secret = true }
		for speciesId, list in V.Elemental do
			local sp = Config.Species.ById[speciesId]
			expect(sp ~= nil, `variante de espécie inexistente {speciesId}`)
			local total = 0
			for _, v in list do
				local el = E.ById[v.Element]
				local tier = Config.Rarities[v.Tier]
				expect(el ~= nil and v.Element ~= sp.Element, `{speciesId}/{v.Element}: elemento inválido ou igual ao da espécie`)
				expect(tier ~= nil and tier.Index >= Config.Rarities[sp.Rarity].Index, `{speciesId}/{v.Element}: raridade abaixo da espécie`)
				expect(not el.Rare or top[v.Tier], `{speciesId}/{v.Element}: elemento raro em variante {v.Tier}`)
				expect(V.Looks[v.Element] ~= nil, `{v.Element} sem visual`)
				expect(V.multiplier(speciesId, v.Element) >= 1, "multiplicador")
				total += v.Weight
			end
			expect(total < 1000, `{speciesId}: pesos somam {total} (≥ 1000)`)
			expect(V.roll(speciesId, 0.9999) == nil, `{speciesId}: rolagem alta deveria ser normal`)
			expect(V.roll(speciesId, 0) == list[1].Element, `{speciesId}: rolagem zero = primeira variante`)
		end
		expect(V.roll("Void", 0) == nil and V.multiplier("Mossy", nil) == 1, "espécie sem variante")
		expect(Formulas.rarityOf({ Species = "Mossy", Element = "Abyssal" }) == "Rare", "raridade da variante")
		expect(Formulas.elementOf({ Species = "Mossy", Element = "Igneous" }) == "Igneous", "elemento da variante")
	end,
})

table.insert(cases, {
	Name = "Níveis: faixas válidas, curva crescente, XP e atributos sobem com o nível",
	Run = function()
		local L = Config.Levels
		for name, r in L.Zones do
			expect(r[1] >= 1 and r[1] <= r[2] and r[2] <= L.Max, `faixa da zona {name} inválida`)
			expect(Config.ForestZones.Zones[name] ~= nil, `zona {name} não existe em ForestZones`)
		end
		for name, r in L.Biomes do
			expect(r[1] >= 1 and r[1] <= r[2] and r[2] <= L.Max, `faixa do bioma {name} inválida`)
		end
		for id in Config.Rarities do
			expect(L.XpBase[id] ~= nil, `XpBase sem a raridade {id}`)
			expect(L.xpReward(id, 10) > L.xpReward(id, 1), `XP não cresce com o nível ({id})`)
		end
		for lvl = 1, L.Max - 1 do
			expect(L.xpToNext(lvl + 1) > L.xpToNext(lvl), `curva de XP não cresce no {lvl}`)
		end
		local lvl, xp, ups = L.addXp(1, 0, L.xpToNext(1) + L.xpToNext(2) + 3)
		expect(lvl == 3 and xp == 3 and ups == 2, `addXp: esperado Nv.3/3xp/2 subidas, veio {lvl}/{xp}/{ups}`)
		lvl, xp = L.addXp(L.Max - 1, 0, 10 ^ 9)
		expect(lvl == L.Max and xp == 0, "addXp passa do nível máximo")
		local low = { Species = "Mossy", Size = "Normal", Level = 1 }
		local high = { Species = "Mossy", Size = "Normal", Level = 20 }
		expect(Formulas.creaturePower(high) > Formulas.creaturePower(low), "força não sobe com o nível")
		expect(Formulas.creatureMaxHp(high) > Formulas.creatureMaxHp(low), "vida não sobe com o nível")
		expect(Formulas.wildMaxHp("Mossy", "Normal", "Forest", 5) > Formulas.wildMaxHp("Mossy", "Normal", "Forest", 1), "vida do selvagem não sobe com o nível")
	end,
})

table.insert(cases, {
	Name = "Árvore do Domador: nós válidos, fileiras alcançáveis, bloqueios e bônus; curva do Domador",
	Run = function()
		local T, L = Config.Talents, Config.Levels
		local perTier: { [string]: { [number]: number } } = {}
		for _, node in T.Nodes do
			expect(T.BranchById[node.Branch] ~= nil, `{node.Id}: ramo desconhecido`)
			-- Passivas (caminhos elementais) não têm número: não precisam de formato em Stats.
			expect(node.Kind == "Passive" or T.Stats[node.Stat] ~= nil, `{node.Id}: atributo sem formato em Stats`)
			expect(Config.UiArt.Icons[node.Icon] ~= nil, `{node.Id}: ícone ausente`)
			expect(node.Stat:sub(1, 4) ~= "Team", `{node.Id}: talento deve beneficiar o Domador`)
			expect(node.Tier >= 1 and node.Tier <= T.tiers(node.Branch), `{node.Id}: fileira inválida`)
			expect(node.Kind ~= "Passive" or T.Passives[node.Id] ~= nil, `{node.Id}: passiva sem números em Passives`)
			expect(node.Max >= 1 and node.Per > 0 and node.Col >= 1 and node.Col <= 3, `{node.Id}: números inválidos`)
			perTier[node.Branch] = perTier[node.Branch] or {}
			perTier[node.Branch][node.Tier] = (perTier[node.Branch][node.Tier] or 0) + node.Max
		end
		for branch, tiers in perTier do
			for t = 1, T.tiers(branch) do
				local need = T.tierNeed(branch, t)
				if tiers[t] then
					local below = 0
					for k = 1, t - 1 do
						below += tiers[k] or 0
					end
					expect(below >= need, `{branch}: fileira {t} pede {need} pontos, mas só há {below} antes`)
				end
			end
		end
		expect(T.blocker({}, "Stone") == "Locked", "fileira 3 deveria começar trancada")
		expect(T.blocker({}, "Vigor") == nil, "fileira 1 deveria estar aberta")
		expect(T.blocker({ Mercy = 1 }, "Mercy") == "Maxed", "posto máximo")
		expect(T.blocker({ Vigor = 2 }, "Remedy") == nil, "2 pontos no ramo abrem a fileira 2")
		expect(T.blocker({ Vigor = 2 }, "Vault") == "Locked", "outro ramo continua fechado")
		expect(T.blocker({ Stride = 3, Vault = 2 }, "Tempo") == nil, "5 pontos liberam o topo")
		expect(math.abs(T.bonus({ Vigor = 2 }, "TamerHp") - 2 * T.ById.Vigor.Per) < 1e-6, "bônus = Per × posto")
		expect(T.spent({ Vigor = 2, Stride = 1 }, "Tamer") == 2 and T.spent({ Vigor = 2, Stride = 1 }) == 3, "pontos gastos por ramo")
		for lvl = 1, L.Tamer.Max - 1 do
			expect(L.tamerXpToNext(lvl + 1) > L.tamerXpToNext(lvl), `curva do Domador não cresce no {lvl}`)
		end
		local lvl, xp, ups = L.addTamerXp(1, 0, L.tamerXpToNext(1) + 5)
		expect(lvl == 2 and xp == 5 and ups == 1, "addTamerXp sobe um nível")
		expect(L.tamerPoints(1) == 0 and L.tamerPoints(L.Tamer.Max) == (L.Tamer.Max - 1) * L.Tamer.PointsPerLevel, "pontos por nível")
		local DataService = require(script.Parent.Parent.Services.DataService) :: any
		local V = Config.Data.SchemaVersion
		local data = DataService.migrate({ Version = V, Gold = 0, Creatures = {}, Equipped = {}, Bestiary = {},
			Tamer = { Level = 2, Xp = 3 }, Talents = { Vigor = 3, Fake = 2 } })
		expect(data.Tamer.Level == 2 and next(data.Talents) == nil, "gastou mais do que tem: a árvore volta zerada")
		data = DataService.migrate({ Version = V, Gold = 0, Creatures = {}, Equipped = {}, Bestiary = {},
			Tamer = { Level = 4, Xp = 3 }, Talents = { Vigor = 9, Fake = 2 } })
		expect(data.Talents.Vigor == 3 and data.Talents.Fake == nil, "posto limitado e nó desconhecido sai")
		data = DataService.migrate({ Version = 11, Gold = 0, Creatures = {}, Equipped = {}, Bestiary = {},
			Tamer = { Level = 10, Xp = 3 }, Talents = { Vigor = 2, Sharp = 3 } })
		expect(next(data.Talents) == nil, "v12: árvore refeita, todos os pontos voltam")
		expect(T.blocker({ IgneousAffinity = 2 }, "Combustion") == nil and T.blocker({ IgneousAffinity = 2 }, "EmberHeart") == "Locked",
			"caminho elemental: 2 na afinidade abre a 1ª passiva; a 2ª pede 3")
		expect(T.has({ Combustion = 1 }, "Combustion") and not T.has({}, "Combustion"), "passiva")
		data = DataService.migrate({ Version = V, Gold = 0, Creatures = {}, Equipped = {}, Bestiary = {},
			Tamer = { Level = 10, Xp = 3 }, Talents = { Vigor = 2, Claws = 3, Study = 2, Stone = 1, Hide = 1 } })
		expect(data.Talents.Vigor == 2 and T.spent(data.Talents) == 2, "remove talentos antigos e postos sem pré-requisito")
		expect(L.tamerPoints(data.Tamer.Level) - T.spent(data.Talents) == 7 and data.Tamer.Xp == 3, "devolve pontos sem perder XP")
	end,
})

table.insert(cases, {
	Name = "Grimório preserva o perfil antigo e impede equipar magias repetidas ou desconhecidas",
	Run = function()
		local Data = require(script.Parent.Parent.Services.DataService) :: any
		local spells = Config.Spells
		local old = Data.migrate({ Version = 7, Gold = 37, Creatures = {}, Equipped = {} })
		expect(old.Gold == 37 and old.Grimoire.Slots[1] == "Pulse" and old.Grimoire.Known.Pulse, "migração")
		local book = spells.restore({ Known = { Comet = true, Bloom = true, Fake = true }, Slots = {"Comet","Comet"} })
		expect(not book.Known.Fake and book.Slots[2] == "", "filtrar dados inválidos")
		spells.equip(book,"Torrent",2)
		expect(book.Slots[2] == "", "magia não aprendida")
		spells.equip(book,"Bloom",2)
		spells.equip(book,"Comet",2)
		old.Grimoire = book
		local saved = Data.migrate(old).Grimoire
		expect(saved.Slots[1] == "Bloom" and saved.Slots[2] == "Comet", "troca e restauração")
		-- Estrelas das magias (21/12/2026).
		local starred = spells.restore({ Known = { Comet = true }, Slots = {"Comet",""}, Shards = { Comet = 40, Torrent = 9 }, Stars = { Comet = 3, Torrent = 4, Pulse = 9 } })
		expect(spells.starsOf(starred, "Comet") == 3 and spells.starsOf(starred, "Torrent") == 1, "estrela só em magia aprendida")
		expect(spells.starsOf(starred, "Pulse") == spells.Stars.Max, "estrela limitada ao máximo")
		expect(starred.Shards.Comet == 40 and starred.Shards.Torrent == spells.Shards.Need.Torrent, "fragmentos: aprendida guarda; não aprendida limita")
		expect(spells.nextCost(spells.Stars.Max) == nil and spells.nextCost(1) ~= nil, "custo da próxima estrela")
		expect(spells.starMult(5, "Comet") > spells.starMult(5, "Bloom"), "suporte sobe menos por estrela")
	end,
})

table.insert(cases, {
	Name = "Estilos de combate: ritmo não muda o DPS; sequência do híbrido; distância do tiro",
	Run = function()
		local S = Config.CombatStyles
		-- O CombatService multiplica o intervalo e o dano de cada golpe pelo mesmo ritmo (DPS igual).
		for _, sp in Config.Species.List do
			local r = S.rhythm(sp.Id)
			expect(r >= 0.5 and r <= 2, `{sp.Id}: ritmo fora do razoável ({r})`)
		end
		expect(S.rhythm("Bark") > 1 and S.rhythm("Sylvar") < 1, "Guardião lento, Duelista rápido")
		expect(S.styleOf("Shroom", 1) == "Ranged" and S.styleOf("Shroom", 2) == "Melee", "Shroom: tiro no Filhote, bote depois")
		expect(S.kindAt("Grumble", 2, 1) == "Melee" and S.kindAt("Grumble", 2, 3) == "Shot" and S.kindAt("Grumble", 2, 4) == "Melee",
			"híbrido: 2 botes e 1 tiro, repetindo")
		expect(S.kindAt("Bark", 3, 7) == "Melee" and S.kindAt("Eclipse", 1, 5) == "Shot", "corpo a corpo só bote; à distância só tiro")
		expect(S.range("Chime", 1) > S.range("Bark", 1), "à distância fica mais longe")
		expect(S.styleOf("Desconhecido", 9) == "Melee", "espécie sem tabela cai no corpo a corpo")
	end,
})

table.insert(cases, {
	Name = "Classes: toda espécie tem classe, efeito igual não soma e o poder entrega os efeitos de equipe",
	Run = function()
		local C = Config.Classes
		for _, sp in Config.Species.List do
			expect(C.of(sp.Id) ~= nil, `{sp.Id} sem classe`)
		end
		for _, class in C.List do
			local any = false
			for _, id in C.BySpecies do any = any or id == class.Id end
			expect(any, `classe {class.Id} sem espécie`)
		end
		-- Renovar não soma: 6 s agora e mais 6 s daqui a 2 s = acaba em 8 s, não em 12.
		local fim = C.renew(0, 100, 6)
		expect(fim == 106, "primeira aplicação")
		expect(C.renew(fim, 102, 6) == 108, "renova pelo mais longo, sem somar")
		expect(C.renew(fim, 102, 1) == 106, "aplicação mais curta não encurta")
		expect(C.renew(0, 0, 99) == C.MaxDuration, "teto")
		-- Estratégia de equipe do SkillService: o kit do Bark fortifica (e não depende de dano).
		local SkillService = require(script.Parent.Parent.Services.SkillService) :: any
		local granted = {}
		local result = SkillService.cast({ Player = nil, CreatureId = "x", Record = { Species = "Bark", Size = "Normal" },
			GrantShield = function() end, GrantTeam = function(effect, s) granted[effect] = s end, Rng = Random.new(1) },
			{ Id = "T", Slot = 2, Kind = "Shield", Damage = 0, Cooldown = 1, Fortify = 6, Empower = 4 })
		expect(granted.Fortify == 6 and granted.Empower == 4 and result.Team and #result.Team == 2, "efeitos de equipe entregues")
	end,
})

function SelfTest.run()
	local failed = 0
	for _, case in cases do
		local ok, err = pcall(case.Run)
		if not ok then
			failed += 1
			warn(`[SelfTest] FALHOU {case.Name}: {err}`)
		end
	end
	print(`[SelfTest] {#cases - failed}/{#cases} ok`)
end

return SelfTest
