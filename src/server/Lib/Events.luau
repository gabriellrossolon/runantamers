--!strict
-- Eventos de jogo do servidor (ARCHITECTURE.md §8): fatos JÁ confirmados pelo serviço responsável.
-- Quem só reage (bestiário, estatísticas, missões, analytics, notificações) escuta aqui em vez de ser
-- chamado direto, sem acoplar ao sistema de origem. Operações críticas (dar criatura, cobrar ouro)
-- continuam dentro do serviço dono; o evento sai só depois que deram certo.

local Signal = require(game:GetService("ReplicatedStorage").Shared.Util.Signal)

return {
	-- (player, creatureId, species, variant?, size, isNewSpecies)
	CreatureCaptured = Signal.new() :: Signal.Signal<Player, string, string, string, string, boolean>,
	-- (player, species, rarity, goldReward)
	CreatureDefeated = Signal.new() :: Signal.Signal<Player, string, string, number>,
	-- (player, creatureId, species, goldReceived)
	CreatureSold = Signal.new() :: Signal.Signal<Player, string, string, number>,
	-- (player, spawnId, fighterCreatureId)
	BattleStarted = Signal.new() :: Signal.Signal<Player, string, string>,
	-- (player, spawnId, reason)  reason: Lost | Leash | Fled | Switched | Silent (Silent = derrotar/domar, sem aviso)
	BattleEnded = Signal.new() :: Signal.Signal<Player, string, string>,
	-- (player, spawnId, result)  result: Success | Fail | Leash | Timeout | Cancelled | NoFood | InventoryFull
	CaptureEnded = Signal.new() :: Signal.Signal<Player, string, string>,
	-- (player, newGold, delta)
	GoldChanged = Signal.new() :: Signal.Signal<Player, number, number>,
	-- (player, creatureId) / (player, creatureId)
	CreatureEquipped = Signal.new() :: Signal.Signal<Player, string>,
	CreatureUnequipped = Signal.new() :: Signal.Signal<Player, string>,
	-- (player, worldId)
	WorldEntered = Signal.new() :: Signal.Signal<Player, string>,
}
