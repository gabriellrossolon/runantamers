--!strict
-- TEMPORÁRIO (pré-lançamento): Cristal do Recomeço, na praça da Cidade Central. Segurar o prompt zera o
-- progresso (DevReset). O modelo é local: só existe para quem pode resetar (SettingsController.canReset);
-- o servidor confere de novo. Sai junto com Config.Data.DevResetLive.

local TweenService = game:GetService("TweenService")

local Theme = require(script.Parent.Parent.UI.Theme)
local Audio = require(script.Parent.Parent.Lib.Audio)
local Juice = require(script.Parent.Parent.Lib.Juice)
local Commands = require(script.Parent.Parent.Lib.Commands)
local SettingsController = require(script.Parent.SettingsController)

local ResetController = {}

local BASE = Vector3.new(25, 0.4, -2966) -- topo do piso da praça (Hub.Plaza)
local HOLD = 2 -- segundos segurando: é a confirmação
local COOLDOWN = 5 -- igual à recarga do remote DevReset
local STONE = Color3.fromRGB(92, 98, 120)

local function part(model: Model, props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = model
	return p
end

local function build(): (Model, Part)
	local model = Instance.new("Model")
	model.Name = "ResetCrystal"
	local upright = CFrame.Angles(0, 0, math.rad(90))
	local function disc(y: number, height: number, width: number, color: Color3, material: Enum.Material)
		part(model, {
			Shape = Enum.PartType.Cylinder, Size = Vector3.new(height, width, width),
			CFrame = CFrame.new(BASE + Vector3.yAxis * (y + height / 2)) * upright, Color = color, Material = material,
		})
	end
	disc(0, 0.6, 5, STONE, Enum.Material.Slate)
	disc(0.6, 0.15, 4.2, Theme.Bad, Enum.Material.Neon)
	disc(0.75, 1.25, 3.4, STONE, Enum.Material.Slate)
	-- Cristais fincados no topo do pedestal (y = 2).
	local core = part(model, {
		Name = "Core", Size = Vector3.new(1.1, 4, 1.1), Color = Theme.Bad, Material = Enum.Material.Neon,
		CFrame = CFrame.new(BASE + Vector3.yAxis * 3.6) * CFrame.Angles(0, math.rad(45), 0),
	})
	for i = 1, 4 do
		part(model, {
			Size = Vector3.new(0.7, 2.4, 0.7), Color = Theme.Bad:Lerp(Color3.new(1, 1, 1), 0.25), Material = Enum.Material.Glass,
			CFrame = CFrame.new(BASE + Vector3.yAxis * 2) * CFrame.Angles(0, math.rad(90 * i), 0)
				* CFrame.new(0, 0.6, 0.75) * CFrame.Angles(math.rad(24), 0, 0),
		})
	end
	local light = Instance.new("PointLight")
	light.Color = Theme.Bad
	light.Range = 14
	light.Brightness = 1.2
	light.Parent = core
	model.Parent = workspace
	return model, core
end

function ResetController.Start()
	if not SettingsController.canReset() then
		return
	end
	local _, core = build()
	TweenService:Create(core, TweenInfo.new(1.4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
		Color = Theme.Bad:Lerp(Color3.new(1, 1, 1), 0.35),
	}):Play()

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ResetPrompt"
	prompt.HoldDuration = HOLD
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt:SetAttribute("Kind", "Reset")
	prompt:SetAttribute("LocKey", "reset.use")
	prompt:SetAttribute("LocObjectKey", "reset.name")
	prompt.Parent = core
	prompt.Triggered:Connect(function()
		prompt.Enabled = false
		Audio.play("Sparkle", { pitch = 0.8 })
		Juice.flash(Theme.Bad, 0.35)
		Juice.shake(0.5)
		Juice.pillar(BASE, Theme.Bad)
		Juice.burst(core.Position, Theme.Bad, 30, "star")
		Commands.devReset()
		task.wait(COOLDOWN)
		prompt.Enabled = true
	end)
end

return ResetController
