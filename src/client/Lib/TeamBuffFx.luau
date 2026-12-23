--!strict
-- Efeitos de equipe no corpo (Config/Classes): o servidor publica Tm<Efeito> = fim (tempo do servidor) no
-- jogador; aqui o Runan EM CAMPO desse jogador ganha o visual, para todos verem. Na troca, o visual
-- passa para quem entrou (o efeito é do time, não do Runan). Fortificar também contorna o Domador.
-- Só visual.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local Shared = game:GetService("ReplicatedStorage").Shared
local Classes = require(Shared.Config.Classes)
local Juice = require(script.Parent.Juice)

local TeamBuffFx = {}

local white = Color3.new(1, 1, 1)
local up = Vector3.yAxis
local key = NumberSequenceKeypoint.new
local seq = NumberSequence.new
local range = NumberRange.new

type Entry = { Model: Model?, Character: Model?, Fx: { [string]: { Instance } } }
local entries: { [Player]: Entry } = {}

local function emitter(parent: Instance, texture: string, color: Color3): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Texture = texture
	e.Color = ColorSequence.new(color:Lerp(white, 0.3), color)
	e.LightEmission = 0.7
	e.LightInfluence = 0
	e.Rotation = range(0, 360)
	e.RotSpeed = range(-60, 60)
	e.Transparency = seq({ key(0, 1), key(0.2, 0.2), key(0.75, 0.4), key(1, 1) })
	e.Parent = parent
	return e
end

local function activeModel(player: Player): Model?
	local id = player:GetAttribute("ActiveCreature")
	local folder = workspace:FindFirstChild("Followers")
	local mine = folder and folder:FindFirstChild(tostring(player.UserId))
	if not id or not mine then
		return nil
	end
	for _, m in mine:GetChildren() do
		if m:IsA("Model") and m:GetAttribute("CreatureId") == id then
			return m
		end
	end
	return nil
end

local function build(model: Model, effect: string): { Instance }
	local out: { Instance } = {}
	local body = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
	if not body then
		return out
	end
	local color = Classes.Effects[effect].Color
	local size = model:GetExtentsSize()
	local h = math.clamp(size.Y, 1.5, 8)
	local a = Instance.new("Attachment")
	a.Name = "TeamBuff_" .. effect
	a.Parent = body
	a.WorldPosition = model:GetPivot().Position + up * size.Y * 0.45
	table.insert(out, a)
	if effect == "Fortify" then
		-- Casca dourada: contorno e hexágonos subindo devagar.
		local shell = Instance.new("Highlight")
		shell.Adornee = model
		shell.DepthMode = Enum.HighlightDepthMode.Occluded
		shell.FillColor, shell.OutlineColor = color, color:Lerp(white, 0.4)
		shell.FillTransparency, shell.OutlineTransparency = 0.82, 0.1
		shell.Parent = Juice.folder()
		TweenService:Create(shell, TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ FillTransparency = 0.7, OutlineTransparency = 0.35 }):Play()
		table.insert(out, shell)
		local hex = emitter(a, Juice.PFX.hexagon, color)
		hex.Rate, hex.Lifetime, hex.Speed = 3, range(1, 1.4), range(0.5, 1)
		hex.SpreadAngle = Vector2.new(180, 180)
		hex.Size = seq({ key(0, h * 0.18), key(1, h * 0.32) })
		hex.Acceleration = up * 1.5
	elseif effect == "Empower" then
		-- Aura vermelha subindo e luz pulsando.
		local aura = emitter(a, Juice.PFX.fumes, color)
		aura.Rate, aura.Lifetime, aura.Speed = 10, range(0.5, 0.8), range(h * 0.6, h)
		aura.SpreadAngle = Vector2.new(25, 25)
		aura.Size = seq({ key(0, h * 0.3), key(1, 0) })
		aura.Acceleration = up * h
		local motes = emitter(a, Juice.TEX.spark, color)
		motes.Rate, motes.Lifetime, motes.Speed = 6, range(0.4, 0.6), range(h, h * 1.6)
		motes.Size = seq(0.35, 0)
		local light = Instance.new("PointLight")
		light.Color, light.Range, light.Brightness = color, h * 2, 1.2
		light.Parent = a
		TweenService:Create(light, TweenInfo.new(0.35, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Brightness = 0.5 }):Play()
	elseif effect == "Haste" then
		-- Rajadas de vento em volta do corpo.
		local wind = emitter(a, Juice.PFX.wind, color)
		wind.Rate, wind.Lifetime, wind.Speed = 7, range(0.3, 0.45), range(h * 1.5, h * 2.5)
		wind.SpreadAngle = Vector2.new(180, 20)
		wind.Size = seq({ key(0, h * 0.5), key(1, h * 0.2) })
		wind.Orientation = Enum.ParticleOrientation.VelocityParallel
		wind.RotSpeed = range(0)
	elseif effect == "Thorns" then
		-- Lascas verdes girando rente ao corpo.
		local shards = emitter(a, Juice.TEX.shards, color)
		shards.Rate, shards.Lifetime, shards.Speed = 8, range(0.4, 0.7), range(h * 0.8, h * 1.3)
		shards.SpreadAngle = Vector2.new(180, 180)
		shards.Size = seq({ key(0, 0.5), key(1, 0) })
		shards.Drag = 4
	elseif effect == "Inspire" then
		-- Brilho rosa subindo em espiral: a canção ainda ecoa para quem entrar.
		local notes = emitter(a, Juice.PFX.sparkle, color)
		notes.Rate, notes.Lifetime, notes.Speed = 5, range(0.9, 1.3), range(1, 2)
		notes.SpreadAngle = Vector2.new(40, 40)
		notes.Size = seq({ key(0, 0.6), key(1, 0) })
		notes.Acceleration = up * 2
		notes.RotSpeed = range(-180, 180)
	end
	return out
