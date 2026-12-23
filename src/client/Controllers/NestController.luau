--!strict
-- Ninhos de ovos na Floresta (Rework dos Ovos, 22/12/2026). Só visual: o NestService escolhe os
-- lugares (aleatórios, nunca fixos), guarda o tempo de volta e entrega o ovo.
--  * Cada jogador vê só os próprios ninhos (fx "Nests" com a lista inteira).
--  * De longe: coluna de faíscas subindo e brilho na cor do ovo, para dar vontade de caçar.
--  * De perto: ovo balançando no ninho e prompt "Pegar ovo" (segurar). Pegou: o ninho some com
--    poeira e o ovo voa para a bolsa (EggController, fx "EggFound").

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Locale = require(Shared.Locale)
local Net = require(Shared.Net)
local EggView = require(script.Parent.Parent.UI.EggView)
local Audio = require(script.Parent.Parent.Lib.Audio)
local Juice = require(script.Parent.Parent.Lib.Juice)
local Commands = require(script.Parent.Parent.Lib.Commands)

local NestController = {}

local Eggs = Config.Eggs
local localPlayer = Players.LocalPlayer

local NEST_SCALE = 1.25 -- um pouco maior que o modelo: lê bem de longe entre o mato
local EGG_SCALE = 0.75
local EGG_SEAT = 0.42 * NEST_SCALE -- fundo da tigela do ninho (modelo do Meshy, 1,5 de altura)
local NEST_SINK = 0.3 -- afunda um pouco: a borda nunca fica no ar em chão irregular

type Nest = {
	Index: number,
	Position: Vector3,
	Type: string,
	Root: Folder,
	Nest: Model?,
	Egg: Model?,
	Base: CFrame,
	Anchor: BasePart,
	Prompt: ProximityPrompt,
	Light: PointLight,
	NextChime: number,
}
local nests: { [number]: Nest } = {}

local function eggColor(typeId: string): Color3
	local def = Eggs.Types[typeId]
	return if def then def.Color else Color3.fromRGB(170, 230, 140)
end

local function nestTemplate(): Model?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local props = assets and assets:FindFirstChild("Props")
	local nest = props and props:FindFirstChild("Nest")
	return if nest and nest:IsA("Model") then nest else nil
end

local function emitter(parent: Instance, color: Color3): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Texture = Juice.PFX.sparkle
	e.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.4), color)
	e.LightEmission = 1
	e.LightInfluence = 0
	e.Parent = parent
	return e
end

local function remove(index: number, taken: boolean)
	local n = nests[index]
	if not n then
		return
	end
	nests[index] = nil
	if not taken then
		n.Root:Destroy()
		return
	end
	-- Pegou: o ovo já saiu voando (EggController); o ninho afunda com poeira e folhas.
	if n.Egg then
		n.Egg:Destroy()
		n.Egg = nil
	end
	n.Prompt.Enabled = false
	Juice.burst(n.Position + Vector3.new(0, 0.6, 0), Color3.fromRGB(150, 120, 80), 12, "dust", 0.9)
	Juice.burst(n.Position + Vector3.new(0, 0.8, 0), Color3.fromRGB(120, 190, 90), 8, "specs", 0.8)
	TweenService:Create(n.Light, TweenInfo.new(0.4), { Brightness = 0 }):Play()
	for _, d in n.Anchor:GetChildren() do
		if d:IsA("ParticleEmitter") then
			d.Enabled = false
		end
	end
	local nest = n.Nest
	if nest then
		local start = os.clock()
		local base = nest:GetPivot()
		local conn: RBXScriptConnection
		conn = RunService.RenderStepped:Connect(function()
			local a = math.clamp((os.clock() - start) / 0.6, 0, 1)
			local s = 1 - TweenService:GetValue(a, Enum.EasingStyle.Back, Enum.EasingDirection.In)
			pcall(function()
				nest:ScaleTo(math.max(0.02, s))
			end)
			nest:PivotTo(base)
			if a >= 1 then
				conn:Disconnect()
				n.Root:Destroy()
			end
		end)
	else
		task.delay(0.6, function()
			n.Root:Destroy()
		end)
	end
end

-- Assenta o ninho no plano do chão medido na borda (raios no terreno): em ladeira ele inclina junto,
-- sem borda no ar nem metade enterrada. Afunda NEST_SINK no ponto mais baixo da borda.
local RIM = 1.6 * NEST_SCALE
local function groundFrame(position: Vector3, yaw: number): CFrame
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Terrain }
	local function at(offset: Vector3): Vector3
		local p = position + offset
		local hit = workspace:Raycast(p + Vector3.new(0, 6, 0), Vector3.new(0, -14, 0), params)
		return if hit then hit.Position else p
	end
	local east, west = at(Vector3.new(RIM, 0, 0)), at(Vector3.new(-RIM, 0, 0))
	local north, south = at(Vector3.new(0, 0, -RIM)), at(Vector3.new(0, 0, RIM))
	local normal = (south - north):Cross(east - west)
	normal = if normal.Magnitude > 0.01 then normal.Unit else Vector3.yAxis
	if normal.Y < 0 then
		normal = -normal
	end
	if normal.Y < 0.8 then -- ladeira demais: limita a inclinação
		normal = (normal * Vector3.new(1, 0, 1)).Unit * 0.6 + Vector3.new(0, 0.8, 0)
	end
	local center = (east + west + north + south) / 4
	local yawCf = CFrame.Angles(0, yaw, 0)
	local look = yawCf.LookVector
	local right = look:Cross(normal).Unit
	local frame = CFrame.fromMatrix(center, right, normal)
	-- Ponto da borda mais "fora" do plano (abaixo dele): desce o ninho até tocar.
	local lowest = 0
	for _, q in { east, west, north, south } do
		lowest = math.min(lowest, frame:PointToObjectSpace(q).Y)
	end
	return frame * CFrame.new(0, lowest - NEST_SINK, 0)
