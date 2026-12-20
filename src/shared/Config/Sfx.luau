--!strict
-- Efeitos sonoros (Creator Store, gratuitos). Trocar IDs aqui sem mexer em código.
-- Volume em 0..2 (AudioPlayer.Volume). PitchJitter = variação aleatória para não cansar.

export type SfxDef = { Id: number, Volume: number, PitchJitter: number? }

local Sfx: { [string]: SfxDef } = {
	UiClick = { Id = 90131163815841, Volume = 0.6, PitchJitter = 0.06 },
	Voice = { Id = 103160271338187, Volume = 0.32 }, -- bip 8-bit das falas (tools/voice_blip.py); tom por NPC no cliente
	UiHover = { Id = 88442833509532, Volume = 0.35, PitchJitter = 0.1 },
	PanelOpen = { Id = 9126229255, Volume = 0.35 },
	PanelClose = { Id = 9126228631, Volume = 0.3 },
	CaptureStart = { Id = 9125807267, Volume = 0.6 },
	CaptureHit = { Id = 82806802936489, Volume = 0.8, PitchJitter = 0.04 },
	CaptureMiss = { Id = 123430321654900, Volume = 0.7 },
	CaptureSuccess = { Id = 97672850488180, Volume = 0.9 },
	CaptureFail = { Id = 9126228629, Volume = 0.6 },
	RareReveal = { Id = 76947328391909, Volume = 0.9 },
	Collect = { Id = 135483737426662, Volume = 0.8, PitchJitter = 0.05 },
	CollectBig = { Id = 1169806635, Volume = 0.8 },
	Purchase = { Id = 125668431395078, Volume = 0.8 },
	LevelUp = { Id = 91714740388595, Volume = 1 },
	Equip = { Id = 74118448701278, Volume = 0.8, PitchJitter = 0.08 },
	Unequip = { Id = 17521310399, Volume = 0.6, PitchJitter = 0.08 },
	Notify = { Id = 99980076888596, Volume = 0.5 },
	Error = { Id = 130797979393064, Volume = 0.5 },
	Sparkle = { Id = 78601008552434, Volume = 0.5, PitchJitter = 0.1 },
	Fanfare = { Id = 4757565956, Volume = 0.8 },
	Sprint = { Id = 9126229409, Volume = 0.45, PitchJitter = 0.08 },
	LassoThrow = { Id = 9126229488, Volume = 0.7, PitchJitter = 0.05 },
	Roar = { Id = 9113980319, Volume = 0.55, PitchJitter = 0.12 }, -- ProSoundEffects (pitch alto = bicho pequeno)
	Foliage = { Id = 9114518077, Volume = 0.6, PitchJitter = 0.1 }, -- ProSoundEffects
	Chomp = { Id = 137096768206416, Volume = 0.8, PitchJitter = 0.12 },
	Hit = { Id = 84911417612526, Volume = 0.6, PitchJitter = 0.15 },
	DodgeWhoosh = { Id = 111254855668531, Volume = 0.7, PitchJitter = 0.08 }, -- "cloth fast whoosh"
	DodgeLand = { Id = 9113481839, Volume = 0.35, PitchJitter = 0.1 }, -- ProSoundEffects body fall
	EggCrack = { Id = 9113959343, Volume = 0.9, PitchJitter = 0.08 }, -- ProSoundEffects
	EggRise = { Id = 9043344379, Volume = 0.7 }, -- APM: ruído reverso que sobe até a explosão
	EggShimmer = { Id = 9125635667, Volume = 0.6 }, -- ProSoundEffects: sininhos mágicos
	EggReveal = { Id = 9048757954, Volume = 0.8 }, -- APM "White Owl" (sinos e piano)
}

return Sfx
