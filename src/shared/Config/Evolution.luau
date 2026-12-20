--!strict
-- Evolução física (TODO item 21, MVP §decisões 19/12/2026): 3 estágios por espécie.
-- A criatura evolui sozinha ao chegar no nível do estágio, mas SÓ se o modelo dele existir em
-- ReplicatedStorage.Assets.RiggedCreatures (ou Assets.Creatures), com o nome "<Espécie>_<Estágio>",
-- ex.: "Mossy_Jovem", "Mossy_Adulto". Sem o modelo, guarda o progresso e evolui quando ele chegar.
-- Muda só modelo e tamanho (atributos, habilidades e nome continuam iguais por enquanto).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

export type Stage = { Id: string, Level: number, Scale: number }

local Evolution = {}

-- PROVISÓRIO: Scale multiplica o tamanho (Pequeno/Normal/Grande) por cima do modelo novo.
Evolution.Stages = {
	{ Id = "Filhote", Level = 1, Scale = 1 },
	{ Id = "Jovem", Level = 15, Scale = 1.12 },
	{ Id = "Adulto", Level = 30, Scale = 1.25 },
} :: { Stage }

function Evolution.clamp(stage: any): number
	local n = tonumber(stage)
	if not n or n ~= n then
		return 1
	end
	return math.clamp(math.floor(n), 1, #Evolution.Stages)
end

-- Nome do modelo do estágio (o 1º é o próprio nome da espécie).
function Evolution.modelName(speciesId: string, stage: number): string
	if stage <= 1 then
		return speciesId
	end
	return `{speciesId}_{Evolution.Stages[stage].Id}`
end

-- O modelo do estágio já foi enviado?
function Evolution.hasModel(speciesId: string, stage: number): boolean
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	if not assets then
		return false
	end
	local name = Evolution.modelName(speciesId, stage)
	for _, folderName in { "RiggedCreatures", "Creatures" } do
		local folder = assets:FindFirstChild(folderName)
		local m = folder and folder:FindFirstChild(name)
		if m and m:IsA("Model") and m.PrimaryPart then
			return true
		end
	end
	return false
end

-- Estágio que a criatura deve ter agora: sobe em ordem enquanto tiver nível e modelo. Nunca desce.
function Evolution.target(speciesId: string, level: number, stage: number): number
	local s = Evolution.clamp(stage)
	while s < #Evolution.Stages and level >= Evolution.Stages[s + 1].Level and Evolution.hasModel(speciesId, s + 1) do
		s += 1
	end
	return s
end

-- Espécie pode evoluir (tem ao menos o modelo do Jovem)? Para a ficha/bestiário.
function Evolution.available(speciesId: string): boolean
	return Evolution.hasModel(speciesId, 2)
end

return Evolution
