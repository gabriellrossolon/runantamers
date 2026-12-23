--!strict
-- Posicionamento do Runan em campo pelo estilo de combate (A2; Config/CombatStyles, docs/ESTILOS.md).
-- Uma FSM só, parametrizada pela tabela do estilo; nenhuma IA própria por espécie. Só visual: o
-- servidor decide o dano e mira o golpe avisado no mesmo ponto base (BattleLayout.fighter + Range).
--
--   Engage     (bote)  fica colado na distância de corpo a corpo.
--   Kite       (tiro)  fica longe (Range / ShotRange); de tempos em tempos reposiciona.
--   Reposition         anda de lado em volta do selvagem (Step rad) e volta para Kite.
-- Híbrido: o tipo do próximo golpe (servidor, atributo *Kind) alterna Engage e Kite.

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local StateMachine = require(Shared.Util.StateMachine)

local Styles = Config.CombatStyles

export type Brain = {
	Species: string,
	Stage: number,
	Style: string,
	Range: number, -- distância extra atual (suavizada)
	Angle: number, -- giro extra em volta do selvagem (suavizado)
	Want: { Range: number, Angle: number },
	Kind: string, -- tipo do próximo golpe
	Timer: number,
	Side: number,
	Machine: any,
}

local FighterBrain = {}

local function nextRepose(def: any): number
	local r = def.Reposition
	return if r then r.Min + math.random() * (r.Max - r.Min) else math.huge
end

local STATES = {
	Engage = {
		To = { "Kite" },
		Enter = function(b: Brain)
			b.Want.Range = Styles.range(b.Species, b.Stage, "Melee")
		end,
	},
	Kite = {
		To = { "Engage", "Reposition" },
		Enter = function(b: Brain)
			b.Want.Range = Styles.range(b.Species, b.Stage, "Shot")
			b.Timer = nextRepose(Styles.def(b.Species, b.Stage))
		end,
		Update = function(b: Brain, dt: number)
			b.Timer -= dt
			if b.Timer <= 0 then
				b.Machine:transition("Reposition")
			end
		end,
	},
	Reposition = {
		To = { "Kite", "Engage" },
		Enter = function(b: Brain)
			local step = Styles.def(b.Species, b.Stage).Step or 0.5
			-- Alterna o lado, sem passar do limite (não dá a volta no selvagem).
			if math.abs(b.Want.Angle + step * b.Side) > step * 1.2 then
				b.Side = -b.Side
			end
			b.Want.Angle += step * b.Side
			b.Timer = 0.6
		end,
		Update = function(b: Brain, dt: number)
			b.Timer -= dt
			if b.Timer <= 0 then
				b.Machine:transition("Kite")
			end
		end,
	},
}

function FighterBrain.new(species: string, stage: number): Brain
	local b: Brain = {
		Species = species, Stage = stage, Style = Styles.styleOf(species, stage),
		Range = 0, Angle = 0, Want = { Range = 0, Angle = 0 }, Kind = "Melee", Timer = 0,
		Side = if math.random() < 0.5 then -1 else 1, Machine = nil,
	}
	local first = if Styles.kindAt(species, stage, 1) == "Shot" then "Kite" else "Engage"
	b.Machine = StateMachine.new("FighterBrain", STATES :: any, first, b)
	b.Range = b.Want.Range
	return b
end

-- kind: tipo do próximo golpe (servidor). Retorna a distância extra e o giro extra para o ponto de luta.
function FighterBrain.update(b: Brain, dt: number, kind: string?): (number, number)
	if kind and kind ~= b.Kind then
		b.Kind = kind
		local m = b.Machine
		if kind == "Shot" and m:is("Engage") then
			m:transition("Kite")
		elseif kind == "Melee" and not m:is("Engage") then
			m:transition("Engage")
		end
	end
	b.Machine:update(dt)
	local k = 1 - math.exp(-dt * 5)
	b.Range += (b.Want.Range - b.Range) * k
	b.Angle += (b.Want.Angle - b.Angle) * k
	return b.Range, b.Angle
end

-- O Runan precisa de um cérebro novo (trocou de espécie ou evoluiu)?
function FighterBrain.matches(b: Brain?, species: string, stage: number): boolean
	return b ~= nil and b.Species == species and b.Stage == stage
end

function FighterBrain.destroy(b: Brain?)
	if b then b.Machine:destroy() end
end

return FighterBrain
