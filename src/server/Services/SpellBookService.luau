--!strict
-- Grimório (dono, 20/12/2026): fragmentos de runa e maestria das magias.
--   * Fragmentos: cada vitória (derrotar ou domar) pode soltar um fragmento de uma magia ainda não
--     aprendida; o elemento do Runan vencido puxa a magia daquele elemento. Com todos, a Lyra decifra
--     (TamerMagic, remote Grimoire slot 0).
--   * Maestria: cada uso em luta dá XP à magia; ao subir de nível avisa (Fx "MasteryUp").
-- Números em Config.Spells.Shards / Config.Spells.Mastery (PROVISÓRIO).

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local DataService = require(script.Parent.DataService)
local SyncService = require(script.Parent.SyncService)

local Spells = Config.Spells
local SpellBookService = {}

local rng = Random.new()

local function bookOf(player: Player): any
	local data = DataService.get(player)
	return data and data.Grimoire
end

function SpellBookService.level(player: Player, id: string): number
	return Spells.levelOf(bookOf(player), id)
end

-- Sorteia (ou garante, no chefe) um fragmento após uma vitória. element = elemento do Runan vencido.
function SpellBookService.rollShard(player: Player, element: string?, boss: boolean?, position: Vector3?)
	local book = bookOf(player)
	if not book then
		return
	end
	local Cfg = Spells.Shards
	if rng:NextNumber() > (if boss then Cfg.BossChance else Cfg.Chance) then
		return
	end
	local pool, total = {}, 0
	for _, id in Spells.Order do
		local need = Cfg.Need[id]
		if need and not book.Known[id] and (book.Shards[id] or 0) < need then
			local weight = if element and Cfg.Source[id] == element then Cfg.MatchWeight else 1
			table.insert(pool, { Id = id, Weight = weight })
			total += weight
		end
	end
	if total <= 0 then
		return
	end
	local pick = rng:NextNumber() * total
	local chosen = pool[#pool].Id
	for _, entry in pool do
		pick -= entry.Weight
		if pick <= 0 then
			chosen = entry.Id
			break
		end
	end
	local need = Cfg.Need[chosen]
	local have = (book.Shards[chosen] or 0) + 1
	book.Shards[chosen] = have
	-- O aviso (com o nome da magia traduzido) é do cliente (GrimoireController).
	SyncService.fx(player, "ShardFound", { Id = chosen, Have = have, Need = need, Position = position })
	SyncService.push(player)
end

-- XP de maestria por uso em luta. Sobe quantos níveis der e avisa cada um.
function SpellBookService.addXp(player: Player, id: string, amount: number)
	local book = bookOf(player)
	if not book or not book.Known[id] or amount <= 0 then
		return
	end
	local M = Spells.Mastery
	local before = Spells.level(book.Mastery[id])
	if before >= M.Max then
		return
	end
	book.Mastery[id] = math.min((book.Mastery[id] or 0) + amount, M.Xp[M.Max])
	local after = Spells.level(book.Mastery[id])
	if after > before then
		local form = M.Forms[id] and M.Forms[id][after] ~= nil
		SyncService.fx(player, "MasteryUp", { Id = id, Level = after, Form = form or nil })
		SyncService.push(player)
	end
end

return SpellBookService
