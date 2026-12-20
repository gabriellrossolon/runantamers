--!strict
-- Limite da luta no chão (pedido do dono, 19/12/2026: "nem dá pra saber quando sai").
-- Círculo tracejado em volta do selvagem no raio da fuga por afastamento. Some perto da luta,
-- aparece dourado quando o Domador se aproxima do limite e fica vermelho pulsando fora dele.
-- Só visual: quem decide o fim da luta é o servidor (CombatService, LeashGrace).

local Players = game:GetService("Players")

local Juice = require(script.Parent.Juice)

local LeashRing = {}

local SEGMENTS = 72
local SHOW_FROM = 0.62 -- fração do raio em que o círculo começa a aparecer
local FULL_AT = 0.8 -- totalmente visível (é onde a HUD avisa)
local GOLD = Color3.fromRGB(255, 205, 70)
local RED = Color3.fromRGB(255, 70, 80)

local folder: Folder? = nil
local pieces: { BasePart } = {}
local builtCenter: Vector3? = nil
local builtRadius = 0

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude
groundParams.RespectCanCollide = true

local function groundAt(position: Vector3): Vector3
	local ignore: { Instance } = { Juice.folder() }
	for _, name in { "Followers" } do
		local f = workspace:FindFirstChild(name)
		if f then table.insert(ignore, f) end
	end
	local world = workspace:FindFirstChild("World")
	local wild = world and world:FindFirstChild("WildCreatures")
	if wild then table.insert(ignore, wild) end
	for _, plr in Players:GetPlayers() do
		if plr.Character then table.insert(ignore, plr.Character) end
	end
	groundParams.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(position + Vector3.yAxis * 25, -Vector3.yAxis * 70, groundParams)
	return if hit then hit.Position else position
end

function LeashRing.hide()
	if folder then
		folder:Destroy()
		folder = nil
	end
	table.clear(pieces)
	builtCenter = nil
	builtRadius = 0
end

local function build(center: Vector3, radius: number)
	LeashRing.hide()
	local holder = Instance.new("Folder")
	holder.Name = "LeashRing"
	local arc = (2 * math.pi * radius) / SEGMENTS
	for i = 1, SEGMENTS do
		local angle = (i / SEGMENTS) * math.pi * 2
		local spot = center + Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
		local ground = groundAt(spot)
		local tangent = Vector3.new(-math.sin(angle), 0, math.cos(angle))
		local dash = Instance.new("Part")
		dash.Name = "Dash"
		dash.Anchored, dash.CanCollide, dash.CanQuery, dash.CanTouch, dash.CastShadow = true, false, false, false, false
		dash.Material = Enum.Material.Neon
		dash.Color = GOLD
		dash.Transparency = 1
		dash.Size = Vector3.new(0.35, 0.12, arc * 0.55)
		dash.CFrame = CFrame.lookAt(ground + Vector3.yAxis * 0.12, ground + Vector3.yAxis * 0.12 + tangent)
		dash.Parent = holder
		table.insert(pieces, dash)
	end
	holder.Parent = Juice.folder()
	folder = holder
	builtCenter = center
	builtRadius = radius
end

-- far = distância do Domador / raio. outside = já está na contagem do servidor.
function LeashRing.update(center: Vector3, radius: number, far: number, outside: boolean)
	local visible = math.clamp((far - SHOW_FROM) / (FULL_AT - SHOW_FROM), 0, 1)
	if outside then
		visible = 1
	end
	if visible <= 0 then
		if folder then
			LeashRing.hide()
		end
		return
	end
	if not builtCenter or (builtCenter - center).Magnitude > 2 or math.abs(builtRadius - radius) > 0.5 then
		build(center, radius)
	end
	local t = os.clock()
	local color = if outside then RED else GOLD
	local pulse = if outside then 0.5 + 0.5 * math.sin(t * 12) else 0.5 + 0.5 * math.sin(t * 4)
	local base = 1 - visible * (if outside then 0.95 else 0.75)
	for i, dash in pieces do
		-- Brilho correndo pelo círculo (lê como "borda viva", não como decoração).
		local wave = 0.5 + 0.5 * math.sin(t * 3 - i * 0.35)
		dash.Color = color
		dash.Transparency = math.clamp(base + (1 - base) * 0.45 * (1 - wave) * pulse, 0, 1)
	end
end

return LeashRing
