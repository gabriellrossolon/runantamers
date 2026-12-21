--!nocheck
-- Diretor de câmera para vídeos promocionais (trailer, reels, prints).
-- NÃO faz parte do jogo: roda só no CLIENTE de um Play no Studio, colado via MCP execute_luau
-- (datamodel Client). Instala `shared.Director`; chamadas seguintes usam `shared.Director.*`.
-- Tudo é visual e local: não toca no servidor, no perfil nem no place. Parar o Play desfaz tudo.
--
-- Uso típico:
--   local D = shared.Director
--   D.clean(true)                         -- some HUD, botões de toque, nomes e chat
--   D.grade("warm")                       -- color grading de cinema (D.grade(nil) tira)
--   D.orbit({ target = model, radius = 14, height = 5, from = 0, to = 60, time = 4, fov = 50 })
--   D.path({ {cf=CFrame..., fov=60}, {cf=CFrame..., fov=45} }, 3, "Sine")
--   D.follow({ target = char, offset = Vector3.new(0, 4, 12), lookOffset = Vector3.new(0,2,0), time = 5 })
--   D.wait()                              -- espera o plano atual acabar
--   D.shake(0.6, 0.5)                     -- tremida (intensidade, segundos)
--   D.release()                           -- devolve a câmera ao jogo
-- `target` pode ser Vector3, BasePart, Model ou função que devolve Vector3.

local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local StarterGui = game:GetService("StarterGui")
local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")

local D = shared.Director or {}
shared.Director = D

local BIND = "PromoDirector"
local cam = workspace.CurrentCamera
local current = nil -- { update = fn(alpha, dt) -> (CFrame, fov), t0, time, done }
local shakeAmp, shakeUntil = 0, 0

local function pos(target)
	local kind = typeof(target)
	if kind == "Vector3" then return target end
	if kind == "function" then return target() end
	if kind == "Instance" then
		if target:IsA("BasePart") then return target.Position end
		if target:IsA("Model") then return target:GetPivot().Position end
		if target:IsA("Attachment") then return target.WorldPosition end
	end
	return Vector3.zero
end
D.pos = pos

local function ease(style, a)
	if style == "Linear" then return a end
	return TweenService:GetValue(a, Enum.EasingStyle[style or "Sine"], Enum.EasingDirection.InOut)
end

local function step(dt)
	if not current then return end
	local a = math.clamp((os.clock() - current.t0) / current.time, 0, 1)
	local cf, fov = current.update(ease(current.ease, a), a, dt)
	if os.clock() < shakeUntil then
		local k = shakeAmp * ((shakeUntil - os.clock()) / math.max(0.01, current.shakeLen or 0.5))
		local t = os.clock() * 38
		cf = cf * CFrame.Angles(math.noise(t, 1) * 0.03 * k, math.noise(t, 2) * 0.03 * k, math.noise(t, 3) * 0.02 * k)
	end
	cam.CameraType = Enum.CameraType.Scriptable
	cam.CFrame = cf
	if fov then cam.FieldOfView = fov end
	if a >= 1 and not current.hold then current.done = true end
end

local function start(update, time, style, hold)
	RunService:UnbindFromRenderStep(BIND)
	current = { update = update, t0 = os.clock(), time = math.max(0.01, time), ease = style, hold = hold ~= false, done = false }
	RunService:BindToRenderStep(BIND, Enum.RenderPriority.Last.Value, step)
	return current
end

-- Caminho por quadros-chave (CFrame + fov), interpolado com easing no tempo total.
function D.path(keys, time, style)
	local n = #keys
	return start(function(e)
		local x = e * (n - 1)
		local i = math.clamp(math.floor(x) + 1, 1, math.max(1, n - 1))
		local f = if n == 1 then 0 else x - (i - 1)
		local A, B = keys[i], keys[math.min(n, i + 1)]
		local fov = (A.fov or 60) + ((B.fov or A.fov or 60) - (A.fov or 60)) * f
		return A.cf:Lerp(B.cf, f), fov
	end, time, style)
end

