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
				for _, mut in Config.Variants.Mutations do
					for _, size in Config.Variants.Sizes do
						local rec = { Species = sp.Id, Mutation = mut.Id, Size = size.Id }
						local hp = Formulas.creatureMaxHp(rec)
						local power = Formulas.creaturePower(rec)
						expect(hp > 0 and hp == hp, `vida inválida {sp.Id}/{mut.Id}/{size.Id}`)
						expect(power > 0 and power == power, `poder inválido {sp.Id}/{mut.Id}/{size.Id}`)
						expect(Formulas.sellPrice(rec) >= 0, `preço negativo {sp.Id}`)
						expect(Formulas.wildMaxHp(sp.Id, size.Id, biome) > 0, `vida selvagem {sp.Id}`)
					end
					local reward = Formulas.defeatReward(sp.Id, mut.Id, biome)
					expect(reward >= 0 and reward == math.floor(reward), `recompensa {sp.Id}/{mut.Id}`)
				end
			end
		end,
	},
	{
		Name = "Skills: toda espécie tem 2 poderes com Kind conhecido",
		Run = function()
			local kinds = { Projectile = true, Area = true, Dash = true, Heal = true, Shield = true }
			for _, sp in Config.Species.List do
				local list = Config.Skills.forSpecies(sp.Id)
				for slot = 1, 2 do
					local skill = Config.Skills.ById[list[slot]]
					expect(skill ~= nil, `{sp.Id} sem poder no slot {slot}`)
					expect(kinds[(skill :: any).Kind], `{sp.Id}: Kind desconhecido em {list[slot]}`)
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
	Name = "DataService: migração v2 -> v3 mantém criaturas (Mini/Giant viram Small/Colossal)",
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
		expect(data.Bestiary.Mossy.Variants["Normal|Small"], "bestiário renomeado")
		expect(#data.Equipped == 2 and data.Version == Config.Data.SchemaVersion, "time e versão")
		expect(data.Starter == "Hatched", "quem já tem criaturas não ganha o ovo inicial de novo")
	end,
})

table.insert(cases, {
	Name = "DataService: perfil novo começa com o ovo inicial; EggService sorteia pelo peso de raridade",
	Run = function()
		local DataService = require(script.Parent.Parent.Services.DataService) :: any
		local EggService = require(script.Parent.Parent.Services.EggService) :: any
		local fresh = DataService.migrate({ Version = 3, Creatures = {}, Equipped = {} })
		expect(fresh.Starter == "Egg", "sem criaturas, o ovo fica reservado")
		local random = Random.new(7)
		local counts: { [string]: number } = {}
		for _ = 1, 4000 do
			local species = EggService.roll(nil, random)
			local def = Config.Species.ById[species]
			expect(def ~= nil, `espécie inválida: {species}`)
			counts[def.Rarity] = (counts[def.Rarity] or 0) + 1
		end
		local weights = Config.Eggs.Starter.RarityWeights
		local total = 0
		for _, w in weights do
			total += w
		end
		for rarity, w in weights do
			local share = (counts[rarity] or 0) / 4000
			expect(math.abs(share - w / total) < 0.03, `{rarity}: {share} longe de {w / total}`)
		end
		expect(counts.Secret == nil, "Secreta não sai do ovo inicial")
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
