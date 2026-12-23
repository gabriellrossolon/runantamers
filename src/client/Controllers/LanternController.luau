--!strict
-- Coloca a Lanterna de Essência (Lib/Lantern) no quadril de todo Domador e a atualiza num só loop.
-- Enchimento: o seu segue o contador do HUD (sobe junto com a essência chegando);
-- o dos outros segue o leaderstats "Ouro" (já replicado pelo SyncService). Só visual.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Lantern = require(script.Parent.Parent.Lib.Lantern)
local Trove = require(game:GetService("ReplicatedStorage").Shared.Util.Trove)

local LanternController = {}

local FAR = 140 -- studs: além disso a lanterna não balança nem atualiza (AI LOD visual)

local localPlayer = Players.LocalPlayer
local troves: { [Player]: Trove.Trove } = {}
local active: { [Model]: Player } = {}

local function essenceOf(player: Player): number
	if player == localPlayer then
		local HudController = require(script.Parent.HudController) :: any
		return HudController.shownEssence()
	end
	local stats = player:FindFirstChild("leaderstats")
	local value = stats and stats:FindFirstChild("Ouro")
	return if value and value:IsA("IntValue") then value.Value else 0
end

local function attach(player: Player, character: Model, trove: Trove.Trove)
	-- Espera o corpo montar (R15: LowerTorso; R6: Torso).
	local deadline = os.clock() + 10
	while character.Parent and not (character:FindFirstChild("LowerTorso") or character:FindFirstChild("Torso")) and os.clock() < deadline do
		task.wait(0.1)
	end
	if not character.Parent or player.Character ~= character then
		return
	end
	if Lantern.build(character) then
		active[character] = player
		trove:add(function()
			active[character] = nil
			Lantern.remove(character)
		end)
	end
end

local function track(player: Player)
	local trove = Trove.new()
	troves[player] = trove
	local current: Trove.Trove? = nil
	local function onCharacter(character: Model)
		if current then current:clean() end
		local session = Trove.new()
		current = session
		session:add(task.spawn(attach, player, character, session))
		session:add(character.AncestryChanged:Connect(function()
			if not character.Parent then
				session:clean()
			end
		end))
	end
	trove:add(player.CharacterAdded:Connect(onCharacter))
	trove:add(function()
		if current then current:clean() end
	end)
	if player.Character then
		onCharacter(player.Character)
	end
end

function LanternController.Start()
	for _, player in Players:GetPlayers() do
		track(player)
	end
	Players.PlayerAdded:Connect(track)
	Players.PlayerRemoving:Connect(function(player)
		local trove = troves[player]
		troves[player] = nil
		if trove then trove:clean() end
	end)

	RunService.RenderStepped:Connect(function(dt)
		local camera = workspace.CurrentCamera
		local eye = if camera then camera.CFrame.Position else Vector3.zero
		local now = os.clock()
		for character, player in active do
			local entry = Lantern.get(character)
			if entry and (entry.Glass.Position - eye).Magnitude < FAR then
				Lantern.step(entry, dt, now, essenceOf(player))
			end
		end
	end)
end

return LanternController
