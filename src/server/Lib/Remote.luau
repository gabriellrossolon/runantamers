--!strict
-- Camada de entrada dos remotes no servidor: rate limit (token bucket) + pcall + logs agregados.
-- Uso: Remote.on("Equip", {capacity = 6, refill = 3}, function(player, id) ... end)
-- O handler recebe argumentos crus (unknown): valide tipos com Guard antes de usar.

local Players = game:GetService("Players")

local Net = require(game:GetService("ReplicatedStorage").Shared.Net)
local Log = require(game:GetService("ReplicatedStorage").Shared.Util.Log)

local log = Log.new("Remote")

type Bucket = { tokens: number, updatedAt: number }
type Limit = { capacity: number, refill: number }

local Remote = {}

local buckets: { [string]: { [Player]: Bucket } } = {}
local rejected: { [string]: number } = {}

local function consume(name: string, player: Player, limit: Limit): boolean
	local perRemote = buckets[name]
	local now = os.clock()
	local bucket = perRemote[player]
	if not bucket then
		bucket = { tokens = limit.capacity, updatedAt = now }
		perRemote[player] = bucket
	end
	bucket.tokens = math.min(limit.capacity, bucket.tokens + (now - bucket.updatedAt) * limit.refill)
	bucket.updatedAt = now
	if bucket.tokens < 1 then
		return false
	end
	bucket.tokens -= 1
	return true
end

function Remote.on(name: string, limit: Limit, handler: (Player, ...unknown) -> ())
	buckets[name] = {}
	Net.event(name).OnServerEvent:Connect(function(player: Player, ...)
		if not consume(name, player, limit) then
			rejected[name] = (rejected[name] or 0) + 1
			return
		end
		local ok, err = pcall(handler, player, ...)
		if not ok then
			log:error(`handler {name} falhou para {player.UserId}:`, err)
		end
	end)
end

function Remote.fire(name: string, player: Player, ...: any)
	Net.event(name):FireClient(player, ...)
end

function Remote.fireAll(name: string, ...: any)
	Net.event(name):FireAllClients(...)
end

Players.PlayerRemoving:Connect(function(player)
	for _, perRemote in buckets do
		perRemote[player] = nil
	end
end)

-- Log agregado de abuso (não um warning por pacote).
task.spawn(function()
	while true do
		task.wait(60)
		if next(rejected) then
			local parts = {}
			for name, count in rejected do
				table.insert(parts, `{name}={count}`)
			end
			log:warn("requisições rejeitadas por rate limit no último minuto:", table.concat(parts, " "))
			table.clear(rejected)
		end
	end
end)

return Remote