end

local function spawnNest(index: number, position: Vector3, typeId: string)
	local color = eggColor(typeId)
	local root = Instance.new("Folder")
	root.Name = `EggNest_{index}`
	root.Parent = Juice.folder()
	local base = groundFrame(position, math.random() * math.pi * 2)

	local template = nestTemplate()
	local nest: Model? = nil
	if template then
		local m = template:Clone()
		for _, d in m:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
			end
		end
		m:ScaleTo(NEST_SCALE)
		m:PivotTo(base)
		m.Parent = root
		nest = m
	end
	local egg = EggView.clone(typeId)
	if egg then
		egg:ScaleTo(EGG_SCALE)
		egg:PivotTo(base * CFrame.new(0, EGG_SEAT, 0))
		egg.Parent = root
	end

	local anchor = Instance.new("Part")
	anchor.Name = "NestFx"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(2, 0.2, 2)
	anchor.CFrame = CFrame.new(position + Vector3.new(0, 1.2, 0))
	anchor.Parent = root

	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 12
	light.Brightness = 1.4
	light.Shadows = false
	light.Parent = anchor

	-- Coluna de faíscas subindo (chama de longe, entre as árvores).
	local column = emitter(anchor, color)
	column.Rate = 7
	column.Lifetime = NumberRange.new(2.2, 2.8)
	column.Speed = NumberRange.new(5, 7)
	column.SpreadAngle = Vector2.new(6, 6)
	column.EmissionDirection = Enum.NormalId.Top
	column.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(0.7, 0.45), NumberSequenceKeypoint.new(1, 0) })
	column.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.8, 0.3), NumberSequenceKeypoint.new(1, 1) })
	-- Brilhinhos em volta do ovo.
	local glint = emitter(anchor, color)
	glint.Rate = 4
	glint.Lifetime = NumberRange.new(0.8, 1.3)
	glint.Speed = NumberRange.new(0.5, 1.5)
	glint.SpreadAngle = Vector2.new(180, 180)
	glint.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.4, 0.4), NumberSequenceKeypoint.new(1, 0) })

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = Locale.t("egg.nest.prompt")
	prompt.ObjectText = Locale.t("egg.nest.object") .. " · " .. Locale.t(`egg.type.{typeId}`)
	prompt.HoldDuration = 0.6
	prompt.MaxActivationDistance = Eggs.Nests.Range - 2
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt:SetAttribute("Kind", "Egg")
	prompt.Parent = anchor

	local n: Nest = {
		Index = index, Position = position, Type = typeId, Root = root, Nest = nest, Egg = egg, Base = base,
		Anchor = anchor, Prompt = prompt, Light = light, NextChime = 0,
	}
	prompt.PromptButtonHoldBegan:Connect(function()
		Audio.playAt("EggShimmer", position, { volume = 0.4, pitch = 1.3 })
	end)
	prompt.Triggered:Connect(function()
		prompt.Enabled = false
		Audio.play("UiClick")
		Commands.takeNest(index)
		task.delay(3, function()
			if nests[index] == n then
				prompt.Enabled = true -- sem resposta (longe demais): volta
			end
		end)
	end)
	nests[index] = n
end

local function apply(list: { any })
	local seen: { [number]: boolean } = {}
	for _, item in list do
		local index, position, typeId = item.Index, item.Position, item.Type
		if type(index) == "number" and typeof(position) == "Vector3" and Eggs.Types[typeId] then
			seen[index] = true
			local cur = nests[index]
			if not cur or cur.Type ~= typeId or (cur.Position - position).Magnitude > 0.1 then
				remove(index, false)
				spawnNest(index, position, typeId)
			end
		end
	end
	for index in nests do
		if not seen[index] then
			remove(index, false)
		end
	end
end

-- Ovo balança no ninho ("tem alguém aí") e um sininho toca quando o jogador chega perto.
local function animate()
	local t = os.clock()
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	for index, n in nests do
		local egg = n.Egg
		if egg then
			local cycle = (t + index * 1.7) % 3.2
			local w = if cycle < 0.6 then math.sin(cycle / 0.6 * math.pi * 3) * (1 - cycle / 0.6) * 0.14 else 0
			egg:PivotTo(n.Base * CFrame.new(0, EGG_SEAT, 0) * CFrame.Angles(w * 0.5, t * 0.3, w))
			n.Light.Brightness = 1.2 + math.sin(t * 2.4 + index) * 0.35
			if root and t >= n.NextChime and (root.Position - n.Position).Magnitude < 45 then
				n.NextChime = t + 5 + math.random() * 3
				Audio.playAt("EggShimmer", n.Position, { volume = 0.35, pitch = 1.4 })
			end
		end
	end
end

function NestController.Start()
	Net.event("Fx").OnClientEvent:Connect(function(name: string, payload: any)
		if type(payload) ~= "table" then
			return
		end
		if name == "Nests" then
			apply(payload.List or {})
		elseif name == "NestTaken" then
			remove(payload.Index, true)
		end
	end)
	Locale.Changed:Connect(function()
		for _, n in nests do
			n.Prompt.ActionText = Locale.t("egg.nest.prompt")
			n.Prompt.ObjectText = Locale.t("egg.nest.object") .. " · " .. Locale.t(`egg.type.{n.Type}`)
		end
	end)
	RunService.RenderStepped:Connect(animate)
end

return NestController
