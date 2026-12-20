--!strict
-- Hub + mundos por portal (GDD §3). PROVISÓRIO.
-- Cada mundo é um place do universo (PlaceId). Portal para outro place = TeleportService (só funciona
-- publicado; no Studio avisa). Se o destino estiver no mesmo place (Arrival_<Id>), teleporta local.
-- Required = PWR do time (Formulas.teamPower, o número da HUD) para entrar. PROVISÓRIO.

export type WorldDef = { Id: string, Order: number, Open: boolean, Required: number, Color: Color3, PlaceId: number? }

local rgb = Color3.fromRGB

local Worlds: { [string]: WorldDef } = {
	Hub = { Id = "Hub", Order = 0, Open = true, Required = 0, Color = rgb(150, 220, 255), PlaceId = 127521291022614 },
	Forest = { Id = "Forest", Order = 1, Open = true, Required = 0, Color = rgb(110, 230, 120), PlaceId = 95952851094736 },
	Desert = { Id = "Desert", Order = 2, Open = false, Required = 1500, Color = rgb(255, 200, 110), PlaceId = 106343848469109 },
	Volcano = { Id = "Volcano", Order = 3, Open = false, Required = 4500, Color = rgb(255, 110, 60), PlaceId = 122563404363515 },
}

-- Em qual mundo este servidor está (pelo PlaceId). Place desconhecido = "Hub".
local function current(): string
	for id, def in Worlds do
		if def.PlaceId == game.PlaceId then
			return id
		end
	end
	return "Hub"
end

return setmetatable(Worlds :: any, { __index = { current = current } }) :: typeof(Worlds) & { current: () -> string }
