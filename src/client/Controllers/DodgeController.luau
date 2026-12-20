--!strict
-- Esquiva do Domador (GDD §2b): impulso curto na direção em que o jogador anda, com rolamento.
-- O personagem é do cliente, então o deslocamento acontece aqui (LinearVelocity no plano, a física
-- respeita paredes). O servidor (CombatService) só valida o cooldown e dá uma janela curta de
-- invencibilidade contra o golpe avisado. Juice: rolamento, rastro de fantasmas, poeira, vento,
-- whoosh, soco de FOV e baque ao terminar.
-- Ctrl esquerdo esquiva a qualquer hora (exploração e luta); o B do controle fica no BattleController,
-- só em luta. O Espaço continua sendo pulo.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Audio = require(script.Parent.Parent.Lib.Audio)
local Juice = require(script.Parent.Parent.Lib.Juice)
local Commands = require(script.Parent.Parent.Lib.Commands)
local CameraController = require(script.Parent.CameraController)

local DodgeController = {}

local Dodge = Config.Movement.Dodge
local GHOST = Color3.fromRGB(140, 220, 255)
local DUST = Color3.fromRGB(226, 214, 192)
local GHOSTS = 4

local localPlayer = Players.LocalPlayer
local readyAt = 0 -- tempo do servidor (workspace:GetServerTimeNow) em que pode esquivar de novo
local active = false
local track: AnimationTrack? = nil
local trackHumanoid: Humanoid? = nil

local function inBattle(): boolean
	return localPlayer:GetAttribute("BattleTarget") ~= nil
end

function DodgeController.cooldown(): number
	local base = if inBattle() then Dodge.CooldownCombat else Dodge.CooldownExplore
	return base * (1 - (localPlayer:GetAttribute("TalentDodgeRecovery") or 0))
end

function DodgeController.readyAt(): number
	return readyAt
end

local function rollTrack(humanoid: Humanoid): AnimationTrack?
	if track and trackHumanoid == humanoid then
		return track
	end
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		return nil
	end
	local animation = Instance.new("Animation")
	animation.AnimationId = Dodge.AnimationId
	local ok, loaded = pcall(function()
		return animator:LoadAnimation(animation)
	end)
	if not ok or not loaded then
		return nil
	end
	loaded.Priority = Enum.AnimationPriority.Action4
	loaded.Looped = false
	track, trackHumanoid = loaded, humanoid
	return loaded
end

-- Fantasma: cópia translúcida e brilhante do corpo, parada onde o jogador estava, que some.
local function ghost(character: Model, strength: number)
	local folder = Juice.folder()
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" and part.Transparency < 0.9 then
			local copy = part:Clone()
			if copy then
				copy:ClearAllChildren()
				copy.Anchored = true
				copy.CanCollide = false
				copy.CanQuery = false
				copy.CanTouch = false
				copy.CastShadow = false
				-- ForceField: holograma translúcido (Neon virava um bloco branco sólido).
				copy.Material = Enum.Material.ForceField
				copy.Color = GHOST
				copy.Transparency = 0.15 + (1 - strength) * 0.35
				if copy:IsA("MeshPart") then
					pcall(function()
						(copy :: MeshPart).TextureID = ""
					end)
				end
				copy.CFrame = part.CFrame
				copy.Parent = folder
				local fade = TweenService:Create(copy, TweenInfo.new(0.28, Enum.EasingStyle.Quad), { Transparency = 1 })
				fade.Completed:Once(function()
					copy:Destroy()
				end)
				fade:Play()
			end
		end
	end
end

local function feetOf(root: BasePart, humanoid: Humanoid): Vector3
	return root.Position - Vector3.new(0, humanoid.HipHeight + root.Size.Y / 2, 0)
end

function DodgeController.isActive(): boolean
	return active
end