-- Órbita em volta de um alvo (graus), com raio/altura/fov podendo variar do início ao fim.
function D.orbit(o)
	local r0, r1 = o.radius or 14, o.radius1 or o.radius or 14
	local h0, h1 = o.height or 4, o.height1 or o.height or 4
	local f0, f1 = o.fov or 55, o.fov1 or o.fov or 55
	local look = o.lookOffset or Vector3.new(0, 2, 0)
	return start(function(e)
		local c = pos(o.target)
		local ang = math.rad((o.from or 0) + ((o.to or 90) - (o.from or 0)) * e)
		local r, h = r0 + (r1 - r0) * e, h0 + (h1 - h0) * e
		local eye = c + Vector3.new(math.sin(ang) * r, h, math.cos(ang) * r)
		return CFrame.lookAt(eye, c + look), f0 + (f1 - f0) * e
	end, o.time or 4, o.ease or "Sine")
end

-- Segue um alvo em movimento com deslocamento no espaço do alvo (ou do mundo se world=true).
function D.follow(o)
	local smooth = nil
	return start(function(e, _, dt)
		local t = o.target
		local base = if typeof(t) == "Instance" and t:IsA("Model") then t:GetPivot() elseif typeof(t) == "Instance" then t.CFrame else CFrame.new(pos(t))
		local off = o.offset or Vector3.new(0, 4, 12)
		if o.offset1 then off = off:Lerp(o.offset1, e) end
		local eye = if o.world then base.Position + off else (base * CFrame.new(off)).Position
		smooth = if smooth then smooth:Lerp(eye, math.clamp((dt or 0.016) * (o.stiff or 8), 0, 1)) else eye
		local f = (o.fov or 55) + ((o.fov1 or o.fov or 55) - (o.fov or 55)) * e
		return CFrame.lookAt(smooth, base.Position + (o.lookOffset or Vector3.new(0, 2, 0))), f
	end, o.time or 5, "Linear")
end

-- Dolly: câmera vai de A até B olhando de lookA até lookB.
function D.dolly(o)
	return start(function(e)
		local eye = pos(o.from):Lerp(pos(o.to), e)
		local look = pos(o.lookFrom or o.look):Lerp(pos(o.lookTo or o.look or o.lookFrom), e)
		return CFrame.lookAt(eye, look), (o.fov or 55) + ((o.fov1 or o.fov or 55) - (o.fov or 55)) * e
	end, o.time or 3, o.ease or "Sine")
end

function D.shake(amp, len)
	shakeAmp, shakeUntil = amp or 0.6, os.clock() + (len or 0.5)
	if current then current.shakeLen = len or 0.5 end
end

function D.wait()
	while current and not current.done and os.clock() - current.t0 < current.time do task.wait() end
end

-- O MCP execute_luau desfaz mudanças de CameraType ao fim de cada chamada; por isso o retorno
-- ao Custom é adiado para depois que a chamada termina.
function D.release()
	RunService:UnbindFromRenderStep(BIND)
	current = nil
	cam.FieldOfView = 70
	task.delay(0.4, function()
		if not current then
			cam.CameraType = Enum.CameraType.Custom
			local h = Players.LocalPlayer.Character and Players.LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
			if h then cam.CameraSubject = h end
		end
	end)
end

