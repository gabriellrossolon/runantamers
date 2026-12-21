--!strict
-- Música original do Runan Tamers (tools/music/runan_music.py), toda em loop perfeito.
-- NÃO usar faixas licenciadas da biblioteca do Roblox (APM): geram Content ID em vídeos de gameplay.
-- Volume em 0..2 (AudioPlayer.Volume). Trocar IDs aqui sem mexer em código.

export type Track = { Id: number, Volume: number }

return {
	Explore = {
		{ Id = 85075533000504, Volume = 0.35 }, -- Floresta dos Runans
		{ Id = 132997302033545, Volume = 0.35 }, -- Trilha Travessa
	} :: { Track },
	Battle = {
		{ Id = 90112531275185, Volume = 0.4 }, -- Duelo Runan
		{ Id = 123703997616240, Volume = 0.4 }, -- Fúria Selvagem
	} :: { Track },
	Fade = 1.2, -- segundos de troca
	ExploreLoops = 2, -- voltas de uma faixa de exploração antes de trocar para a próxima
}
