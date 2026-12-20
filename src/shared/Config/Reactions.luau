--!strict
-- Reações Elementais (dono, 20/12/2026; exceção no MVP). Tudo PROVISÓRIO.
--   * Cada golpe com elemento (Runan, poder ou magia do Domador) põe CARGAS daquele elemento no
--     selvagem. Com Threshold cargas, ele ganha o ESTADO do elemento (States).
--   * Um golpe de elemento X num alvo com o estado S dispara a REAÇÃO (List) e consome o estado.
--   * Só nos selvagens (e no boneco de treino); chefe resiste a prender/congelar, mas sofre o resto.
-- Estados que já existiam nas skills dos Runans são reaproveitados: Raiz (Root), Veneno (Poison),
-- Lento (Chill → Slow) e Vulnerável (Crack → Vuln). Os novos: Burn, Wet, Shock e Frozen.

local Reactions = {}

-- Estado que cada elemento aplica.
Reactions.States = {
	Igneous = "Burn", -- Queimando: dano por segundo
	Abyssal = "Wet", -- Molhado: sem dano, prepara combos
	Sylvan = "Root", -- Enraizado: não anda nem revida
	Arcane = "Shock", -- Eletrizado: toma mais dano
	Void = "Poison", -- Envenenado: dano que acumula
	Astral = "Chill", -- Gélido: mais lento
	Titanic = "Crack", -- Rachado: vulnerável
} :: { [string]: string }

Reactions.Threshold = 3 -- cargas para aplicar o estado
Reactions.ChargeDecay = 5 -- s sem golpe do elemento: as cargas zeram
-- Cargas por golpe (as magias podem trocar com Defs.Charges; poderes multi-golpe dividem por golpe).
Reactions.Charge = { Basic = 0.34, Skill = 1, Spell = 1 }

-- Duração dos estados (s).
Reactions.Duration = { Burn = 5, Wet = 6, Root = 2.5, Shock = 6, Poison = 6, Chill = 5, Crack = 6 }
Reactions.PoisonStacks = 2 -- acúmulos de veneno ao aplicar Envenenado
Reactions.Burn = { Tick = 1, Fraction = 0.025 } -- dano por tick = Fraction × vida máx. do alvo
Reactions.ShockBonus = 0.10 -- Eletrizado: +10% de dano recebido
Reactions.BossScale = 0.25 -- no chefe, dano em fração da vida vale menos (vida enorme)

-- Reações. Status = estado no alvo; By = elemento do golpe que dispara.
-- Mult: multiplica o golpe; Burst: dano extra (fração da vida máx.); Hold: s sem atacar (interrompe o
-- golpe avisado leve); demais campos explicados ao lado.
Reactions.List = {
	Electrocute = { Status = "Wet", By = "Arcane", Mult = 1.25, Hold = 0.6 },
	Wildfire = { Status = "Root", By = "Igneous", Burst = 0.06, Then = "Burn" }, -- a raiz queima junto
	Steam = { Status = "Burn", By = "Abyssal", BurnLeft = 1.5 }, -- estoura a queima restante × 1,5
	Freeze = { Status = "Wet", By = "Astral", Freeze = 1.5 }, -- parado (chefe resiste)
	Shatter = { Status = "Frozen", By = "Titanic", Burst = 0.10 },
	Toxic = { Status = "Poison", By = "Igneous", PerStack = 0.02 }, -- veneno explode: fração por acúmulo
	Wither = { Status = "Root", By = "Void", PoisonDouble = true }, -- veneno dobra
} :: { [string]: any }
-- Ordem de checagem quando dois casariam (o primeiro ganha).
Reactions.Order = { "Shatter", "Electrocute", "Freeze", "Steam", "Toxic", "Wildfire", "Wither" }

return Reactions
