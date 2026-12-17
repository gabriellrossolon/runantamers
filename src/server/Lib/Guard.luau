--!strict
-- Validação de argumentos vindos do cliente. Nunca confiar em nada recebido.

local Guard = {}

function Guard.string(value: unknown, maxLen: number): string?
	if type(value) ~= "string" or #value == 0 or #value > maxLen then
		return nil
	end
	return value
end

-- IDs de criatura são GUIDs (36 chars) gerados pelo servidor.
function Guard.creatureId(value: unknown): string?
	local s = Guard.string(value, 40)
	if s and string.match(s, "^[%w%-]+$") then
		return s
	end
	return nil
end

function Guard.oneOf(value: unknown, allowed: { string }): string?
	if type(value) ~= "string" then
		return nil
	end
	for _, v in allowed do
		if v == value then
			return v
		end
	end
	return nil
end

function Guard.finite(value: unknown): number?
	if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
		return nil
	end
	return value
end

-- HumanoidRootPart vivo do jogador, ou nil.
function Guard.root(player: Player): BasePart?
	local character = player.Character
	if not character then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return nil
	end
	return character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

return Guard
