--!strict
-- Coleta de comida no mundo (GDD §4). Plantas do mapa (Config.Food.Forage.Sources, por nome do
-- modelo) ganham um ponto de colheita (ProximityPrompt). Colheita é pessoal: recarga por jogador
-- e por planta; o servidor sorteia a qualidade e entrega a comida. Visual dos frutos é do cliente.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Formulas = require(Shared.Util.Formulas)
local Guard = require(script.Parent.Parent.Lib.Guard)
local SyncService = require(script.Parent.SyncService)
local EconomyService = require(script.Parent.EconomyService)

local ForageService = {}

local Cfg = Config.Food.Forage
local spots: { [string]: { Part: BasePart, Type: string } } = {}
local cooldowns: { [Player]: { [string]: number } } = {}
local rng = Random.new()

local function now(): number
	return workspace:GetServerTimeNow()
end

local function harvest(player: Player, id: string)
	local spot = spots[id]
	local root = Guard.root(player)
	if not spot or not root then
		return
	end
	if (root.Position - spot.Part.Position).Magnitude > Cfg.MaxDistance then
		return
	end
	local mine = cooldowns[player]
	if not mine then
		mine = {}
		cooldowns[player] = mine
	end
	local t = now()
	if (mine[id] or 0) > t then
		SyncService.notify(player, "n.forageGrowing", nil, "info")
		return
	end
	local q = Formulas.pickWeighted(Cfg.Quality, function(e)
		return e.Weight
	end, rng:NextNumber()).Q
	local foodId = spot.Type .. q
	local amount = rng:NextInteger(1, Cfg.MaxAmount)
	local got = EconomyService.grantFood(player, foodId, amount)
	if got <= 0 then
		SyncService.notify(player, "n.foodFull", nil, "error")
		return
	end
	mine[id] = t + Cfg.Cooldown
	SyncService.fx(player, "Foraged", { Id = id, FoodId = foodId, Amount = got, ReadyAt = mine[id], Position = spot.Part.Position })
	SyncService.fxAll("BushRustle", { Id = id, UserId = player.UserId })
end

local function register(model: Model, foodType: string)
	local cf, size = model:GetBoundingBox()
	local id = `F{#CollectionService:GetTagged("ForageSpot") + 1}`
	local part = Instance.new("Part")
	part.Name = id
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.new(1, 1, 1)
	part.CFrame = CFrame.new(cf.Position + Vector3.new(0, size.Y / 2 + 0.5, 0))
	part:SetAttribute("ForageId", id)
	part:SetAttribute("FoodType", foodType)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ForagePrompt"
	prompt.ActionText = "prompt.forage"
	prompt.HoldDuration = 0.35
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt:SetAttribute("Kind", "Forage")
	prompt:SetAttribute("LocKey", "prompt.forage")
	prompt.Triggered:Connect(function(player)
		harvest(player, id)
	end)
	prompt.Parent = part
	CollectionService:AddTag(part, "ForageSpot")
	part.Parent = workspace:FindFirstChild("Forage")
	spots[id] = { Part = part, Type = foodType }
end

function ForageService.Start()
	if not Config.Food.Forage.Enabled then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "Forage"
	folder.Parent = workspace
	local biomes = workspace:WaitForChild("World"):FindFirstChild("Biomes")
	for _, biome in (if biomes then biomes:GetChildren() else {}) do
		if Formulas.isBiomeOpen(biome.Name) then
			for _, d in biome:GetDescendants() do
				local foodType = d:IsA("Model") and Cfg.Sources[d.Name]
				if foodType then
					register(d :: Model, foodType)
				end
			end
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		cooldowns[player] = nil
	end)
end

return ForageService
