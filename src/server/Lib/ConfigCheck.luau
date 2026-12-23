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
	check(Config.Variants.SizeById.Normal ~= nil, "variantes Normal ausentes")
	-- Classes (Config/Classes): toda espécie tem uma; todo efeito usado nos poderes existe.
	for _, sp in Config.Species.List do
		check(Config.Classes.of(sp.Id) ~= nil, `espécie {sp.Id}: sem classe em Config.Classes`)
		-- Estilo de combate (Config/CombatStyles): ritmo conhecido e um estilo válido por fase.
		local style = Config.CombatStyles.BySpecies[sp.Id]
		check(style ~= nil, `espécie {sp.Id}: sem estilo em Config.CombatStyles`)
		if style then
			check(Config.CombatStyles.Rhythms[style.Rhythm] ~= nil, `espécie {sp.Id}: ritmo {style.Rhythm} desconhecido`)
			check(#style.Stages == #Config.Evolution.Stages, `espécie {sp.Id}: um estilo por fase`)
			for _, s in style.Stages do
				check(Config.CombatStyles.Styles[s] ~= nil, `espécie {sp.Id}: estilo {s} desconhecido`)
			end
		end
		-- Kit do repertório compartilhado: poder de Q no slot 1, de R no 2, de F no 3.
		for slot, id in Config.Skills.forSpecies(sp.Id) do
			local s = Config.Skills.ById[id]
			check(s ~= nil and s.Slot == slot, `espécie {sp.Id}: poder {id} fora do slot {slot}`)
		end
		-- Despertar Rúnico (A3): toda espécie tem um, no slot 4 e sem recarga (o custo é a energia).
		local awaken = Config.Skills.AwakeningBySpecies[sp.Id]
		local skill = Config.Skills.awakeningFor(sp.Id)
		check(skill ~= nil, `espécie {sp.Id}: sem Despertar em Config.Skills.AwakeningBySpecies`)
		if skill then
			check(skill.Slot == Config.Skills.AwakeningSlot, `Despertar {awaken}: Slot deve ser {Config.Skills.AwakeningSlot}`)
			check((skill.Cooldown or 0) == 0, `Despertar {awaken}: não usa recarga`)
		end
	end
	check(Config.Combat.Awakening.Max > 0 and Config.Combat.Awakening.Basic > 0, "Combat.Awakening: valores inválidos")
	for id, skill in Config.Skills.ById do
		for effect in Config.Classes.Effects do
			local v = (skill :: any)[effect]
			check(v == nil or (type(v) == "number" and v > 0), `poder {id}: {effect} precisa ser segundos > 0`)
		end
	end
	-- Ovos (Config.Eggs): todo tipo tem resultado e chances válidas; ninhos, drops e incubadoras coerentes.
	local Eggs = Config.Eggs
	for id, def in Eggs.Types do
		check(def.Id == id, `Eggs.Types.{id}: Id diferente da chave`)
		check(Config.Rarities[def.Tier] ~= nil, `ovo {id}: Tier {def.Tier} inexistente`)
		check(def.Incubation > 0, `ovo {id}: Incubation precisa ser > 0`)
		check(def.Price == nil or def.Price > 0, `ovo {id}: Price precisa ser > 0`)
		check(def.Element == nil or Config.Elements.ById[def.Element] ~= nil, `ovo {id}: elemento {def.Element} inexistente`)
		for tier, w in def.Odds do
			check(Config.Rarities[tier] ~= nil and w >= 0, `ovo {id}: chance {tier} inválida`)
		end
		check(#Eggs.pool(id) > 0 and next(Eggs.odds(id)) ~= nil, `ovo {id}: nenhum Runan pode nascer`)
	end
	for zone, weights in Eggs.Nests.ByZone do
		check(Config.ForestZones.Zones[zone] ~= nil, `Eggs.Nests.ByZone: região {zone} não existe`)
		for id in weights do
			check(Eggs.Types[id] ~= nil, `Eggs.Nests.ByZone.{zone}: ovo {id} não existe`)
		end
	end
	for id in Eggs.Drops.Boss do
		check(Eggs.Types[id] ~= nil, `Eggs.Drops.Boss: ovo {id} não existe`)
	end
	for i, rule in Eggs.Incubators.Unlock do
		local prev = Eggs.Incubators.Unlock[i - 1]
		check(rule.Cost >= 0 and (prev == nil or (rule.Level >= prev.Level and rule.Cost >= prev.Cost)), `Eggs.Incubators.Unlock[{i}]: nível/custo fora de ordem`)
	end
	check(Eggs.Incubators.Unlock[1].Cost == 0, "Eggs: a 1ª incubadora é grátis (dono)")
	-- Poderes dos selvagens (Config.WildTricks, docs/INIMIGOS.md): toda espécie que nasce selvagem usa
	-- pelo menos um poder do kit; efeitos conhecidos e com valor; ícone e cor para o que vai no seu Runan.
	local WT = Config.WildTricks
	check(WT.Windup > 0 and WT.HeavyWindup >= WT.Windup and WT.CooldownMult >= 1, "WildTricks: aviso/recarga inválidos")
	check(WT.FirstAt[1] > 0 and WT.FirstAt[2] >= WT.FirstAt[1] and WT.Gap[1] > WT.HeavyWindup and WT.Gap[2] >= WT.Gap[1], "WildTricks: FirstAt/Gap inválidos")
	for id, trick in WT.BySkill do
		local skill = Config.Skills.ById[id]
		check(skill ~= nil and skill.Slot >= 1 and skill.Slot <= Config.Skills.SlotCount, `WildTricks.BySkill.{id}: não é poder Q/R/F`)
		check((trick.Hit or 0) > 0 or trick.Self ~= nil or trick.Foe ~= nil or (trick.Heal or 0) > 0, `WildTricks.BySkill.{id}: sem efeito`)
		check(trick.Hit == nil or (trick.Hit > 0 and trick.Hit <= 1.2), `WildTricks.BySkill.{id}: Hit fora de 0..1,2`)
		check(trick.Drain == nil or (trick.Hit ~= nil and trick.Drain > 0 and trick.Drain <= 1), `WildTricks.BySkill.{id}: Drain precisa de Hit`)
		check(trick.Self == nil or (table.find(WT.SelfOrder, trick.Self) ~= nil and (WT.Values[trick.Self] or 0) > 0), `WildTricks.BySkill.{id}: Self {trick.Self} inválido`)
		check(trick.Foe == nil or (table.find(WT.FoeOrder, trick.Foe) ~= nil and (WT.Values[trick.Foe] or 0) > 0), `WildTricks.BySkill.{id}: Foe {trick.Foe} inválido`)
	end
	for _, effect in WT.FoeOrder do
		check(WT.FoeIcon[effect] ~= nil and Config.UiArt.Icons[WT.FoeIcon[effect]] ~= nil, `WildTricks: {effect} sem ícone`)
		check(WT.FoeColor[effect] ~= nil, `WildTricks: {effect} sem cor`)
	end
	for _, effect in WT.SelfOrder do
		check(Config.Classes.Effects[effect] ~= nil, `WildTricks: {effect} não é efeito de Config.Classes`)
	end
	for _, sp in Config.Species.List do
		if sp.Id ~= "Runebark" then
			check(#WT.kitFor(Config.Skills.forSpecies(sp.Id)) > 0, `espécie {sp.Id}: nenhum poder do kit em WildTricks.BySkill`)
		end
	end
	-- Dia e noite: espécies com horário existem e o período é Day ou Night.
	local dn = Config.DayNight
	check(dn.DayMinutes > 0 and dn.NightMinutes > 0, "DayNight: DayMinutes e NightMinutes precisam ser > 0")
	check(dn.NightMinutes < dn.DayMinutes, "DayNight: a noite dura menos que o dia (dono, 22/12/2026)")
	check(dn.NightStart > dn.NightEnd and dn.NightStart < 24 and dn.NightEnd >= 0, "DayNight: NightStart/NightEnd inválidos")
	for id, period in dn.Species do
		check(Config.Species.ById[id] ~= nil, `DayNight.Species: espécie {id} não existe`)
		check(period == "Day" or period == "Night", `DayNight.Species.{id}: período {period} inválido`)
	end
	return problems
end

return ConfigCheck