-- HUD limpa: ScreenGuis do jogo, CoreGui, botões de toque e (opcional) nomes/billboards.
-- ATENÇÃO: D.clean(false) restaura um retrato antigo do Enabled de cada HUD; se o jogo mudou de estado
-- no meio (fim de diálogo, cutscene), pode religar algo velho. Para voltar a jogar com HUD, prefira
-- reiniciar o Play. Use D.clean(true) só em sessões de gravação cinematográfica.
D._saved = D._saved or {}
function D.clean(on, keepBillboards)
	local pg = Players.LocalPlayer:WaitForChild("PlayerGui")
	if on then
		for _, g in pg:GetChildren() do
			if (g:IsA("ScreenGui") or (not keepBillboards and g:IsA("BillboardGui"))) and D._saved[g] == nil then
				D._saved[g] = g.Enabled
				g.Enabled = false
			end
		end
		if not keepBillboards then
			for _, b in workspace:GetDescendants() do
				if b:IsA("BillboardGui") and b.Enabled and D._saved[b] == nil then
					D._saved[b] = true
					b.Enabled = false
				end
			end
		end
		pcall(function() StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, false) end)
		pcall(function() GuiService.TouchControlsEnabled = false end)
		-- O jogo religa HUDs sozinho (tutorial, cutscenes): reaplica a cada frame. D.allow(name) libera uma.
		D._cleanOn = true
		D._watch = D._watch or RunService.RenderStepped:Connect(function()
			if not D._cleanOn then return end
			for _, g in pg:GetChildren() do
				if g:IsA("LayerCollector") and g.Enabled and not (D._allow or {})[g.Name] then
					if D._saved[g] == nil then D._saved[g] = true end
					g.Enabled = false
				end
			end
			-- Plaquinhas de nome das criaturas (o jogo religa a cada frame).
			if not keepBillboards then
				local wild = workspace:FindFirstChild("World") and workspace.World:FindFirstChild("WildCreatures")
				for _, folder in { wild, workspace:FindFirstChild("Followers") } do
					if folder then
						for _, b in folder:GetDescendants() do
							-- Enabled o jogo religa depois de nós; MaxDistance ele não mexe.
							if b:IsA("BillboardGui") and b.MaxDistance > 0.01 then
								D._maxd = D._maxd or {}
								if D._maxd[b] == nil then D._maxd[b] = b.MaxDistance end
								b.MaxDistance = 0.01
							end
						end
					end
				end
			end
		end)
	else
		D._cleanOn = false
		for g, was in D._saved do if g.Parent then g.Enabled = was end end
		D._saved = {}
		for b, m in D._maxd or {} do if b.Parent then b.MaxDistance = m end end
		D._maxd = {}
		pcall(function() StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, true) end)
		pcall(function() StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Chat, true) end)
	end
end

-- Libera uma ScreenGui específica mesmo com a HUD limpa (ex.: "Battle" numa cena de gameplay).
function D.allow(name, on)
	D._allow = D._allow or {}
	D._allow[name] = on ~= false
	local g = Players.LocalPlayer.PlayerGui:FindFirstChild(name)
	if g and D._saved[g] ~= nil then g.Enabled = on ~= false and D._saved[g] or false end
end

-- Color grading de cinema (só cliente). nil remove.
local GRADES = {
	warm = { b = 0.03, c = 0.12, s = 0.18, tint = Color3.fromRGB(255, 244, 228), bloom = 0.55, dof = 0 },
	epic = { b = -0.02, c = 0.2, s = 0.22, tint = Color3.fromRGB(255, 240, 225), bloom = 0.8, dof = 0 },
	night = { b = -0.05, c = 0.18, s = 0.05, tint = Color3.fromRGB(215, 225, 255), bloom = 0.9, dof = 0 },
	hero = { b = 0.02, c = 0.15, s = 0.2, tint = Color3.fromRGB(255, 246, 232), bloom = 0.6, dof = 1 },
}
function D.grade(name, dofFocus)
	for _, n in { "PromoCC", "PromoBloom", "PromoDOF" } do
		local e = Lighting:FindFirstChild(n); if e then e:Destroy() end
	end
	local g = name and GRADES[name]
	if not g then return end
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name, cc.Brightness, cc.Contrast, cc.Saturation, cc.TintColor = "PromoCC", g.b, g.c, g.s, g.tint
	cc.Parent = Lighting
	local bl = Instance.new("BloomEffect")
	bl.Name, bl.Intensity, bl.Size, bl.Threshold = "PromoBloom", g.bloom, 28, 0.92
	bl.Parent = Lighting
	if g.dof > 0 or dofFocus then
		local d = Instance.new("DepthOfFieldEffect")
		d.Name, d.FarIntensity, d.NearIntensity, d.FocusDistance, d.InFocusRadius = "PromoDOF", 0.35, 0, dofFocus or 18, 14
		d.Parent = Lighting
	end
end

return D
