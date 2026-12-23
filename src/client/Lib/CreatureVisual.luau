--!strict
-- Apresentação local. A fábrica compartilhada mantém a escala de simulação
-- usada pelo servidor para calcular alcance, captura e posição de batalha.
local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Factory = require(Shared.CreatureVisual)
local Locale = require(Shared.Locale)
local Visual = {}

local VISUAL_SCALE = 1.4

-- Alturas de referência em studs, já incluindo o estágio. A chave é o modelo que
-- realmente carregou, inclusive quando falta uma evolução e ocorre fallback.
local normal: {[string]: number} = {}
local colossal: {[string]: number} = {}
-- Dono, 21/12/2026: "tão muito pequenos". Filhote +40%, Jovem e Adulto +20% sobre as alturas abaixo.
local GROW = {1.4, 1.2, 1.2}
local function line(species: string, base: {number})
	local heights = table.create(#base)
	for stage, h in base do
		heights[stage] = h * GROW[stage]
	end
	-- Uma razão para a linha inteira preserva o crescimento dos Colossos.
	local ratio = math.min(Config.Variants.SizeById.Colossal.Scale,
		Config.Runebark.Height * .70 / heights[#heights])
	for stage, height in heights do
		local key = Config.Evolution.modelName(species, stage)
		normal[key], colossal[key] = height, ratio
	end
end

line("Mossy", {1.85, 3.35, 5.25})
line("Shroom", {1.65, 2.85, 4.1})
line("Bark", {2.45, 4.25, 6.35})
line("Grumble", {3.25, 5.1, 7.35})
line("Sylvar", {2.55, 4.9, 7.1})
line("Void", {1.95, 3.4, 5.1})
line("Chime", {1.7, 3.15, 5.15})
line("Dewy", {1.35, 2.1, 3.2})
line("Eclipse", {1.8, 3.35, 5.25})
line("Loom", {1.7, 3.25, 5.5})
line("Wick", {1.8, 3.45, 5.75})
line("Bloomback", {2.35})

function Visual.fit(model: Model, sizeId: string?)
	local key = model:GetAttribute("PoseKey")
	if typeof(key) ~= "string" then return end
	local height = normal[key]
	if key == "Runebark" then
		-- Thorg tem um único porte, inclusive em prévias e na galeria.
		height = Config.Runebark.Height
	elseif height then
		local size = sizeId and Config.Variants.SizeById[sizeId]
		height *= if sizeId == "Colossal" then colossal[key] elseif size then size.Scale else 1
	else
		return
	end
	height *= VISUAL_SCALE
	local current = model:GetExtentsSize().Y
	if current > 0 and math.abs(current - height) > .0001 then
		model:ScaleTo(model:GetScale() * height / current)
	end
end

-- Guarda a referência original em caso de reentrada da mesma instância.
local original: {[Model]: Vector3} = setmetatable({}, {__mode = "k"})
function Visual.fitWorld(model: Model): Vector3
	local bounds = original[model] or model:GetExtentsSize()
	original[model] = bounds
	Visual.fit(model, model:GetAttribute("Size") :: string?)
	return bounds
end

-- As prévias sem variante também passam pelo ajuste.
function Visual.model(species: string, stage: number?): Model
	local model = Factory.model(species, stage)
	Visual.fit(model, "Normal")
	return model
end

function Visual.applyVariants(model: Model, species: string, variant: string?, size: string, effects: boolean?)
	-- Alguns rigs entram na galeria antes do cadastro de raridade e variantes.
	if Config.Species.ById[species] then
		Factory.applyVariants(model, species, variant, size, effects)
	else
		model:SetAttribute("Species", species)
		model:SetAttribute("Size", size)
	end
	Visual.fit(model, size)
end

-- A equipe pode chegar depois da montagem da galeria. Usar o mesmo registro
-- do seguidor evita depender da distância e do streaming do modelo no mundo.
local function equippedSize(data: any, species: string, stage: number): string
	local first: string? = nil
	if data then
		for _, id in ipairs(data.Equipped) do
			local rec = data.Creatures[id]
			if rec and rec.Species == species then
				if rec.Stage == stage then return rec.Size end
				first = first or rec.Size
			end
		end
	end
	return first or "Normal"
end

local galleryUpdates: {[Model]: (any) -> ()} = {}
local teamConnection: { Disconnect: (any) -> () }? = nil
local function watchTeam(model: Model, update: (any) -> ())
	local state = require(script.Parent.Parent.Controllers.StateController)
	if not teamConnection then
		teamConnection = state.Changed:Connect(function(data)
			for _, refresh in galleryUpdates do refresh(data) end
		end)
	end
	galleryUpdates[model] = update
	model.Destroying:Once(function()
		galleryUpdates[model] = nil
		if not next(galleryUpdates) and teamConnection then
			teamConnection:Disconnect()
			teamConnection = nil
		end
	end)
end

-- A galeria cria clones diretamente do catálogo, com a placa já montada.
-- O controlador chama Pose.new uma vez por clone, antes do primeiro quadro.
function Visual.fitGallery(model: Model, onResize: (() -> ())?): number
	local zone = model.Parent
	if not zone or zone.Name ~= "DevGallery" then return 0 end
	local boss = model:GetAttribute("PoseKey") == "Runebark"
	local species = model:GetAttribute("Species") :: string
	local stage = model:GetAttribute("Stage") :: number
	local size = "Normal"
	if not boss and game:GetService("Players").LocalPlayer then
		local state = require(script.Parent.Parent.Controllers.StateController)
		size = equippedSize(state.data, species, stage)
	end
	model:SetAttribute("Size", size)
	Visual.fit(model, size)
	-- A galeria usa a posição do piso como origem. Mede o topo do disco
	-- uma vez, antes de iniciar a caminhada, sem mudar o pivô da malha.
	local base = model:GetPivot().Position
	local lift = 0
	for _, pad in zone:GetChildren() do
		if pad.Name == "Pad" and pad:IsA("Part") and pad.Shape == Enum.PartType.Cylinder then
			local offset = pad.CFrame:PointToObjectSpace(base)
			if math.abs(offset.Y) < pad.Size.Y/2 and math.abs(offset.Z) < pad.Size.Z/2 then
				lift = pad.Position.Y + pad.Size.X/2 - base.Y
				break
			end
		end
	end
	local body = model.PrimaryPart
	local gui = body and body:FindFirstChildOfClass("BillboardGui")
	local title = gui and gui:FindFirstChildOfClass("TextLabel")
	local function refreshLabel()
		if title then
			title.Text = if boss then Locale.t("gallery.boss") .. " · Thorg"
				else `{Locale.t("gallery.stage." .. stage)} · {species} · {Locale.t("size." .. size)}`
		end
	end
	local function placeLabel()
		if gui then gui.StudsOffsetWorldSpace = Vector3.yAxis * (model:GetExtentsSize().Y * .5 + 1.6) end
		refreshLabel()
	end
	placeLabel()
	if title then
		local connection = Locale.Changed:Connect(refreshLabel)
		title.Destroying:Once(function() connection:Disconnect() end)
	end
	if not boss and game:GetService("Players").LocalPlayer then
		watchTeam(model, function(data)
			local nextSize = equippedSize(data, species, stage)
			if size == nextSize then return end
			size = nextSize
			model:SetAttribute("Size", size)
			Visual.fit(model, size)
			placeLabel()
			if onResize then onResize() end
		end)
	end
	return lift
end

return Visual
