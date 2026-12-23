--!strict
-- Preferências: idioma, tremor de tela, flashes, SFX. Aplica localmente na hora e persiste no servidor.
-- Abre pela engrenagem ou pelo Tab (o ESC é reservado ao menu do Roblox; a lista de jogadores
-- padrão sai do Tab, que vira o atalho do nosso menu).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Commands = require(script.Parent.Parent.Lib.Commands)
local Locale = require(Shared.Locale)
local Theme = require(script.Parent.Parent.UI.Theme)
local Build = require(script.Parent.Parent.UI.Build)
local Art = require(script.Parent.Parent.UI.Art)
local PanelLib = require(script.Parent.Parent.UI.Panel)
local Audio = require(script.Parent.Parent.Lib.Audio)
local Juice = require(script.Parent.Parent.Lib.Juice)
local StateController = require(script.Parent.StateController)
local CameraController = require(script.Parent.CameraController)
local DayNightController = require(script.Parent.DayNightController)
local WorldClock = require(Shared.Util.WorldClock)

local SettingsController = {}

local settings = { Language = "", Shake = true, Flash = true, Sfx = true, Music = true, MouseLock = false }
local panel: PanelLib.Panel
local refreshers: { () -> () } = {}
local confirmUntil = 0

local function apply()
	Locale.set(if settings.Language ~= "" then settings.Language else Locale.detect())
	Juice.shakeEnabled = settings.Shake
	Juice.flashEnabled = settings.Flash
	Audio.enabled = settings.Sfx
	local MusicController = require(script.Parent.MusicController) :: any
	MusicController.setEnabled(settings.Music ~= false)
	CameraController.setEnabled(settings.MouseLock == true)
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
		BackgroundTransparency = 1,
		Parent = panel.Body,
	})
	Art.frame("Card", { Name = "Skin", ZIndex = 0, Parent = frame }, 0.14)
	local label = Build.text({
		Size = UDim2.new(0.55, -14, 1, -20),
		Position = UDim2.fromOffset(18, 10),
		TextXAlignment = Enum.TextXAlignment.Left,
		MaxTextSize = 26,
		Parent = frame,
	})
	local button = Build.button({
		Size = UDim2.new(0.4, 0, 1, -20),
		Position = UDim2.new(1, -14, 0.5, 0),
		AnchorPoint = Vector2.new(1, 0.5),
		Color = Theme.Info,
		Parent = frame,
	}, function()
		onClick()
	end)
	local function refresh()
		label.Text = Locale.t(labelKey)
		local value = valueText()
		button.Text = value
		-- Liga/desliga com cor: verde ligado, cinza desligado; o resto (idioma, reset) mantém a cor dele.
		if value == Locale.t("set.on") then
			Build.setButtonColor(button, Theme.Good)
		elseif value == Locale.t("set.off") then
			Build.setButtonColor(button, Theme.Locked)
		end
	end
	table.insert(refreshers, refresh)
	refresh()
	return button
end

local function onOff(v: boolean): string
	return Locale.t(if v then "set.on" else "set.off")
end

local function canReset(): boolean
	if RunService:IsStudio() then
		return true
	end
	return Config.Data.DevResetLive == true
		and game.CreatorType == Enum.CreatorType.User
		and Players.LocalPlayer.UserId == game.CreatorId
end

SettingsController.canReset = canReset

function SettingsController.Init()
	-- Cada linha extra (reset, hora do mundo) soma 66 px (56 da linha + 10 de espaço) + folga.
	local height = 516 + (if canReset() then 70 else 0) + (if RunService:IsStudio() then 66 else 0)
	panel = PanelLib.new("SettingsPanel", "set.title", Vector2.new(460, height))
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
		return onOff(settings.MouseLock == true)
	end, function()
		SettingsController.set("MouseLock", settings.MouseLock ~= true)
	end)

	-- Studio, ou o dono do place no jogo publicado enquanto Config.Data.DevResetLive (TEMPORÁRIO).
	-- O servidor confere de novo.
	if canReset() then
		local resetButton: TextButton
		resetButton = row(7, "set.devReset", function()
			return Locale.t(if confirmUntil > os.clock() then "set.devResetSure" else "set.devResetGo")
		end, function()
			-- Dois cliques: o primeiro pede confirmação por 3 s, o segundo zera.
			if confirmUntil <= os.clock() then
				confirmUntil = os.clock() + 3
				Audio.play("Error", { pitch = 1.1 })
				Build.shake(resetButton, 6)
				apply()
				task.delay(3.05, apply)
				return
			end
			confirmUntil = 0
			Commands.devReset()
			panel:close()
			Juice.flash(Theme.Bad, 0.3)
		end)
		Build.setButtonColor(resetButton, Theme.Bad)
		resetButton:SetAttribute("BaseColor", Theme.Bad)
	end

	-- Só Studio: pula a hora do mundo (Config.DayNight) para testar dia e noite. O servidor confere de novo.
	if RunService:IsStudio() then
		local HOURS = { 6.5, 12, 17, 21 }
		local clockButton = row(8, "set.devClock", function()
			local h = WorldClock.hours()
			return `{Locale.t(DayNightController.periodKey(h))} · {math.floor(h)}h`
		end, function()
			local h = WorldClock.hours()
			local nextHour = HOURS[1]
			for _, option in HOURS do
				if option > h + 0.25 then
					nextHour = option
					break
				end
			end
			Commands.devGrant({ Clock = nextHour })
			Audio.play("Sparkle")
			task.delay(0.4, apply)
		end)
		local _ = clockButton
	end

	-- Tab abre/fecha o menu (Input Action System). Durante a cena do ovo, não abre.
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
	end)
	local inputs = ReplicatedStorage:FindFirstChild("Inputs") or Build.new("Folder", { Name = "Inputs", Parent = ReplicatedStorage })
	local context = Build.new("InputContext", { Name = "MenuContext", Priority = 100, Parent = inputs })
	local action = Build.new("InputAction", { Name = "ToggleMenu", Parent = context })
	Build.new("InputBinding", { Name = "Keyboard", KeyCode = Enum.KeyCode.Tab, Parent = action })
	action.Pressed:Connect(function()
		if Players.LocalPlayer:GetAttribute("Cinema") then
			return
		end
		panel:toggle()
	end)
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
