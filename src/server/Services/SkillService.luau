--!strict
-- Poderes das criaturas (GDD §5). Strategy (ARCHITECTURE.md §9): cada efeito do poder (dano, cura,
-- escudo) é uma estratégia independente; um poder combina os efeitos que declara em Config.Skills.
-- Novo poder com efeitos existentes = só dados. Quem decide recarga e alvo é o CombatService; aqui só
-- se aplica o efeito e se devolve o resultado para os efeitos visuais.

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Formulas = require(Shared.Util.Formulas)
local TeamService = require(script.Parent.TeamService)

local Cfg = Config.Combat

type SkillDef = { Id: string, Slot: number, Kind: string, Damage: number, Cooldown: number, Heal: number?, Shield: number?, Hits: number?, Travel: number?, Interval: number? }

export type CastContext = {
	Player: Player,
	CreatureId: string,
	Record: any, -- registro da criatura no perfil
	GrantShield: (seconds: number) -> (),
	GrantTeam: (effect: string, seconds: number) -> (), -- efeito de equipe (Config/Classes, Side = "Team")
	Rng: Random,
	ForceCrit: boolean?, -- alvo marcado (Marca do Caçador): este poder sai crítico
}

export type CastResult = { Damage: number, Crit: boolean, Healed: number, Shield: number?, Team: { string }? }

type Effect = (ctx: CastContext, skill: SkillDef, result: CastResult) -> ()

-- Ordem fixa de aplicação (dano antes de cura/escudo). Efeitos por contato (veneno, lentidão, raiz,
-- dreno, cura do time, detonar) dependem do alvo da luta e ficam no CombatService.
local EFFECTS: { { Field: string, Apply: Effect } } = {
	{
		Field = "Damage",
		Apply = function(ctx, skill, result)
			if skill.Damage <= 0 then
				return
			end
			result.Crit = ctx.ForceCrit == true or ctx.Rng:NextNumber() < Cfg.CritChance
			local amount = Formulas.creaturePower(ctx.Record) * skill.Damage * (if result.Crit then Cfg.CritMultiplier else 1)
			-- Um crítico por conjuração. CombatService aplica cada parcela no contato.
			result.Damage = amount
		end,
	},
	{
		Field = "Heal",
		Apply = function(ctx, skill, result)
			if skill.Heal then
				result.Healed = TeamService.heal(ctx.Player, ctx.CreatureId, skill.Heal)
			end
		end,
	},
	{
		Field = "Shield",
		Apply = function(ctx, skill, result)
			if skill.Shield then
				ctx.GrantShield(skill.Shield)
				result.Shield = skill.Shield
			end
		end,
	},
	{
		-- Efeitos de equipe (Fortificar, Fortalecer, Acelerar, Espinhos, Inspirar): saem na soltura e valem
		-- para o lado do Domador, não para um Runan; por isso continuam depois da troca.
		Field = "Team",
		Apply = function(ctx, skill, result)
			for _, effect in Config.Classes.TeamOrder do
				local seconds = (skill :: any)[effect]
				if type(seconds) == "number" and seconds > 0 then
					ctx.GrantTeam(effect, seconds)
					result.Team = result.Team or {}
					table.insert(result.Team :: { string }, effect)
				end
			end
		end,
	},
}

local SkillService = {}

function SkillService.skillFor(species: string, slot: number): SkillDef?
	return Config.Skills.ById[Config.Skills.forSpecies(species)[slot]]
end

function SkillService.cast(ctx: CastContext, skill: SkillDef): CastResult
	local result: CastResult = { Damage = 0, Crit = false, Healed = 0, Shield = nil }
	for _, effect in EFFECTS do
		effect.Apply(ctx, skill, result)
	end
	return result
end

return SkillService
