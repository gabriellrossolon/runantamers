--!strict
local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Scene = require(Shared.Util.PortalScene)
local cfg = require(Shared.Config.Portal)
local Juice = require(script.Parent.Juice)
local player = Players.LocalPlayer
local Arrival = {}

-- Câmera no enquadramento final ainda com a tela coberta. O foco da simulação
-- continua na origem até o servidor receber a confirmação do cliente.
function Arrival.frame(camera: Camera, target: CFrame)
	local eye = target.Position - target.LookVector * 12 + Vector3.yAxis * 5.5
	local focus = target.Position + Vector3.yAxis * 1.4
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = CFrame.lookAt(eye, focus)
	camera.Focus = CFrame.new(focus)
end

function Arrival.prepare(payload: any, valid: () -> boolean): boolean
	local pos = payload.Target.Position
	local camera = workspace.CurrentCamera
	if not camera then return false end
	Arrival.frame(camera, payload.Target)
	local params = RaycastParams.new()
	params.RespectCanCollide = true
	local start = os.clock()
	local nextScan, frames, changed = 0, 0, start
	local loaded, complete = false, false
	local seen: { [Instance]: boolean } = {}
	local pending = 0
	local failed = false
	local function warm(assets: { Instance })
		if #assets == 0 then return end
		pending += 1
		task.spawn(function()
			local ok = pcall(function() ContentProvider:PreloadAsync(assets) end)
			if not ok then failed = true end
			pending -= 1
			changed = os.clock()
		end)
	end
	local textures = {}
	for _, id in { Juice.PFX.sparkle, Juice.PFX.ring, Juice.PFX.circle, Juice.PFX.ritual, Juice.PFX.glow } do
		local emitter = Instance.new("ParticleEmitter")
		emitter.Texture = id
		table.insert(textures, emitter)
	end
	warm(textures)
	while valid() and os.clock() - start < cfg.Timeout - 6 do
		RunService.PreRender:Wait()
		if not valid() or failed then break end
		local now = os.clock()
		if now >= nextScan then
			nextScan = now + 0.2
			local counts, nearby = Scene.scan(pos)
			local assets: { Instance } = {}
			for _, part in nearby do
				if not seen[part] then
					seen[part] = true
					changed = now
					if part:IsA("MeshPart") or part:IsA("UnionOperation") or #part:GetChildren() > 0 then
						table.insert(assets, part)
					end
				end
			end
			warm(assets)
			local world = workspace:FindFirstChild("World")
			local marker = world and world:FindFirstChild("Arrival_" .. payload.World, true)
			complete = marker ~= nil and Scene.complete(payload.Expected, counts)
				and workspace:Raycast(pos, -Vector3.yAxis * 12, params) ~= nil
		end
		if complete and pending == 0 then
			frames += 1
			if frames >= cfg.SceneFrames and now - start >= cfg.SceneTime and now - changed >= cfg.QuietTime then
				loaded = true
				break
			end
		else
			frames = 0
			changed = now
		end
	end
	for _, texture in textures do texture:Destroy() end
	return loaded
end

function Arrival.settle(payload: any, destination: string, valid: () -> boolean): boolean
	local deadline = os.clock() + 2.5
	local start: number? = nil
	local frames = 0
	repeat
		RunService.PreRender:Wait()
		if not valid() then return false end
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local camera = workspace.CurrentCamera
		if root and camera and player:GetAttribute("World") == destination
			and (root.Position - payload.Target.Position).Magnitude < 1.5 then
			if not start then
				start = os.clock()
				Arrival.frame(camera, payload.Target)
				-- A câmera padrão também precisa resolver zoom e obstruções antes de abrir.
				camera.CameraType = Enum.CameraType.Custom
			end
			frames += 1
			if frames >= 8 and os.clock() - start >= cfg.SettleTime then return true end
		else
			start, frames = nil, 0
		end
	until os.clock() > deadline
	return false
end

return Arrival
