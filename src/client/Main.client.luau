--!strict
-- Ponto de entrada do cliente. Arquitetura Controllers: cada módulo em Controllers/ expõe
-- Init() (cria UI/estado) e Start() (conecta eventos). A ordem respeita dependências.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Version = require(ReplicatedStorage:WaitForChild("Shared").Version)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local Audio = require(script.Parent.Lib.Audio)

local log = Log.new("Main")

local ORDER = {
	"StateController",
	"VisualStyleController",
	"DayNightController",
	"MusicController",
	"SettingsController",
	"MovementController",
	"CameraController",
	"DodgeController",
	"TamerController",
	"LanternController",
	"NotifyController",
	"ForageController",
	"WorldFxController",
	"AmbienceController",
	"BiomeGateController",
	"RegionSignController",
	"InventoryController",
	"ShopController",
	"HudController",
	"MountController",
	"RecallController",
	"TalentController",
	"PromptController",
	"CaptureController",
	"BattleController",
	"TrainingController",
	"PortalController",
	"GrimoireController",
	"BestiaryController",
	"DialogueController",
	"NpcController",
	"EggBagController",
	"EggController",
	"NestController",
	"HospitalController",
	"LabController",
	"FusionController",
	"EvolutionController",
	"TutorialController",
	"ResetController",
	"DevGalleryController", -- só no Studio
}

Audio.preload()

-- Pré-carrega malhas/texturas das criaturas (evita prévia vazia no inventário na 1ª abertura).
task.spawn(function()
	local assets = ReplicatedStorage:WaitForChild("Assets", 10)
	local creatures = assets and assets:FindFirstChild("Creatures")
	-- Ovos e props da incubadora/ninho também (texturas do Meshy: sem isso o ovo aparece branco na 1ª vez).
	local eggs = assets and assets:FindFirstChild("Eggs")
	if eggs then
		game:GetService("ContentProvider"):PreloadAsync(eggs:GetDescendants())
	end
	if creatures then
		game:GetService("ContentProvider"):PreloadAsync(creatures:GetDescendants())
	end
end)

local controllers = {}
for _, name in ORDER do
	controllers[name] = require(script.Parent.Controllers:WaitForChild(name) :: ModuleScript)
end
for _, name in ORDER do
	local c = controllers[name]
	if c.Init then
		local ok, err = pcall(c.Init)
		if not ok then
			log:error(`{name}.Init falhou:`, err)
		end
	end
end
-- As telas de captura, boas-vindas e menus já foram criadas em Init.
local playerGui = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")
local function showGameplay()
	local show = true
	for _, child in playerGui:GetChildren() do
		if child:IsA("ScreenGui") and child.Enabled and child:GetAttribute("NeedsCursor") then
			show = false
			break
		end
	end
	for _, name in {"HUD", "Battle", "Movement", "ArcaneSight", "TamePrompt"} do
		local layer = playerGui:FindFirstChild(name)
		if layer and layer:IsA("ScreenGui") then layer.Enabled = show end
	end
end
for _, child in playerGui:GetChildren() do
	if child:IsA("ScreenGui") and child:GetAttribute("NeedsCursor") then
		child:GetPropertyChangedSignal("Enabled"):Connect(showGameplay)
	end
end
showGameplay()

-- Cada Start roda na sua própria thread: um controller que espera algo (ou falha) nunca trava os outros.
for _, name in ORDER do
	local c = controllers[name]
	if c.Start then
		task.spawn(function()
			local ok, err = pcall(c.Start)
			if not ok then
				log:error(`{name}.Start falhou:`, err)
			end
		end)
	end
end

log:info(`cliente iniciado v{Version}`)
