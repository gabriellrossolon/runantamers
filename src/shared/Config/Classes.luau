--!strict
-- Classes dos Runans e efeitos de equipe (tarefa A1 do dono, 22/12/2026). Ver docs/CLASSES.md.
-- A classe é só a FUNÇÃO principal da espécie no combate: não tem nível, equipamento nem bônus
-- próprio. A identidade vem dos atributos (Config/Attributes) e do kit (Config/Skills), que usa os
-- efeitos abaixo. Independente de elemento, raridade e estilo de combate.
-- Uma classe por espécie (dono, 22/12/2026). Segunda classe por evolução fica para depois (POS_MVP).

local Classes = {}

export type ClassDef = { Id: string, Order: number, Color: Color3, Icon: string }

Classes.List = {
	{ Id = "Guardian", Order = 1, Color = Color3.fromRGB(70, 140, 235), Icon = "Class_Guardian" },
	{ Id = "Assault", Order = 2, Color = Color3.fromRGB(225, 70, 60), Icon = "Class_Assault" },
	{ Id = "Support", Order = 3, Color = Color3.fromRGB(85, 190, 80), Icon = "Class_Support" },
	{ Id = "Controller", Order = 4, Color = Color3.fromRGB(160, 90, 230), Icon = "Class_Controller" },
	{ Id = "Duelist", Order = 5, Color = Color3.fromRGB(240, 150, 45), Icon = "Class_Duelist" },
} :: { ClassDef }

Classes.ById = {} :: { [string]: ClassDef }
for _, c in Classes.List do
	Classes.ById[c.Id] = c
end

-- Classe de cada espécie, escolhida pelo tema do bicho (dono, 22/12/2026).
Classes.BySpecies = {
	Mossy = "Support", Chime = "Support",
	Bark = "Guardian", Bloomback = "Guardian", Runebark = "Guardian",
	Shroom = "Controller", Grumble = "Controller", Loom = "Controller",
	Dewy = "Duelist", Sylvar = "Duelist",
	Wick = "Assault", Eclipse = "Assault", Void = "Assault",
} :: { [string]: string }

function Classes.of(speciesId: string): ClassDef?
	local id = Classes.BySpecies[speciesId]
	return if id then Classes.ById[id] else nil
end

-- Efeitos novos. Side = "Team" (lado do Domador: vale para quem estiver em campo e continua depois da
-- troca; pensado para valer para o grupo no cooperativo) ou "Wild" (no selvagem).
-- Regra de acumulação (igual para todos): efeito igual NÃO soma. Aplicar de novo só renova a duração
-- (fica a mais longa), até MaxDuration. Efeitos diferentes valem juntos. Os valores não dependem da
-- raridade de quem aplica: o Fortalecer de um Mossy Comum vale o mesmo que o de um Lendário.
-- Números PROVISÓRIOS.
Classes.Effects = {
	Fortify = { Side = "Team", Value = 0.3, Color = Color3.fromRGB(255, 200, 70) }, -- −30% de dano recebido (Runan e Domador)
	Empower = { Side = "Team", Value = 0.25, Color = Color3.fromRGB(255, 95, 70) }, -- +25% de dano dos Runans
	Haste = { Side = "Team", Value = 0.3, Color = Color3.fromRGB(70, 225, 235) }, -- ataque básico 30% mais rápido
	Thorns = { Side = "Team", Value = 0.35, Color = Color3.fromRGB(110, 215, 80) }, -- devolve 35% do dano que o Runan leva
	Inspire = { Side = "Team", Value = 0.5, Color = Color3.fromRGB(240, 90, 220) }, -- quem entra na troca vem com as recargas pela metade
	Weaken = { Side = "Wild", Value = 0.25, Color = Color3.fromRGB(165, 150, 200) }, -- o selvagem causa −25% de dano
	Stun = { Side = "Wild", Value = 0, Color = Color3.fromRGB(255, 225, 80) }, -- travado; corta até o golpe pesado
	Taunt = { Side = "Wild", Value = 0, Color = Color3.fromRGB(80, 130, 255) }, -- só mira o Runan em campo, nunca o Domador
} :: { [string]: { Side: string, Value: number, Color: Color3 } }

-- Ordem de exibição (HUD do time e placa do selvagem).
Classes.TeamOrder = { "Fortify", "Empower", "Haste", "Thorns", "Inspire" }
Classes.WildOrder = { "Stun", "Taunt", "Weaken" }

Classes.MaxDuration = 12 -- teto de qualquer efeito novo, em segundos

-- Regra de acumulação: devolve o novo fim do efeito (current = fim atual, t = agora).
-- Não soma tempo: fica o fim mais distante entre o atual e o novo, nunca além de t + MaxDuration.
function Classes.renew(current: number, t: number, seconds: number): number
	return math.max(current, t + math.min(seconds, Classes.MaxDuration))
end
Classes.StunMax = 1.5 -- o atordoamento nunca passa disto
Classes.InspireSwap = 0.5 -- Inspirar também corta pela metade a espera da troca, ao ser aplicado

return Classes
