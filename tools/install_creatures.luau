--!strict
-- Instala os rigs enviados (assets/creatures/rigged/<Nome>.glb -> Open Cloud) em
-- ReplicatedStorage.Assets.RiggedCreatures.<Nome>, no formato que CreatureVisual/CreaturePose esperam:
-- Model <Nome>, PrimaryPart "Body" (MeshPart), SurfaceAppearance com a textura, PoseRoot + ossos escalados,
-- pivô na base, frente -Z. Rodar no Studio (Edit) pelo MCP (execute_luau) ou na barra de comando.
-- O que já existir com o mesmo nome vai para ServerStorage.CreatureBackup (não apaga nada).
--
-- Thorg (chefe) instala como "Runebark": o Id da espécie segue o mesmo (save, configs); só o modelo muda.

-- Nome no jogo -> asset id do GLB rigado (upload de 21/12/2026; 15 refeitos na revisão de ossos do mesmo dia, com tools/rig_check.py).
local IDS: { [string]: number } = {
	Bark = 130630550195758, Bark_Jovem = 79781782848049, Bark_Adulto = 71840508406530, -- 21/12: tools/meshy_bake.py (teste de qualidade)
	Mossy_Jovem = 84679654869297, Mossy_Adulto = 72577067118822,
	Grumble_Jovem = 102807232328408, Grumble_Adulto = 80481554258409,
	Shroom_Jovem = 122753733413510, Shroom_Adulto = 75488803270865,
	Sylvar_Jovem = 100708343319336,
	Void_Jovem = 111204140150495, Void_Adulto = 72368353424004,
	Thorg = 138724655476242,
	Chime = 127424576230210, Chime_Jovem = 138780552824618, Chime_Adulto = 71695668223794,
	Dewy = 138407306674990, Dewy_Jovem = 129513048804807, Dewy_Adulto = 127645171512996,
	Eclipse = 76924235238756, Eclipse_Jovem = 101365876425507, Eclipse_Adulto = 80623003145320,
	Loom = 105147027757484, Loom_Jovem = 118211221593034, Loom_Adulto = 114474828929252,
	Wick = 92455623063423, Wick_Jovem = 92341296813741, Wick_Adulto = 85341498394782,
}

-- Altura em studs ANTES da escala do estágio (Config/Evolution: Jovem x1,12, Adulto x1,25) e do tamanho.
-- PROVISÓRIO: ajustar no teste. Referência dos atuais: Mossy 3,9 · Shroom 4,9 · Bark 5,5 · Grumble 7,1 ·
-- Sylvar 5,8 · Void 4 · Bloomback 3. Bichos compridos (lagarto, cervo) têm altura menor que o comprimento.
local HEIGHT: { [string]: number } = {
	Bark = 5.5, Bark_Jovem = 5.6, Bark_Adulto = 6.2,
	Mossy_Jovem = 4.3, Mossy_Adulto = 5,
	Grumble_Jovem = 7, Grumble_Adulto = 7.4,
	Shroom_Jovem = 4.8, Shroom_Adulto = 5.6,
	Sylvar_Jovem = 6.2,
	Void_Jovem = 4.4, Void_Adulto = 4.8,
	Chime = 3.2, Chime_Jovem = 3.8, Chime_Adulto = 4.4,
	Dewy = 3, Dewy_Jovem = 2.1, Dewy_Adulto = 2.4,
	Eclipse = 3.2, Eclipse_Jovem = 4.4, Eclipse_Adulto = 5,
	Loom = 3, Loom_Jovem = 3.6, Loom_Adulto = 4.8,
	Wick = 3, Wick_Jovem = 4.2, Wick_Adulto = 5.2,
	Thorg = 4.4, -- o chefe é reescalado para Config.Runebark.Height ao nascer
}

local RENAME: { [string]: string } = { Thorg = "Runebark" }

-- Mapas extras do tools/meshy_bake.py (relevo e rugosidade; o upload de Model só traz a cor).
-- Teste de qualidade no Bark (21/12/2026). Image ids.
local MAPS: { [string]: { Normal: number, Rough: number } } = {
	Bark = { Normal = 111428503676812, Rough = 82232153763639 },
	Bark_Jovem = { Normal = 102359333373980, Rough = 81244371784718 },
	Bark_Adulto = { Normal = 131080751708995, Rough = 71633268168212 },
}

-- Reinstalar só alguns: { Mossy_Jovem = true, ... }. nil = todos.
local ONLY: { [string]: boolean }? = nil

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local InsertService = game:GetService("InsertService")

local assets = ReplicatedStorage:WaitForChild("Assets")
local folder = assets:FindFirstChild("RiggedCreatures") or Instance.new("Folder")
folder.Name = "RiggedCreatures"
folder.Parent = assets
local backup = ServerStorage:FindFirstChild("CreatureBackup") or Instance.new("Folder")
backup.Name = "CreatureBackup"
backup.Parent = ServerStorage

local report = {}
local count = 0
for source, id in IDS do
	if ONLY and not ONLY[source] then
		continue
	end
	local name = RENAME[source] or source
	local height = assert(HEIGHT[source], `sem altura: {source}`)
	local loaded = InsertService:LoadAsset(id)
	local mesh = loaded:FindFirstChildWhichIsA("MeshPart", true)
	assert(mesh, `{source}: asset {id} sem MeshPart`)
	local root = mesh:FindFirstChild("PoseRoot")
	assert(root and root:FindFirstChild("Crown"), `{source}: sem PoseRoot/Crown (rig não veio)`)

	local model = Instance.new("Model")
	model.Name = name
	local body = mesh:Clone()
	body.Name = "Body"
	local scale = height / mesh.Size.Y
	body.Size = mesh.Size * scale
	for _, bone in body:GetDescendants() do
		if bone:IsA("Bone") then
			bone.Position *= scale
		end
	end
	body.Anchored, body.CanCollide, body.CanTouch, body.CanQuery = true, false, false, true
	body.Massless = true
	body.CFrame = CFrame.new(0, body.Size.Y / 2, 0)
	body.PivotOffset = CFrame.new(0, -body.Size.Y / 2, 0)
	-- Textura do GLB -> SurfaceAppearance (variantes trocam/tingem: CreatureVisual.applyVariants).
	local look = body:FindFirstChildOfClass("SurfaceAppearance") or Instance.new("SurfaceAppearance")
	if mesh.TextureID ~= "" then
		look.ColorMap = mesh.TextureID
	end
	local maps = MAPS[source]
	if maps then
		look.NormalMap = `rbxassetid://{maps.Normal}`
		look.RoughnessMap = `rbxassetid://{maps.Rough}`
	end
	look.AlphaMode = Enum.AlphaMode.Overlay
	look.Parent = body
	body.TextureID = ""
	body.Parent = model
	model.PrimaryPart = body
	model:SetAttribute("RigAsset", id)
	model:SetAttribute("RigSource", source)

	local old = folder:FindFirstChild(name)
	if old then
		-- Guarda só o original (o primeiro backup); reinstalar não apaga o modelo antigo de verdade.
		if backup:FindFirstChild(name) then
			old:Destroy()
		else
			old.Parent = backup
		end
	end
	model.Parent = folder
	loaded:Destroy()

	local bones = {}
	for _, b in root:GetChildren() do
		table.insert(bones, b.Name)
	end
	table.insert(report, `{name}: {string.format("%.2f x %.2f x %.2f", body.Size.X, body.Size.Y, body.Size.Z)} [{table.concat(bones, ",")}]`)
	count += 1
	if count % 4 == 0 then
		task.wait()
	end
end
table.sort(report)
return table.concat(report, "\n")
