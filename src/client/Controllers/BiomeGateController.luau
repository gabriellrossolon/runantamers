--!strict
-- Barreiras dos biomas (só visual/colisão local). A trava real é do servidor: CombatService recusa lutar
-- em bioma fechado (Formulas.isBiomeOpen). Biomas fechados (Config.Biomes.Open = false) mostram
-- parede + placa "🔒 Deserto — em breve" (chegam como mundos na E2/E3). Se um bioma abrir com o jogo
-- rodando, a parede some com explosão, som e aviso.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Locale = require(Shared.Locale)
local Formulas = require(Shared.Util.Formulas)
local Theme = require(script.Parent.Parent.UI.Theme)
local Juice = require(script.Parent.Parent.Lib.Juice)
local Audio = require(script.Parent.Parent.Lib.Audio)
local StateController = require(script.Parent.StateController)
local NotifyController = require(script.Parent.NotifyController)

local BiomeGateController = {}

type Gate = { Biome: string, Walls: { BasePart }, Signs: { BillboardGui }, Open: boolean? }
local gates: { Gate } = {}

local function makeSign(wall: BasePart, biomeId: string): BillboardGui
	local bb = Instance.new("BillboardGui")
	bb.Name = "LockSign"
	bb.Size = UDim2.fromOffset(260, 90)
	bb.StudsOffset = Vector3.new(0, -wall.Size.Y / 2 + 8, 0)
	bb.MaxDistance = 140
	bb.LightInfluence = 0
	bb.AlwaysOnTop = false
	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(30, 26, 48)
	bg.BackgroundTransparency = 0.15
	bg.Parent = bb
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 14)
	corner.Parent = bg
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(255, 200, 90)
	stroke.Thickness = 3
	stroke.Parent = bg
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(1, -16, 1, -10)
	label.Position = UDim2.fromOffset(8, 5)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(255, 240, 200)
	label.Text = `🔒 {Locale.t("biome." .. biomeId)}\n{Locale.t("biome.soon")}`
	label.Parent = bg
	-- Placa no trecho da parede mais perto do hub (onde o jogador chega), não no meio dela.
	local anchor = Instance.new("Attachment")
	anchor.Name = "LockSignAnchor"
	local p = wall.CFrame:PointToObjectSpace(Vector3.new(0, wall.Position.Y, 100))
	local hx, hz = math.max(wall.Size.X / 2 - 20, 0), math.max(wall.Size.Z / 2 - 20, 0)
	anchor.Position = Vector3.new(math.clamp(p.X, -hx, hx), 0, math.clamp(p.Z, -hz, hz))
	anchor.Parent = wall
	bb.Adornee = anchor
	bb.Parent = Juice.folder()
	return bb
end

local function setOpen(gate: Gate, open: boolean, celebrate: boolean)
	if gate.Open == open then
		return
	end
	gate.Open = open
	for _, wall in gate.Walls do
		wall.CanCollide = not open
		if celebrate then
			TweenService:Create(wall, TweenInfo.new(1.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Transparency = 1 }):Play()
		else
			wall.Transparency = if open then 1 else 0.6
		end
	end
	for _, sign in gate.Signs do
		sign.Enabled = not open
	end
	if celebrate and open then
		local color = Theme.Gold
		for _, wall in gate.Walls do
			local pos = wall.Position - Vector3.new(0, wall.Size.Y / 2 - 6, 0)
			Juice.shockwave(pos, color, 40)
			Juice.burst(pos, color, 40, "spark")
			Juice.pillar(pos, color)
		end
		Juice.shake(0.4)
		Audio.play("Fanfare")
		NotifyController.show(Locale.t("n.biomeUnlocked", { biome = Locale.t("biome." .. gate.Biome) }), "success")
	end
end

local function refresh(data: any, previous: any)
	if not data then
		return
	end
	for _, gate in gates do
		local open = Formulas.isBiomeOpen(gate.Biome)
		-- Só comemora se abriu nesta sessão (não ao entrar já aberto).
		local celebrate = previous ~= nil and gate.Open == false and open
		setOpen(gate, open, celebrate)
	end
end

-- Com StreamingEnabled as paredes chegam depois (e podem sair/voltar): registra quando aparecem
-- e aplica o estado atual do portão à parede nova.
local function addWall(gate: Gate, wall: Instance)
	if not wall:IsA("BasePart") or string.sub(wall.Name, 1, 7) ~= "Barrier" or table.find(gate.Walls, wall) then
		return
	end
	table.insert(gate.Walls, wall)
	local sign = makeSign(wall, gate.Biome)
	table.insert(gate.Signs, sign)
	if gate.Open ~= nil then
		wall.CanCollide = not gate.Open
		wall.Transparency = if gate.Open then 1 else 0.6
		sign.Enabled = not gate.Open
	end
	wall.AncestryChanged:Connect(function(_, parent)
		if parent == nil then
			local i = table.find(gate.Walls, wall)
			if i then
				table.remove(gate.Walls, i)
				table.remove(gate.Signs, i):Destroy()
			end
		end
	end)
end

local function addBiome(biome: Instance)
	local def = Config.Biomes[biome.Name]
	if not def or def.Open then
		return
	end
	local gate: Gate = { Biome = biome.Name, Walls = {}, Signs = {} }
	table.insert(gates, gate)
	if StateController.data then
		gate.Open = Formulas.isBiomeOpen(gate.Biome)
	end
	for _, child in biome:GetChildren() do
		addWall(gate, child)
	end
	biome.ChildAdded:Connect(function(child)
		addWall(gate, child)
	end)
end

function BiomeGateController.Start()
	local world = workspace:WaitForChild("World")
	local biomes = world:WaitForChild("Biomes", 10)
	if not biomes then
		return -- place sem biomas (ex.: só o hub)
	end
	for _, biome in biomes:GetChildren() do
		addBiome(biome)
	end
	biomes.ChildAdded:Connect(addBiome)
	StateController.Changed:Connect(refresh)
	refresh(StateController.data, nil)
end

return BiomeGateController