function DodgeController.dodge()
	if active or localPlayer:GetAttribute("Cinema") or localPlayer:GetAttribute("TamerDown") or localPlayer:GetAttribute("Mounted") then
		return
	end
	local now = workspace:GetServerTimeNow()
	if now < readyAt then
		return
	end
	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not character or not humanoid or not root or humanoid.Health <= 0 or humanoid.Sit then
		return
	end

	-- Direção: para onde está andando; parado, recua (para trás da câmera).
	local dir = humanoid.MoveDirection * Vector3.new(1, 0, 1)
	if dir.Magnitude < 0.1 then
		dir = -(workspace.CurrentCamera.CFrame.LookVector * Vector3.new(1, 0, 1))
		if dir.Magnitude < 0.1 then
			dir = -(root.CFrame.LookVector * Vector3.new(1, 0, 1))
		end
	end
	dir = dir.Unit

	readyAt = now + DodgeController.cooldown()
	active = true
	Commands.dodge()

	-- Para antes de paredes (a física também segura, isto só evita esfregar nelas).
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character, Juice.folder() }
	local reach = Dodge.Distance * (1 + (localPlayer:GetAttribute("TalentDodgeRange") or 0))
	local hit = workspace:Raycast(root.Position - Vector3.new(0, 1, 0), dir * (reach + 2), params)
	local distance = if hit then math.max(0, hit.Distance - 2) else reach

	-- Vira o corpo para onde vai rolar.
	root.CFrame = CFrame.lookAlong(root.Position, dir)
	CameraController.faceOverride = dir
	local previousRotate = humanoid.AutoRotate
	humanoid.AutoRotate = false

	-- Impulso: velocidade cai linearmente até zero (percorre `distance` em `Duration`).
	local attachment = Instance.new("Attachment")
	attachment.Name = "DodgeAttachment"
	attachment.Parent = root
	local push = Instance.new("LinearVelocity")
	push.Name = "DodgePush"
	push.Attachment0 = attachment
	push.RelativeTo = Enum.ActuatorRelativeTo.World
	push.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	push.PrimaryTangentAxis = Vector3.xAxis
	push.SecondaryTangentAxis = Vector3.zAxis
	push.MaxForce = root.AssemblyMass * 6000
	local peak = 2 * distance / Dodge.Duration
	push.PlaneVelocity = Vector2.new(dir.X, dir.Z) * peak
	push.Parent = root

	-- Rolamento.
	local roll = rollTrack(humanoid)
	if roll then
		roll:Play(0.05, 1, Dodge.AnimationSpeed)
	end

	-- Juice da largada.
	local feet = feetOf(root, humanoid)
	Audio.playAt("DodgeWhoosh", root.Position, { pitch = 1 + (math.random() - 0.5) * 0.1 })
	Juice.fovPunch(6, 0.35)
	Juice.burst(feet + Vector3.new(0, 0.4, 0), DUST, 12, "dust", 0.9)
	Juice.burst(root.Position, Color3.new(1, 1, 1), 6, "wind", 0.8)
	ghost(character, 1)

	local start = os.clock()
	local nextGhost = 1
	local nextPuff = 0.08
	local connection: RBXScriptConnection
	connection = RunService.PreSimulation:Connect(function()
		local elapsed = os.clock() - start
		local a = math.clamp(elapsed / Dodge.Duration, 0, 1)
		if push.Parent then
			push.PlaneVelocity = Vector2.new(dir.X, dir.Z) * peak * (1 - a)
		end
		if nextGhost < GHOSTS and elapsed >= nextGhost * Dodge.Duration / GHOSTS then
			nextGhost += 1
			if character.Parent then
				ghost(character, 1 - nextGhost / (GHOSTS + 1))
			end
		end
		if elapsed >= nextPuff and root.Parent then
			nextPuff += 0.08
			Juice.burst(feetOf(root, humanoid) + Vector3.new(0, 0.3, 0), DUST, 3, "dust", 0.6)
		end
		if a >= 1 then
			connection:Disconnect()
			push:Destroy()
			attachment:Destroy()
			if humanoid.Parent then
				humanoid.AutoRotate = previousRotate
			end
			CameraController.faceOverride = nil
			active = false
			if root.Parent then
				local land = feetOf(root, humanoid)
				Audio.playAt("DodgeLand", land)
				Juice.burst(land + Vector3.new(0, 0.3, 0), DUST, 8, "dust", 0.7)
				Juice.shockwave(land, DUST, 3.5)
			end
		end
	end)
end

function DodgeController.Start()
	-- Input Action System: Ctrl esquerdo esquiva em qualquer lugar.
	local inputs = ReplicatedStorage:FindFirstChild("Inputs")
	if not inputs then
		inputs = Instance.new("Folder")
		inputs.Name = "Inputs"
		inputs.Parent = ReplicatedStorage
	end
	local context = Instance.new("InputContext")
	context.Name = "DodgeContext"
	context.Priority = 100
	local action = Instance.new("InputAction")
	action.Name = "Dodge"
	action.Parent = context
	local binding = Instance.new("InputBinding")
	binding.Name = "Keyboard"
	binding.KeyCode = Enum.KeyCode.LeftControl
	binding.Parent = action
	context.Parent = inputs
	action.Pressed:Connect(DodgeController.dodge)

	localPlayer.CharacterAdded:Connect(function()
		active = false
		CameraController.faceOverride = nil
	end)
end

return DodgeController
