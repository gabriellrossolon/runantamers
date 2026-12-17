--!strict
-- As criaturas equipadas acompanham o dono pelo mapa (para os outros verem o que ele tem).
-- Servidor só cria os modelos (ancorados) com atributos; cada cliente anima a fila atrás do
-- dono (WorldFxController). A produção é calculada no EconomyService, independente disso.
-- Modelos ficam Persistent: o servidor nunca os move, então o streaming por posição falharia.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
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
			local model = CreatureFactory.build(rec.Species, rec.Mutation, rec.Size)
			model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
			model:SetAttribute("CreatureId", id)
			model:SetAttribute("OwnerUserId", player.UserId)
			model:SetAttribute("Index", index)
			model:SetAttribute("Species", rec.Species)
			model:SetAttribute("Rarity", species.Rarity)
			model:SetAttribute("Mutation", rec.Mutation)
			model:SetAttribute("Size", rec.Size)
			model:PivotTo(CFrame.new(startPosition(player, index)))
			CollectionService:AddTag(model, TAG)
			model.Parent = folder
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
