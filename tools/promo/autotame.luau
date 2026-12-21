--!nocheck
-- Automação de gameplay para gravar vídeos: luta contra um selvagem e DOMA (ou só luta).
-- Roda no CLIENTE de um Play no Studio via MCP execute_luau. Usa só as mesmas intenções que a UI
-- manda (remotes de magia/poder/comida/tentativa); o servidor valida tudo como num jogo normal.
-- Requer `_G.target` = Model do selvagem (em Workspace.World.WildCreatures).
-- Parâmetros em _G.tameOpts: { food = "Veg3", tame = true, keepFighting = 0.45 }
--   food: id da comida (Config.Food); tame=false para só lutar até atordoar.
-- Devolve um log. O minigame aperta Espaço (VirtualInputManager) quando o marcador está no centro da
-- zona; se o VIM não existir, manda a tentativa direto pelo remote.

local Players = game:GetService("Players")
local Net = require(game.ReplicatedStorage.Shared.Net)
local opts = _G.tameOpts or {}
local food = opts.food or "Veg3"
local keepFighting = opts.keepFighting or 0.45
local player = Players.LocalPlayer
local char = player.Character
local hrp, hum = char.HumanoidRootPart, char.Humanoid
local t = _G.target
local log = {}
local function say(s) table.insert(log, string.format("%.1f %s", os.clock() - (_G.__t0 or os.clock()), s)) end
_G.__t0 = os.clock()

local session, ended = nil, nil
local c1 = Net.event("CaptureStarted").OnClientEvent:Connect(function(p) session = p end)
local c2 = Net.event("CaptureEnded").OnClientEvent:Connect(function(p) ended = p or true end)
local c3 = Net.event("CaptureUpdate").OnClientEvent:Connect(function(p) say("update " .. tostring(p and p.Result or p and p.Hits or "")) end)

local function cast()
	Net.event("BattleSpell"):FireServer("Begin")
	task.wait(0.8)
	local cf = t:GetBoundingBox()
	Net.event("BattleSpell"):FireServer((cf.Position - (hrp.Position + Vector3.yAxis * 1.5)).Unit)
end

-- 1) chega perto (9 studs) e abre a luta
local tp = t:GetPivot().Position
if (hrp.Position - tp).Magnitude > 10 then
	hum:MoveTo(tp + (hrp.Position - tp).Unit * 9)
	hum.MoveToFinished:Wait()
end
hrp.CFrame = CFrame.lookAt(hrp.Position, Vector3.new(tp.X, hrp.Position.Y, tp.Z))
local prompt = t.Body:FindFirstChild("TamePrompt")
if not prompt.Enabled then cast() end

-- 2) luta até o atordoamento (poderes enquanto a vida > keepFighting)
local slot, t0 = 1, os.clock()
while os.clock() - t0 < 45 and not prompt.Enabled do
	local hp, mx = t:GetAttribute("HP") or 0, t:GetAttribute("MaxHP") or 1
	if hp > mx * keepFighting then
		Net.event("BattleSkill"):FireServer(slot)
		slot = slot % 3 + 1
	end
	task.wait(0.6)
end
say("stun=" .. tostring(prompt.Enabled))
if not prompt.Enabled or opts.tame == false then
	c1:Disconnect(); c2:Disconnect(); c3:Disconnect()
	return table.concat(log, "\n")
end

-- 3) domar: chega a 6 studs, aciona o prompt, escolhe a comida
tp = t:GetPivot().Position
hum:MoveTo(tp + (hrp.Position - tp).Unit * 6)
task.wait(0.8)
prompt:InputHoldBegin(); task.wait(0.2); prompt:InputHoldEnd()
task.wait(1.2)
Net.event("CaptureFeed"):FireServer(food)
say("food " .. food)
local w = os.clock()
while not session and os.clock() - w < 6 do task.wait() end
if not session then say("sem sessão"); c1:Disconnect(); c2:Disconnect(); c3:Disconnect(); return table.concat(log, "\n") end
say("session " .. tostring(session.SessionId))

-- 4) minigame: aperta no centro da zona
local okVim, vim = pcall(function() return game:GetService("VirtualInputManager") end)
local root = player.PlayerGui.Capture.Root
local ind = root:FindFirstChild("Indicator", true)
local zone = root:FindFirstChild("Zone", true)
local last = false
w = os.clock()
while not ended and os.clock() - w < 40 do
	local ip = ind.AbsolutePosition.X + ind.AbsoluteSize.X / 2
	local zc = zone.AbsolutePosition.X + zone.AbsoluteSize.X / 2
	local inside = math.abs(ip - zc) < zone.AbsoluteSize.X * 0.22
	if inside and not last and root.Visible ~= false then
		local sent = false
		if okVim then
			sent = pcall(function()
				vim:SendKeyEvent(true, Enum.KeyCode.Space, false, game)
				task.wait(0.03)
				vim:SendKeyEvent(false, Enum.KeyCode.Space, false, game)
			end)
		end
		if not sent then Net.event("CaptureAttempt"):FireServer(session.SessionId) end
		say("hit " .. (sent and "vim" or "remote"))
		task.wait(0.5)
	end
	last = inside
	task.wait()
end
say("ended " .. tostring(ended ~= nil))
c1:Disconnect(); c2:Disconnect(); c3:Disconnect()
return table.concat(log, "\n")
