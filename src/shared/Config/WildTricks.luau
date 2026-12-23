--!strict
-- Poderes dos selvagens (A6, pedido do dono em 22/12/2026). Ver docs/INIMIGOS.md.
-- O selvagem usa os poderes do kit da própria espécie (Q, R e F de Config.Skills), escolhidos ao acaso,
-- com recarga bem maior que a do jogador e numa versão selvagem: mesmo nome e ícone, efeito mais fraco.
-- Só entra o que faz sentido num bicho selvagem (dono: "debuff de fazer o bicho focar você... isso não
-- faz sentido num selvagem"): nada de Provocar, Inspirar ou de mudar quem ele mira. O resto do poder
-- (dano, cura, escudo do jogador) vira dano no seu Runan, cura nele ou um efeito simples.
-- Regras de equilíbrio:
--   * sempre avisado: ícone do poder e nome ao lado do selvagem durante o aviso;
--   * prender, atordoar ou congelar o selvagem no aviso CANCELA o poder (Controlador brilha);
--   * o poder mira o Runan que estava em campo: trocar antes de sair escapa; o escudo do Runan bloqueia;
--   * o que ele põe no SEU Runan some na troca;
--   * um de cada vez, nunca junto com o golpe avisado; o Orvalho (começo seguro) e o chefe não usam.
-- Números PROVISÓRIOS.

export type Trick = {
	Hit: number?, -- dano no seu Runan, × o golpe avisado do selvagem (Combat.WildSlamDamage × zona/nível/estrelas)
	Self: string?, -- efeito no próprio selvagem: Fortify | Thorns | Haste
	Foe: string?, -- efeito no Runan em campo do jogador: Vulnerable | Weaken | Root | Mark
	Heal: number?, -- fração da vida máxima que o selvagem recupera (em HealTicks pulsos)
	Drain: number?, -- fração do dano causado que volta como vida para o selvagem
}

local WildTricks = {}

-- Ritmo: ao acaso, com folga. Numa luta normal (15–30 s) saem de 2 a 3 poderes.
WildTricks.FirstAt = { 6, 9 } -- s depois do início da luta até o primeiro (sorteado)
WildTricks.Gap = { 8, 13 } -- s entre um poder e o próximo (sorteado)
WildTricks.CooldownMult = 2.5 -- recarga de cada poder = a do jogador × isto (o F quase nunca repete)
WildTricks.Windup = 1.1 -- s de aviso (Q e R); o golpe avisado e o revide esperam
WildTricks.HeavyWindup = 1.5 -- s de aviso do F (assinatura): mais tempo para reagir
WildTricks.RetryAfter = 7 -- s até tentar de novo quando foi interrompido
WildTricks.Duration = 5 -- s dos efeitos no selvagem
WildTricks.FoeDuration = 4 -- s dos efeitos no seu Runan (a troca limpa antes)
WildTricks.HealTicks = 4 -- a cura sai em pulsos de 1 s
WildTricks.SlamGap = 0.9 -- s de folga entre o poder e o próximo golpe avisado

-- Onde o selvagem NÃO usa poderes: zona de começo seguro e o chefe (que tem o padrão dele).
WildTricks.OffZones = { Bloom = true, Crown = true } :: { [string]: boolean }

-- Força dos efeitos (versão selvagem, abaixo dos do jogador em Config.Classes).
WildTricks.Values = {
	Fortify = 0.25, -- o selvagem leva −25% de dano
	Thorns = 0.15, -- 15% do dano dos golpes do Runan volta para ele (o Pulso do Domador não)
	Haste = 0.25, -- revide e golpe avisado 25% mais frequentes (o aviso não encurta)
	Vulnerable = 0.2, -- seu Runan leva +20% de dano
	Weaken = 0.2, -- seu Runan causa −20% de dano
	Root = 2, -- s com o ataque básico do seu Runan parado (os poderes continuam)
	Mark = 0.5, -- o próximo golpe do selvagem que acertar seu Runan causa +50% (não muda o alvo)
} :: { [string]: number }

-- Poder do repertório -> versão selvagem. Poder fora desta lista o selvagem não usa.
-- Hit de referência: o golpe avisado na criatura vale 0,6.
WildTricks.BySkill = {
	-- Q: dano simples (golpe leve)
	Strike = { Hit = 0.5 }, -- Investida
	Claws = { Hit = 0.5 }, -- Garras
	PowerShot = { Hit = 0.55 }, -- Disparo
	Volley = { Hit = 0.5 }, -- Rajada
	Fan = { Hit = 0.5 }, -- Leque
	VenomShot = { Hit = 0.45 }, -- Tiro Venenoso
	LifeSeed = { Hit = 0.35, Heal = 0.04 }, -- Semente Vital: acerta e cura um pouco
	-- R: o efeito da classe que faz sentido num selvagem (sem Provocar nem Inspirar)
	BarkSkin = { Self = "Fortify" }, -- Casca Grossa
	ThornShell = { Self = "Thorns" }, -- Casulo de Espinhos
	Bloom = { Heal = 0.1 }, -- Broto Curativo
	Harmony = { Heal = 0.05, Self = "Haste" }, -- Acorde
	PressureJet = { Hit = 0.3, Self = "Haste" }, -- Jato
	Snare = { Foe = "Root" }, -- Prisão
	ToxicCloud = { Hit = 0.2, Foe = "Weaken" }, -- Nuvem Tóxica
	HunterMark = { Foe = "Mark" }, -- Marca do Caçador
	Curse = { Foe = "Vulnerable" }, -- Maldição
	-- F: assinatura, dano forte e aviso mais longo (sem atordoar nem prender em cadeia)
	Fury = { Hit = 0.85 }, -- Fúria
	Rockfall = { Hit = 0.8 }, -- Chuva de Pedras
	GiantWeb = { Hit = 0.6, Foe = "Root" }, -- Teia Gigante
	ToxicBurst = { Hit = 0.85 }, -- Erupção Tóxica
	Garden = { Hit = 0.6, Heal = 0.05 }, -- Jardim
	Symphony = { Hit = 0.8 }, -- Sinfonia
	Tide = { Hit = 0.85 }, -- Maré
	DrainBeam = { Hit = 0.7, Drain = 0.5 }, -- Raio Drenante: o selvagem rouba vida
	Explosion = { Hit = 0.9 }, -- Explosão
	Bombard = { Hit = 0.85 }, -- Bombardeio
} :: { [string]: Trick }

-- Ordem de exibição (placa do selvagem e faixa do time).
WildTricks.SelfOrder = { "Fortify", "Thorns", "Haste" }
WildTricks.FoeOrder = { "Mark", "Root", "Vulnerable", "Weaken" }

-- Ícone de cada efeito no seu Runan (arte existente: atlas icons_6 e Lote 9).
WildTricks.FoeIcon = {
	Vulnerable = "Skill_Curse",
	Weaken = "Fx_Weaken",
	Root = "Skill_Snare",
	Mark = "Skill_HunterMark",
} :: { [string]: string }

WildTricks.FoeColor = {
	Vulnerable = Color3.fromRGB(225, 70, 90),
	Weaken = Color3.fromRGB(165, 150, 200),
	Root = Color3.fromRGB(120, 200, 90),
	Mark = Color3.fromRGB(255, 120, 60),
} :: { [string]: Color3 }

-- Poderes do kit da espécie que o selvagem usa (os que têm versão selvagem).
function WildTricks.kitFor(kit: { string }?): { string }
	local out = {}
	for _, id in kit or {} do
		if WildTricks.BySkill[id] and not table.find(out, id) then
			table.insert(out, id)
		end
	end
	return out
end

return WildTricks
