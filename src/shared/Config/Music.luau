--!strict
-- Música (APM Music, licenciada pelo Roblox). Exploração alterna faixas; luta troca com fade.
-- Volume em 0..2 (AudioPlayer.Volume). Trocar IDs aqui sem mexer em código.

export type Track = { Id: number, Volume: number }

return {
	Explore = {
		{ Id = 1841593944, Volume = 0.35 }, -- Enchanted Kingdom a
		{ Id = 1841594035, Volume = 0.35 }, -- Mischievous Elves a
	} :: { Track },
	Battle = {
		{ Id = 1845108839, Volume = 0.4 }, -- Battle Of Wonderland
		{ Id = 1841595106, Volume = 0.4 }, -- Magic and Mayhem e
	} :: { Track },
	Fade = 1.2, -- segundos de troca
}
