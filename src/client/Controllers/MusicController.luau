--!strict
-- Trilha sonora (Config.Music): todas as faixas são loops perfeitos. Exploração troca de faixa com
-- crossfade a cada Cfg.ExploreLoops voltas; em luta troca para a música de batalha e volta ao terminar. Ajuste "Música" desliga. Usa a Audio API (AudioPlayer).

local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)

local MusicController = {}

local localPlayer = Players.LocalPlayer
local Cfg = Config.Music

local folder: Folder
local output: AudioDeviceOutput
local current: AudioPlayer? = nil
local currentMode = ""
local enabled = true
local index = { Explore = 0, Battle = 0 }
local token = 0
local ducked = false
local DUCK = 0.12 -- fração do volume enquanto uma cena toca

local function fadeOut(p: AudioPlayer)
	local t = TweenService:Create(p, TweenInfo.new(Cfg.Fade, Enum.EasingStyle.Sine), { Volume = 0 })
	t.Completed:Once(function()
		p:Destroy()
	end)
	t:Play()
end

local function play(mode: string)
	token += 1
	local my = token
	if current then
		fadeOut(current)
		current = nil
	end
	currentMode = mode
	if not enabled then
		return
	end
	local list = (Cfg :: any)[mode] :: { any }
	index[mode] = (index[mode] % #list) + 1
	local track = list[index[mode]] :: any
	local p = Instance.new("AudioPlayer")
	p.Name = mode
	p.Asset = `rbxassetid://{track.Id}`
	p.Volume = 0
	p.Looping = true
	p.Parent = folder
	local w = Instance.new("Wire")
	w.SourceInstance = p
	w.TargetInstance = output
	w.Parent = p
	p:SetAttribute("BaseVolume", track.Volume)
	p:Play()
	TweenService:Create(p, TweenInfo.new(Cfg.Fade, Enum.EasingStyle.Sine), { Volume = track.Volume * (if ducked then DUCK else 1) }):Play()
	current = p
	-- Exploração: depois de algumas voltas, passa para a próxima faixa.
	if mode == "Explore" and #list > 1 then
		local loops = 0
		local conn: RBXScriptConnection
		conn = p.Looped:Connect(function()
			loops += 1
			if token ~= my then
				conn:Disconnect()
			elseif loops >= Cfg.ExploreLoops then
				conn:Disconnect()
				play("Explore")
			end
		end)
	end
end

local function desiredMode(): string
	return if localPlayer:GetAttribute("BattleTarget") ~= nil then "Battle" else "Explore"
end

function MusicController.setEnabled(on: boolean)
	if enabled == on then
		return
	end
	enabled = on
	if folder then
		play(desiredMode())
	end
end

-- Abaixa a música (cenas como a eclosão do ovo) e devolve depois.
function MusicController.duck(on: boolean)
	ducked = on
	if current then
		local base = (current:GetAttribute("BaseVolume") :: number?) or 0.5
		TweenService:Create(current, TweenInfo.new(if on then 0.6 else 1.5, Enum.EasingStyle.Sine), { Volume = base * (if on then DUCK else 1) }):Play()
	end
end

function MusicController.Init()
	folder = Instance.new("Folder")
	folder.Name = "SparkMusic"
	folder.Parent = SoundService
	output = Instance.new("AudioDeviceOutput")
	output.Name = "MusicOutput"
	output.Parent = folder
end

function MusicController.Start()
	play("Explore")
	localPlayer:GetAttributeChangedSignal("BattleTarget"):Connect(function()
		local mode = desiredMode()
		if mode ~= currentMode then
			-- Volta da luta com um pequeno atraso (não pula música se outra luta começar já).
			if mode == "Explore" then
				task.delay(2.5, function()
					if desiredMode() == "Explore" and currentMode ~= "Explore" then
						play("Explore")
					end
				end)
			else
				play(mode)
			end
		end
	end)
end

return MusicController
