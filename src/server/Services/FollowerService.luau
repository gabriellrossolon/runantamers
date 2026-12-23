--!strict
-- As criaturas equipadas acompanham o dono pelo mapa (para os outros verem o que ele tem).
-- Servidor só cria os modelos (ancorados) com atributos; cada cliente anima a fila atrás do
-- dono (WorldFxController). A produção é calculada no EconomyService, independente disso.
-- Modelos ficam Persistent: o servidor nunca os move, então o streaming por posição falharia.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Formulas = require(Shared.Util.Formulas)
local CreatureFactory = require(script.Parent.Parent.Lib.CreatureFactory)
local DataService = require(script.Parent.DataService)

local FollowerService = {}

local TAG = "FollowerCreature"

local root: Folder

local function folderFor(player: Player): Folder
	local name = tostring(player.UserId)
	local folder = root:FindFirstChild(name) :: Folder?
	if not folder then
		local f = Instance.new("Folder")
		f.Name = name
		f.Parent = root
		folder = f
	end
	return folder :: Folder
end

local function startPosition(player: Player, index: number): Vector3
	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local base = if hrp then hrp.Position else Vector3.new(0, 1, 14)
	return base + Vector3.new(0, -2, 4 + index * 4)
end

function FollowerService.refresh(player: Player)
	local data = DataService.get(player)
	if not data or not player.Parent then
		return
	end
	local folder = folderFor(player)
	local wanted: { [string]: number } = {}
	for i, id in data.Equipped do
		wanted[id] = i
	end
	for _, model in folder:GetChildren() do
		local id = model:GetAttribute("CreatureId") :: string?
		if not id or not wanted[id] then
			model:Destroy()
		else
			model:SetAttribute("Index", wanted[id])
			wanted[id] = nil
		end
	end
	for id, index in wanted do
		local rec = data.Creatures[id]
		local species = rec and Config.Species.ById[rec.Species]
		if rec and species then
			local model = CreatureFactory.build(rec.Species, rec.Element, rec.Size, rec.Stage)
			model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
			model:SetAttribute("CreatureId", id)
			model:SetAttribute("OwnerUserId", player.UserId)
			model:SetAttribute("Index", index)
			model:SetAttribute("Species", rec.Species)
			model:SetAttribute("Stage", Config.Evolution.clamp(rec.Stage)) -- estilo de combate por fase (Config/CombatStyles)
			model:SetAttribute("Size", rec.Size)
			model:SetAttribute("Level", rec.Level or 1)
			model:SetAttribute("Stars", rec.Stars or 1)
			model:SetAttribute("Spd", Formulas.spdMult(rec)) -- SPD: passo do seguidor (cliente)
			-- Vida na placa (a barra aparece em cima do companheiro, para todos verem a luta).
			local TeamService = require(script.Parent.TeamService) :: any
			model:SetAttribute("MaxHP", TeamService.maxHp(player, rec))
			model:SetAttribute("HP", math.ceil(TeamService.hp(player, id)))
			model:PivotTo(CFrame.new(startPosition(player, index)))
			CollectionService:AddTag(model, TAG)
			model.Parent = folder
		end
	end
end

-- Nível mudou (TeamService.grantXp): a etiqueta do companheiro acompanha.
function FollowerService.setLevel(player: Player, id: string, level: number)
	for _, model in folderFor(player):GetChildren() do
		if model:GetAttribute("CreatureId") == id then
			model:SetAttribute("Level", level)
		end
	end
end

-- Evoluiu: troca o modelo do companheiro (o novo nasce no lugar do antigo).
function FollowerService.rebuild(player: Player, id: string)
	local folder = root and root:FindFirstChild(tostring(player.UserId))
	local at: CFrame? = nil
	if folder then
		for _, model in folder:GetChildren() do
			if model:GetAttribute("CreatureId") == id then
				at = (model :: Model):GetPivot()
				model:Destroy()
			end
		end
	end
	FollowerService.refresh(player)
	if at and folder then
		for _, model in folder:GetChildren() do
			if model:GetAttribute("CreatureId") == id then
				(model :: Model):PivotTo(at)
			end
		end
	end
end

-- Estrelas mudaram (fusão): a placa e a aura do companheiro acompanham.
function FollowerService.setStars(player: Player, id: string, stars: number)
	for _, model in folderFor(player):GetChildren() do
		if model:GetAttribute("CreatureId") == id then
			model:SetAttribute("Stars", stars)
		end
	end
end

-- Vida mudou (TeamService): a barra em cima do companheiro acompanha.
function FollowerService.setHp(player: Player, id: string, hp: number, max: number)
	local folder = root and root:FindFirstChild(tostring(player.UserId))
	if not folder then
		return
	end
	for _, model in folder:GetChildren() do
		if model:GetAttribute("CreatureId") == id then
			model:SetAttribute("MaxHP", max)
			model:SetAttribute("HP", math.ceil(hp))
		end
	end
end

function FollowerService.Init()
	local existing = workspace:FindFirstChild("Followers")
	if existing then
		existing:Destroy()
	end
	root = Instance.new("Folder")
	root.Name = "Followers"
	root.Parent = workspace
end

function FollowerService.Start()
	DataService.onLoaded(function(player)
		FollowerService.refresh(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		local folder = root:FindFirstChild(tostring(player.UserId))
		if folder then
			folder:Destroy()
		end
	end)
end

return FollowerService
