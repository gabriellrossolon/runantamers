--!strict
-- Preferências: idioma, tremor de tela, flashes, SFX. Aplica localmente na hora e persiste no servidor.

local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Commands = require(script.Parent.Parent.Lib.Commands)
local Locale = require(Shared.Locale)
local Theme = require(script.Parent.Parent.UI.Theme)
local Build = require(script.Parent.Parent.UI.Build)
local PanelLib = require(script.Parent.Parent.UI.Panel)
local Audio = require(script.Parent.Parent.Lib.Audio)
local Juice = require(script.Parent.Parent.Lib.Juice)
local StateController = require(script.Parent.StateController)
local CameraController = require(script.Parent.CameraController)

local SettingsController = {}

local settings = { Language = "", Shake = true, Flash = true, Sfx = true, Music = true, MouseLook = true }
local panel: PanelLib.Panel
local refreshers: { () -> () } = {}

local function apply()
	Locale.set(if settings.Language ~= "" then settings.Language else Locale.detect())
	Juice.shakeEnabled = settings.Shake
	Juice.flashEnabled = settings.Flash
	Audio.enabled = settings.Sfx
	local MusicController = require(script.Parent.MusicController) :: any
	MusicController.setEnabled(settings.Music ~= false)
	CameraController.setEnabled(settings.MouseLook ~= false)
	for _, fn in refreshers do
		fn()
	end
end

function SettingsController.set(key: string, value: any)
	(settings :: any)[key] = value
	apply()
	Commands.setSetting(key, value)
end

function SettingsController.open()
	panel:toggle()
end

local function row(order: number, labelKey: string, valueText: () -> string, onClick: () -> ())
	local frame = Build.new("Frame", {
		Name = (string.gsub(labelKey, "%.", "_")),
		LayoutOrder = order,
		Size = UDim2.new(1, 0, 0, 56),
		BackgroundColor3 = Theme.BgDark,
		BackgroundTransparency = 0.3,
		Parent = panel.Body,
	}, { Build.corner(Theme.CornerSmall) })
	local label = Build.text({
		Size = UDim2.new(0.55, -10, 1, -12),
		Position = UDim2.fromOffset(14, 6),
		TextXAlignment = Enum.TextXAlignment.Left,
		MaxTextSize = 26,
		Parent = frame,
	})
	local button = Build.button({
		Size = UDim2.new(0.4, 0, 1, -12),
		Position = UDim2.new(1, -8, 0.5, 0),
		AnchorPoint = Vector2.new(1, 0.5),
		Color = Theme.Info,
		Parent = frame,
	}, function()
		onClick()
	end)
	local function refresh()
		label.Text = Locale.t(labelKey)
		button.Text = valueText()
	end
	table.insert(refreshers, refresh)
	refresh()
	return button
end

local function onOff(v: boolean): string
	return Locale.t(if v then "set.on" else "set.off")
end

function SettingsController.Init()
	panel = PanelLib.new("SettingsPanel", "set.title", Vector2.new(460, if RunService:IsStudio() then 586 else 516))
	Build.list(Enum.FillDirection.Vertical, 10, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Top).Parent = panel.Body

	local langButton = row(1, "set.language", function()
		return if Locale.language == "pt" then "Português" else "English"
	end, function()
		SettingsController.set("Language", if Locale.language == "pt" then "en" else "pt")
	end)
	local _ = langButton
	row(2, "set.shake", function()
		return onOff(settings.Shake)
	end, function()
		SettingsController.set("Shake", not settings.Shake)
		Juice.shake(0.4)
	end)
	row(3, "set.flash", function()
		return onOff(settings.Flash)
	end, function()
		SettingsController.set("Flash", not settings.Flash)
		Juice.flash(Theme.Gold, 0.4)
	end)
	row(4, "set.sfx", function()
		return onOff(settings.Sfx)
	end, function()
		SettingsController.set("Sfx", not settings.Sfx)
		Audio.play("Sparkle")
	end)
	row(5, "set.music", function()
		return onOff(settings.Music ~= false)
	end, function()
		SettingsController.set("Music", settings.Music == false)
	end)
	row(6, "set.mouseLook", function()
		return onOff(settings.MouseLook ~= false)
	end, function()
		SettingsController.set("MouseLook", settings.MouseLook == false)
	end)

	-- Só no Studio: zera o save para testar o tutorial (o servidor também recusa fora do Studio).
	if RunService:IsStudio() then
		local resetButton = row(7, "set.devReset", function()
			return Locale.t("set.devResetGo")
		end, function()
			Commands.devReset()
			panel:close()
		end)
		Build.setButtonColor(resetButton, Theme.Bad)
		resetButton:SetAttribute("BaseColor", Theme.Bad)
	end
end

function SettingsController.Start()
	apply()
	StateController.Changed:Connect(function(data, previous)
		if previous == nil and data.Settings then
			for k, v in data.Settings do
				(settings :: any)[k] = v
			end
			apply()
		end
	end)
end

return SettingsController
