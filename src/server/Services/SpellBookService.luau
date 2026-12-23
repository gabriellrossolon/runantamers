--!strict
-- Grimório (dono, 20/12/2026): fragmentos de runa e maestria das magias.
--   * Fragmentos: cada vitória (derrotar ou domar) pode soltar um fragmento de uma magia ainda não
--     aprendida; o elemento do Runan vencido puxa a magia daquele elemento. Com todos, a Lyra decifra
--     (TamerMagic, remote Grimoire slot 0).
--   * Maestria: cada uso em luta dá XP à magia; ao subir de nível avisa (Fx "MasteryUp").
--   * Estrelas (21/12/2026): depois de aprender, os fragmentos da magia continuam caindo e pagam as
--     estrelas (Config.Spells.Stars), junto com essência, na Lyra (TamerMagic, remote Grimoire slot 3).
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

-- Estrelas da magia (1..5).
function SpellBookService.stars(player: Player, id: string): number
	return Spells.starsOf(bookOf(player), id)
end

-- Multiplicador das estrelas da magia (dano ou suporte).
function SpellBookService.starMult(player: Player, id: string): number
	return Spells.starMult(Spells.starsOf(bookOf(player), id), id)
end

-- Sorteia (ou garante, no chefe) fragmentos após uma vitória. element = elemento do Runan vencido;
-- rarity = raridade dele (mais raro solta mais fragmentos de uma vez).
-- Entram no sorteio: magias não aprendidas (até completar) e aprendidas abaixo de 5★ (para as estrelas).
function SpellBookService.rollShard(player: Player, element: string?, boss: boolean?, position: Vector3?, rarity: string?)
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
		local wanted = if book.Known[id] then Spells.nextCost(Spells.starsOf(book, id)) ~= nil and (book.Shards[id] or 0) < Cfg.Cap
			else need ~= nil and (book.Shards[id] or 0) < need
		if wanted then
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
	local count = if boss then Cfg.BossCount else (Cfg.Count[rarity or "Common"] or 1)
	local known = book.Known[chosen] == true
	local need: number
	if known then
		local cost = Spells.nextCost(Spells.starsOf(book, chosen))
		need = if cost then cost.Shards else 0
	else
		need = Cfg.Need[chosen]
	end
	local have = math.min((book.Shards[chosen] or 0) + count, if known then Cfg.Cap else need)
	book.Shards[chosen] = have
	-- O aviso (com o nome da magia traduzido) é do cliente (GrimoireController).
	SyncService.fx(player, "ShardFound", { Id = chosen, Have = have, Need = need, Position = position, Count = count, Star = known or nil })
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
