--!strict
-- NPCs da vila (tag "NPC", atributos NpcKind e LocKey): o mundo no lugar do HUD.
--   Mercadora (Market) abre o Mercado; Tratador (Stable) abre o Estábulo (montar o time).
-- Vida: animação de parado, aceno quando você chega perto, vira o rosto para você, placa com nome e
-- ícone balançando, "!" quando tem algo útil (ex.: sem comida). Só visual; o servidor não muda nada.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Locale = require(Shared.Locale)
local Theme = require(script.Parent.Parent.UI.Theme)
local Build = require(script.Parent.Parent.UI.Build)
local Audio = require(script.Parent.Parent.Lib.Audio)
local Juice = require(script.Parent.Parent.Lib.Juice)

local NpcController = {}

local localPlayer = Players.LocalPlayer
local IDLE = "rbxassetid://507766388" -- R15 parado (Roblox)
local WAVE = "rbxassetid://507770239" -- R15 aceno (Roblox)
local ICON = { Market = "🧺", Stable = "🐾" }
local COLOR = { Market = Color3.fromRGB(255, 180, 80), Stable = Color3.fromRGB(130, 220, 140) }

type Npc = { Model: Model, Kind: string, Root: BasePart, Base: CFrame, Wave: AnimationTrack?, Near: boolean, Sign: BillboardGui, Icon: TextLabel, LastWave: number }
local npcs: { [Model]: Npc } = {}

local function add(model: Instance)
	if not model:IsA("Model") or npcs[model] then
		return
	end
	local kind = (model:GetAttribute("NpcKind") :: string?) or "Market"
	-- Com StreamingEnabled o corpo pode chegar depois do modelo: espera um pouco.
	local root = model:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	local humanoid = model:WaitForChild("Humanoid", 10) :: Humanoid?
	if not root or not humanoid or npcs[model] then
		return
	end
	local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator", humanoid)
	local function load(id: string): AnimationTrack?
		local a = Instance.new("Animation")
		a.AnimationId = id
		local ok, track = pcall(function()
			return (animator :: Animator):LoadAnimation(a)
		end)
		return if ok then track else nil
	end
	local idle = load(IDLE)
	if idle then
		idle.Looped = true
		idle:Play()
	end
	local wave = load(WAVE)
	-- Placa: ícone + nome, flutuando acima da cabeça.
	local sign = Build.new("BillboardGui", {
		Name = "NpcSign",
		Size = UDim2.fromScale(9, 3),
		StudsOffsetWorldSpace = Vector3.new(0, 4.2, 0),
		LightInfluence = 0,
		MaxDistance = 90,
		Adornee = root,
		Parent = model,
	})
	local pill = Build.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.62),
		Size = UDim2.fromScale(1, 0.55),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Parent = sign,
	}, { Build.corner(UDim.new(1, 0)), Build.gradient(Theme.BgLight, Theme.BgDark), Build.stroke(COLOR[kind] or Theme.Gold, 2) })
	Build.text({ Size = UDim2.new(1, -10, 1, -4), Position = UDim2.fromOffset(5, 2), Text = Locale.t(`npc.title.{kind}`), TextColor3 = COLOR[kind] or Theme.Gold, MaxTextSize = 40, Parent = pill })
	local icon = Build.text({ AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 0.38), Size = UDim2.fromScale(0.3, 0.5), Text = ICON[kind] or "❔", TextStrokeTransparency = 1, MaxTextSize = 60, Parent = sign })
	npcs[model] = { Model = model, Kind = kind, Root = root, Base = root.CFrame, Wave = wave, Near = false, Sign = sign, Icon = icon, LastWave = 0 }
end

function NpcController.Start()
	for _, m in CollectionService:GetTagged("NPC") do
		task.spawn(add, m)
	end
	CollectionService:GetInstanceAddedSignal("NPC"):Connect(function(m)
		task.spawn(add, m)
	end)
	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		local kind = prompt:GetAttribute("Kind")
		local model = prompt:FindFirstAncestorOfClass("Model")
		local npc = model and npcs[model]
		if npc then
			Build.pop(npc.Icon, 0.5)
			Juice.burst(npc.Root.Position + Vector3.new(0, 3, 0), COLOR[npc.Kind] or Theme.Gold, 10, "star", 0.6)
			Audio.play("Notify", { pitch = 1.3, volume = 0.5 })
		end
		if kind == "Market" then
			local ShopController = require(script.Parent.ShopController) :: any
			ShopController.open()
		elseif kind == "Stable" then
			local InventoryController = require(script.Parent.InventoryController) :: any
			InventoryController.open()
		end
	end)
	RunService.PreRender:Connect(function()
		local t = os.clock()
		local hrp = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		for model, npc in npcs do
			if not model.Parent then
				npcs[model] = nil
				continue
			end
			npc.Icon.Position = UDim2.fromScale(0.5, 0.38 + math.sin(t * 2.5) * 0.04)
			npc.Icon.Rotation = math.sin(t * 1.8) * 8
			if hrp then
				local d = (hrp.Position - npc.Root.Position).Magnitude
				local near = d < 22
				if near and not npc.Near and t - npc.LastWave > 8 and npc.Wave then
					npc.LastWave = t
					npc.Wave:Play(0.2)
					Audio.playAt("UiHover", npc.Root.Position, { volume = 0.5, pitch = 1.4 })
				end
				npc.Near = near
				-- Vira o rosto para você quando está perto (só o eixo Y, suave).
				local goal = if near
					then CFrame.lookAt(npc.Base.Position, Vector3.new(hrp.Position.X, npc.Base.Position.Y, hrp.Position.Z))
					else npc.Base
				npc.Root.CFrame = npc.Root.CFrame:Lerp(goal, 0.08)
			end
		end
	end)
	local _ = TweenService
end

return NpcController
