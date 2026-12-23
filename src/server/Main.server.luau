--!strict
-- Ponto de entrada do servidor. Arquitetura Services: cada módulo em Services/ expõe
-- Init() (prepara estado, sem depender de outros) e Start() (conecta eventos e loops).
-- A ordem abaixo respeita dependências.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Version = require(Shared.Version)
local Net = require(Shared.Net)
local Log = require(Shared.Util.Log)
local ConfigCheck = require(script.Parent.Lib.ConfigCheck)

local log = Log.new("Main")

local ORDER = {
	"DataService",
	"SyncService",
	"TalentService",
	"SettingsService",
	"SpellBookService",
	"FollowerService",
	"InventoryService",
	"EconomyService",
	"ForageService",
	"SpawnService",
	"CaptureService",
	"TeamService",
	"FusionService",
	"TamerService",
	"SkillService",
	"CombatService",
	"WildAIService",
	"PortalService",
	"MountService",
	"RecallService",
	"EggService",
	"NestService",
	"HospitalService",
	"LabService",
	"DevService",
}

local problems = ConfigCheck.run()
if #problems > 0 then
	error("Configuração inválida:\n- " .. table.concat(problems, "\n- "))
end

Net.setup()

local started = os.clock()
local services = {}
for _, name in ORDER do
	services[name] = require(script.Parent.Services:FindFirstChild(name) :: ModuleScript)
end
for _, name in ORDER do
	local s = services[name]
	if s.Init then
		s.Init()
	end
end
-- Cada Start na sua thread (na ordem): um serviço que espera algo ou falha não trava os outros.
for _, name in ORDER do
	local s = services[name]
	if s.Start then
		task.spawn(function()
			local ok, err = pcall(s.Start)
			if not ok then
				log:error(`{name}.Start falhou: {err}`)
			end
		end)
	end
end

log:info(`servidor iniciado v{Version} em {math.floor((os.clock() - started) * 1000)}ms`)

if game:GetService("RunService"):IsStudio() then
	task.spawn(require(script.Parent.Lib.SelfTest).run)
end
