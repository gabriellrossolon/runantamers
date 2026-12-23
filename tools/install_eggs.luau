--!strict
-- Instala os modelos do Rework dos Ovos (Meshy, 22/12/2026; GLBs em assets/props/eggs e assets/props,
-- reduzidos com tools/meshy_bake.py e enviados por Open Cloud):
--   ReplicatedStorage.Assets.Eggs.<Tipo>  (Model, PrimaryPart "Shell", pivô na base)
--   ReplicatedStorage.Assets.Props.Incubator / Nest  (Model, PrimaryPart "Body", pivô na base)
-- Rodar no Studio (Edit) pelo MCP (execute_luau). Reexecutável: substitui o que já existir.

local MODELS: { [string]: { Id: number, Normal: number, Height: number, Folder: string, Part: string } } = {
	Starter = { Id = 81022376001625, Normal = 77866777302821, Height = 3.4, Folder = "Eggs", Part = "Shell" },
	Forest = { Id = 130442632333489, Normal = 82034556146941, Height = 3.2, Folder = "Eggs", Part = "Shell" },
	Runic = { Id = 121381618068763, Normal = 85561265726939, Height = 3.4, Folder = "Eggs", Part = "Shell" },
	Ancient = { Id = 106269403864753, Normal = 96898200072785, Height = 3.7, Folder = "Eggs", Part = "Shell" },
	Sylvan = { Id = 85883863228427, Normal = 74965969151813, Height = 3.4, Folder = "Eggs", Part = "Shell" },
	Igneous = { Id = 76634130751969, Normal = 90578092955851, Height = 3.4, Folder = "Eggs", Part = "Shell" },
	Abyssal = { Id = 72513630386085, Normal = 77464026313566, Height = 3.4, Folder = "Eggs", Part = "Shell" },
	Titanic = { Id = 87618230367132, Normal = 97516222116375, Height = 3.4, Folder = "Eggs", Part = "Shell" },
	Arcane = { Id = 106612086774529, Normal = 95418246445357, Height = 3.5, Folder = "Eggs", Part = "Shell" },
	Astral = { Id = 77129108940471, Normal = 90000717924045, Height = 3.5, Folder = "Eggs", Part = "Shell" },
	Incubator = { Id = 93397497587746, Normal = 110309377445572, Height = 8.6, Folder = "Props", Part = "Body", Flat = true },
	Nest = { Id = 80707912262336, Normal = 113417269779083, Height = 1.5, Folder = "Props", Part = "Body" },
}

local InsertService = game:GetService("InsertService")
local assets = game:GetService("ReplicatedStorage"):WaitForChild("Assets")

local report = {}
for name, def in MODELS do
	local folder = assets:FindFirstChild(def.Folder) or Instance.new("Folder")
	folder.Name = def.Folder
	folder.Parent = assets
	local loaded = InsertService:LoadAsset(def.Id)
	local mesh = loaded:FindFirstChildWhichIsA("MeshPart", true)
	assert(mesh, `{name}: asset {def.Id} sem MeshPart`)
	local model = Instance.new("Model")
	model.Name = name
	local part = mesh:Clone()
	part.Name = def.Part
	part.Size = mesh.Size * (def.Height / mesh.Size.Y)
	part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery = true, false, false, false
	part.Massless = true
	part.CastShadow = true
	part.CFrame = CFrame.new(0, part.Size.Y / 2, 0)
	part.PivotOffset = CFrame.new(0, -part.Size.Y / 2, 0)
	local look = part:FindFirstChildOfClass("SurfaceAppearance") or Instance.new("SurfaceAppearance")
	if mesh.TextureID ~= "" then
		look.ColorMap = mesh.TextureID
	end
	look.NormalMap = `rbxassetid://{def.Normal}`
	look.Parent = part
	part.TextureID = ""
	-- Flat: cor direto no TextureID, sem SurfaceAppearance. A da incubadora ficou cinza no jogo
	-- (o "TexturePack" do Studio bateu limite de envio em 22/12/2026 e nunca subiu).
	if (def :: any).Flat then
		part.TextureID = look.ColorMap
		part.Color = Color3.new(1, 1, 1)
		look:Destroy()
	end
	part.Parent = model
	model.PrimaryPart = part
	model:SetAttribute("SourceAsset", def.Id)
	local old = folder:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	model.Parent = folder
	loaded:Destroy()
	table.insert(report, `{def.Folder}.{name}: {string.format("%.2f x %.2f x %.2f", part.Size.X, part.Size.Y, part.Size.Z)}`)
	task.wait()
end
table.sort(report)
return table.concat(report, "\n")