end

local function drop(list: { Instance })
	for _, item in list do
		if item:IsA("Attachment") then
			for _, e in item:GetChildren() do
				if e:IsA("ParticleEmitter") then
					e.Enabled = false
				elseif e:IsA("PointLight") then
					e:Destroy()
				end
			end
			Debris:AddItem(item, 1.5)
		elseif item:IsA("Highlight") then
			TweenService:Create(item, TweenInfo.new(0.25), { FillTransparency = 1, OutlineTransparency = 1 }):Play()
			Debris:AddItem(item, 0.3)
		else
			item:Destroy()
		end
	end
end

-- Mesmo visual num modelo qualquer: o selvagem usa nas artimanhas (Lib/WildTrickFx).
TeamBuffFx.buildOn = build
TeamBuffFx.release = drop

-- Contorno dourado no Domador enquanto Fortificado (Fortificar protege ele também).
local function tamerShell(entry: Entry, player: Player, on: boolean)
	local character = player.Character
	local list = entry.Fx.TamerFortify
	if list and (not on or entry.Character ~= character) then
		drop(list)
		entry.Fx.TamerFortify = nil
		list = nil
	end
	if on and not list and character then
		local color = Classes.Effects.Fortify.Color
		local shell = Instance.new("Highlight")
		shell.Adornee = character
		shell.DepthMode = Enum.HighlightDepthMode.Occluded
		shell.FillColor, shell.OutlineColor = color, color:Lerp(white, 0.4)
		shell.FillTransparency, shell.OutlineTransparency = 0.9, 0.3
		shell.Parent = Juice.folder()
		entry.Fx.TamerFortify = { shell }
		entry.Character = character
	end
end

local function update(player: Player)
	local entry = entries[player]
	if not entry then
		entry = { Model = nil, Character = nil, Fx = {} }
		entries[player] = entry
	end
	local now = workspace:GetServerTimeNow()
	local model = activeModel(player)
	if model ~= entry.Model then
		-- Troca de Runan: o visual muda de corpo.
		for effect, list in entry.Fx do
			if effect ~= "TamerFortify" then
				drop(list)
				entry.Fx[effect] = nil
			end
		end
		entry.Model = model
	end
	for _, effect in Classes.TeamOrder do
		local at = player:GetAttribute("Tm" .. effect)
		local on = type(at) == "number" and at > now
		local list = entry.Fx[effect]
		if on and not list and model then
			entry.Fx[effect] = build(model, effect)
		elseif not on and list then
			drop(list)
			entry.Fx[effect] = nil
		end
	end
	local fortify = player:GetAttribute("TmFortify")
	tamerShell(entry, player, type(fortify) == "number" and fortify > now)
end

local function forget(player: Player)
	local entry = entries[player]
	if entry then
		for _, list in entry.Fx do
			drop(list)
		end
		entries[player] = nil
	end
end

function TeamBuffFx.start()
	Players.PlayerRemoving:Connect(forget)
	local nextCheck = 0
	RunService.Heartbeat:Connect(function()
		local t = os.clock()
		if t < nextCheck then
			return
		end
		nextCheck = t + 0.15
		for _, player in Players:GetPlayers() do
			local busy = player:GetAttribute("TmFortify") or player:GetAttribute("TmEmpower") or player:GetAttribute("TmHaste")
				or player:GetAttribute("TmThorns") or player:GetAttribute("TmInspire")
			if busy or entries[player] then
				update(player)
				local entry = entries[player]
				if entry and not busy and next(entry.Fx) == nil then
					entries[player] = nil
				end
			end
		end
	end)
end

return TeamBuffFx
