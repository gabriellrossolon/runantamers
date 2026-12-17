--!strict
-- Mutações e tamanhos (GDD §7). Multiplicadores do GDD; pesos de sorteio PROVISÓRIOS.

export type MutationDef = {
	Id: string,
	Multiplier: number,
	Weight: number,
	Color: Color3?, -- cor que substitui o corpo (nil = cor da espécie)
	Material: Enum.Material?,
	Sparkles: boolean,
	UiColor: Color3,
}

export type SizeDef = { Id: string, Multiplier: number, Scale: number, Weight: number }

local rgb = Color3.fromRGB

local Mutations: { MutationDef } = {
	{ Id = "Normal", Multiplier = 1, Weight = 900, Sparkles = false, UiColor = rgb(220, 220, 220) },
	{ Id = "Golden", Multiplier = 2, Weight = 60, Color = rgb(255, 200, 50), Material = Enum.Material.Foil, Sparkles = true, UiColor = rgb(255, 205, 60) },
	{ Id = "Crystal", Multiplier = 3, Weight = 25, Color = rgb(150, 230, 255), Material = Enum.Material.Glass, Sparkles = true, UiColor = rgb(150, 230, 255) },
	{ Id = "Shadow", Multiplier = 5, Weight = 10, Color = rgb(40, 30, 60), Material = Enum.Material.SmoothPlastic, Sparkles = true, UiColor = rgb(150, 110, 220) },
	{ Id = "Prismatic", Multiplier = 8, Weight = 4, Color = rgb(255, 120, 230), Material = Enum.Material.Neon, Sparkles = true, UiColor = rgb(255, 130, 235) },
	{ Id = "Celestial", Multiplier = 10, Weight = 1, Color = rgb(255, 250, 220), Material = Enum.Material.Neon, Sparkles = true, UiColor = rgb(255, 250, 200) },
}

-- Três tamanhos (GDD §11): Pequeno, Normal e Colosso. Valores PROVISÓRIOS (BALANCEAMENTO §6).
local Sizes: { SizeDef } = {
	{ Id = "Small", Multiplier = 0.8, Scale = 0.75, Weight = 150 },
	{ Id = "Normal", Multiplier = 1, Scale = 1, Weight = 760 },
	{ Id = "Colossal", Multiplier = 2, Scale = 1.8, Weight = 90 },
}

local MutationById: { [string]: MutationDef } = {}
for _, m in Mutations do
	MutationById[m.Id] = m
end
local SizeById: { [string]: SizeDef } = {}
for _, s in Sizes do
	SizeById[s.Id] = s
end

return {
	Mutations = Mutations,
	Sizes = Sizes,
	MutationById = MutationById,
	SizeById = SizeById,
}
