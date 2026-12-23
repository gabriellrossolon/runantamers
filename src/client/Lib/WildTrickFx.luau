--!strict
-- Artimanhas dos selvagens (Config/WildTricks, docs/INIMIGOS.md). Só visual (cliente).
--   * aviso: medalhão com o ícone do poder ao lado do selvagem, relógio enchendo, nome embaixo,
--     brilho e partículas na cor do efeito; corte com tremida e "Interrompido!";
--   * efeito no selvagem (Wb<Efeito> no modelo): a mesma aura do efeito de equipe do jogador
--     (Lib/TeamBuffFx), para quem conhece o próprio Fortificar reconhecer o do inimigo;
--   * efeito no seu Runan (Fd<Efeito> no jogador): aura de alerta no Runan em campo de cada jogador.
-- O WorldFxController chama as funções de evento com os modelos já resolvidos.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Locale = require(Shared.Locale)
local Juice = require(script.Parent.Juice)
local Audio = require(script.Parent.Audio)
local TeamBuffFx = require(script.Parent.TeamBuffFx)
local Build = require(script.Parent.Parent.UI.Build)
local Art = require(script.Parent.Parent.UI.Art)
local Theme = require(script.Parent.Parent.UI.Theme)
local Radial = require(script.Parent.Parent.UI.Radial)

local WT = Config.WildTricks
local Classes = Config.Classes

local WildTrickFx = {}

local localPlayer = Players.LocalPlayer
local white = Color3.new(1, 1, 1)
local up = Vector3.yAxis
local key = NumberSequenceKeypoint.new
local seq = NumberSequence.new
local range = NumberRange.new
local HEAL_COLOR = Color3.fromRGB(110, 225, 120)
local BADGE = 92 -- px do medalhão

local HIT_COLOR = Color3.fromRGB(255, 125, 70)
local HEAVY_COLOR = Color3.fromRGB(255, 70, 60)

-- Cor do poder do selvagem: a do efeito que ele dá; dano puro em laranja (F em vermelho).
function WildTrickFx.color(skill: string?): Color3
	local def = skill and WT.BySkill[skill]
	if not def then
		return Theme.Bad
	end
	if def.Foe then
		return WT.FoeColor[def.Foe]
	elseif def.Self then
		return Classes.Effects[def.Self].Color
	elseif def.Hit then
		local s = Config.Skills.ById[skill :: string]
		return if s and s.Heavy then HEAVY_COLOR else HIT_COLOR
	end
	return HEAL_COLOR
end

local function topOf(model: Model): (Vector3, Vector3)
	local cf, ext = model:GetBoundingBox()
	return cf.Position, ext
end

-- AVISO -------------------------------------------------------------------------------------------
type Cast = {
	Gui: BillboardGui,
	Scale: UIScale,
	Fill: Radial.Fill,
	Icon: ImageLabel,
	Ring: UIStroke,
	Glow: Highlight,
	Model: Model,
	Start: number,
	Duration: number,
	Color: Color3,
	Conn: RBXScriptConnection?,
	Done: boolean,
}
local casts: { [string]: Cast } = {}

local function closeCast(spawnId: string, how: string)
	local c = casts[spawnId]
	if not c then
		return
	end
	casts[spawnId] = nil
	c.Done = true
	if c.Conn then
		c.Conn:Disconnect()
	end
	local gui, glow = c.Gui, c.Glow
	TweenService:Create(glow, TweenInfo.new(0.3), { FillTransparency = 1, OutlineTransparency = 1 }):Play()
	Debris:AddItem(glow, 0.35)
	if how == "Used" then
		-- Solta: o medalhão estoura para fora.
		c.Fill.Set(1)
		TweenService:Create(c.Scale, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.45 }):Play()
		for _, d in gui:GetDescendants() do
			if d:IsA("ImageLabel") then
				TweenService:Create(d, TweenInfo.new(0.26), { ImageTransparency = 1 }):Play()
			elseif d:IsA("TextLabel") then
				TweenService:Create(d, TweenInfo.new(0.26), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
			elseif d:IsA("Frame") then
				TweenService:Create(d, TweenInfo.new(0.26), { BackgroundTransparency = 1 }):Play()
			elseif d:IsA("UIStroke") then
				TweenService:Create(d, TweenInfo.new(0.26), { Transparency = 1 }):Play()
			end
		end
	elseif how == "Interrupted" then
		-- Cortado: fica cinza, treme e cai encolhendo.
		c.Fill.Color(Color3.fromRGB(120, 120, 130))
		c.Icon.ImageColor3 = Color3.fromRGB(140, 140, 150)
		c.Ring.Color = Color3.fromRGB(150, 150, 160)
		local body = c.Scale.Parent :: GuiObject
		Build.shake(body, 10)
		task.delay(0.22, function()
			TweenService:Create(c.Scale, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 0 }):Play()
		end)
	else
		TweenService:Create(c.Scale, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 0 }):Play()
	end
	Debris:AddItem(gui, 0.6)
end

-- payload: SpawnId, UserId, Skill, Delay, Impact (tempo do servidor).
function WildTrickFx.cast(payload: any, model: Model)
	closeCast(payload.SpawnId, "Silent")
	local remaining = (payload.Impact or 0) - workspace:GetServerTimeNow()
	if remaining <= 0.05 then
		return
	end
	local mine = payload.UserId == localPlayer.UserId
	local color = WildTrickFx.color(payload.Skill)
	local pos, ext = topOf(model)
	local side = math.max(ext.X, ext.Z) * 0.5
	local heavy = payload.Heavy == true -- F: medalhão maior, aviso mais longo

	local gui = Instance.new("BillboardGui")
	gui.Name = "WildTrick"
	gui.Size = UDim2.fromOffset(BADGE + 80, BADGE + 34)
	gui.StudsOffset = Vector3.new(side + 2.6, ext.Y * 0.1, 0) -- ao lado do bicho (a placa fica em cima)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = if mine then 220 else 90
	gui.ResetOnSpawn = false
	gui.Adornee = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
	local body = Build.new("Frame", {
		Name = "Body", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = gui,
	})
	local scale = Build.new("UIScale", { Scale = 0.2, Parent = body })
	local disc = Build.new("Frame", {
		Name = "Disc", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 0),
		Size = UDim2.fromOffset(BADGE, BADGE), BackgroundColor3 = Theme.BgDark, BackgroundTransparency = 0.1, Parent = body,
	}, { Build.corner(UDim.new(1, 0)) })
	local track = Build.new("Frame", {
		Name = "Track", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -6, 1, -6), BackgroundTransparency = 1, Parent = disc,
	})
	local fill = Radial.new(track, color, 0.45, 2)
	local ring = Build.stroke(color, 3, 0)
	ring.Parent = disc
	local icon = Art.icon("Skill_" .. tostring(payload.Skill), {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(BADGE - 22, BADGE - 22),
		ZIndex = 4, Parent = disc,
	})
	Build.text({
		Name = "Name", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, BADGE + 2), Size = UDim2.new(1, 0, 0, 28),
		Text = Locale.t("skill." .. tostring(payload.Skill)), TextColor3 = color:Lerp(white, 0.35), MaxTextSize = 22,
		TextStrokeTransparency = 0.1, Parent = body,
	})
	gui.Parent = Juice.folder()
	TweenService:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Scale = (if mine then 1 else 0.8) * (if heavy then 1.2 else 1) }):Play()

	-- O bicho brilha na cor da artimanha e junta energia em volta.
	local glow = Instance.new("Highlight")
	glow.Adornee = model
	glow.DepthMode = Enum.HighlightDepthMode.Occluded
	glow.FillColor, glow.OutlineColor = color, color:Lerp(white, 0.5)
	glow.FillTransparency, glow.OutlineTransparency = 0.75, 0.15
	glow.Parent = Juice.folder()
	TweenService:Create(glow, TweenInfo.new(0.28, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ FillTransparency = 0.5 }):Play()

	local c: Cast = {
		Gui = gui, Scale = scale, Fill = fill, Icon = icon, Ring = ring, Glow = glow, Model = model,
		Start = os.clock(), Duration = remaining, Color = color, Conn = nil, Done = false,
	}
	casts[payload.SpawnId] = c
	local nextMote = 0
	local pulsed = false
	c.Conn = RunService.Heartbeat:Connect(function()
		if c.Done then
			return
		end
		if not model.Parent then
			closeCast(payload.SpawnId, "Silent")
			return
		end
		local k = math.clamp((os.clock() - c.Start) / c.Duration, 0, 1)
		fill.Set(k)
		local t = os.clock()
		if t >= nextMote then
			nextMote = t + 0.22
			local p = topOf(model)
			Juice.burst(p - up * ext.Y * 0.35, color, if mine then 3 else 1, "energy", 0.7)
		end
		-- Reta final: o medalhão pulsa para avisar que vai sair.
		if k > 0.7 and not pulsed then
			pulsed = true
			TweenService:Create(icon, TweenInfo.new(0.12, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 2, true),
				{ Size = UDim2.fromOffset(BADGE - 10, BADGE - 10) }):Play()
		end
	end)
	Audio.playAt("Roar", pos, { volume = if mine then 0.55 else 0.25, pitch = if heavy then 1.0 else 1.35 })
	if mine and heavy then
		Juice.shake(0.1)
	end
	Audio.playAt("EggRise", pos, { volume = if mine then 0.35 else 0.12, pitch = 1.6 })
end

-- payload: SpawnId, UserId, Interrupted.
function WildTrickFx.cancelled(payload: any, model: Model?)
	local interrupted = payload.Interrupted == true
	closeCast(payload.SpawnId, if interrupted then "Interrupted" else "Silent")
	if not interrupted or not model or not model.Parent then
		return
	end
	local mine = payload.UserId == localPlayer.UserId
	local pos, ext = topOf(model)
	if mine then
		Juice.worldText(pos + up * (ext.Y * 0.5 + 2.2), Locale.t("trick.interrupted"), Theme.Gold, 40)
		Juice.shake(0.12)
	end
	Juice.burst(pos, Color3.fromRGB(200, 200, 210), if mine then 12 else 4, "shards", 1)
	Juice.burst(pos, Color3.fromRGB(150, 150, 160), if mine then 6 else 2, "smoke", 0.8)
	Audio.playAt("CaptureMiss", pos, { volume = if mine then 0.7 else 0.3, pitch = 1.1 })
end

-- payload: SpawnId, UserId, CreatureId, Skill, Kind, Heavy, Self?, Heal?, Damage?, Foe?, FoeMissed?, Saved?, Blocked?.
-- target = o Runan que ele mirou. projectile = a do WorldFxController. onHit = dano chegou (tranco no Runan).
local GROUND = { Dash = true, Area = true, Erupt = true, Zone = true }
function WildTrickFx.used(payload: any, model: Model, target: Model?,
	projectile: (Vector3, Vector3, Color3, number, number) -> (), onHit: () -> ())
	closeCast(payload.SpawnId, "Used")
	local mine = payload.UserId == localPlayer.UserId
	local color = WildTrickFx.color(payload.Skill)
	local heavy = payload.Heavy == true
	local pos, ext = topOf(model)
	Juice.shockwave(pos - up * ext.Y * 0.45, color, math.max(ext.X, ext.Z) + (if heavy then 10 else 6))
	if payload.Self then
		local def = Classes.Effects[payload.Self]
		if mine then
			Juice.worldText(pos + up * (ext.Y * 0.5 + 2), Locale.t("fx.pop." .. payload.Self), def.Color, 38)
		end
		Juice.burst(pos, def.Color, if mine then 16 else 5, "star", 1.2)
		Audio.playAt("EggShimmer", pos, { volume = if mine then 0.8 else 0.3, pitch = 0.85 })
	end
	if payload.Heal then
		Juice.burst(pos, HEAL_COLOR, if mine then 14 else 4, "specs", 1.2)
		Audio.playAt("Sparkle", pos, { volume = if mine then 0.7 else 0.3, pitch = 0.9 })
	end
	local aimed = payload.Damage ~= nil or payload.Foe ~= nil or payload.FoeMissed ~= nil or payload.Saved or payload.Blocked
	if not aimed or not target or not target.Parent then
		return
	end
	-- O golpe chega ao Runan: tiro/feitiço voando, ou brotando do chão (investida, área, erupção, zona).
	local tpos, text = topOf(target)
	local flight = if heavy then 0.38 else 0.3
	if GROUND[payload.Kind] then
		local feet = tpos - up * text.Y * 0.45
		task.delay(flight * 0.6, function()
			Juice.groundBreak(feet, color, if heavy then 7 else 4.5)
		end)
		flight *= 0.6
	elseif payload.Kind == "Rain" then
		projectile(tpos + up * 18, tpos, color, if heavy then 2.2 else 1.6, flight)
	else
		projectile(pos + up * ext.Y * 0.3, tpos, color, if heavy then 2.2 else 1.6, flight)
	end
	Audio.playAt(if heavy then "Roar" else "LassoThrow", pos, { volume = if mine then 0.6 else 0.25, pitch = if heavy then 0.8 else 0.75 })
	task.delay(flight, function()
		if not target.Parent then
			return
		end
		local now = topOf(target)
		local above = now + up * (text.Y * 0.5 + 1.8)
		if payload.Blocked then
			-- O escudo do Runan segurou.
			local gold = Classes.Effects.Fortify.Color
			if mine then
				Juice.worldText(above, Locale.t("trick.blocked"), gold, 38)
			end
			Juice.burst(now, gold, if mine then 14 else 4, "shards", 1.1)
			Audio.playAt("CaptureHit", now, { volume = if mine then 0.7 else 0.3, pitch = 1.6 })
			return
		end
		if payload.Saved then
			-- Trocou a tempo: o golpe passa no vazio.
			if mine then
				Juice.worldText(above, Locale.t("trick.saved"), Color3.fromRGB(170, 240, 255), 36)
			end
			Juice.burst(now, Color3.fromRGB(220, 220, 230), if mine then 6 else 2, "smoke", 0.8)
			return
		end
		Juice.impact(now, color, if heavy then 1.2 else 0.8)
		if (payload.Damage or 0) > 0 then
			onHit()
		end
		if payload.Foe then
			if mine then
				Juice.worldText(above + up * (if (payload.Damage or 0) > 0 then 1.4 else 0), Locale.t("trick.foe." .. payload.Foe), color, 36)
				Juice.flash(color, 0.14)
			end
			Audio.playAt("CaptureHit", now, { volume = if mine then 0.75 else 0.3, pitch = 0.65 })
		end
		if mine and (heavy or payload.Foe) then
			Juice.shake(if heavy then 0.3 else 0.15)
		end
	end)
end

-- Cura do selvagem: número verde subindo.
function WildTrickFx.heal(payload: any, model: Model)
	local mine = payload.UserId == localPlayer.UserId
	local pos, ext = topOf(model)
	if mine then
		Juice.worldText(pos + up * (ext.Y * 0.5 + 1.2), `+{payload.Amount}`, HEAL_COLOR, 30)
	end
	Juice.burst(pos, HEAL_COLOR, if mine then 6 else 2, "specs", 0.8)
end

-- Espinhos do selvagem devolvendo dano: lascas voam dele até o seu Runan.
function WildTrickFx.thorns(payload: any, model: Model, target: Model?)
	local color = Classes.Effects.Thorns.Color
	local mine = payload.UserId == localPlayer.UserId
	local pos = topOf(model)
	Juice.burst(pos, color, if mine then 6 else 2, "shards", 0.9)
	if target and target.Parent then
		local tpos, text = topOf(target)
		Juice.burst(tpos, color, if mine then 8 else 3, "shards", 0.8)
		if mine then
			Juice.worldText(tpos + up * (text.Y * 0.5 + 0.6), Locale.t("trick.thorns", { n = payload.Damage or 0 }), color, 28)
		end
	end
end

-- Trocou: os efeitos da artimanha saíram com o Runan.
function WildTrickFx.cleansed(payload: any, model: Model?)
	if not model or not model.Parent or payload.UserId ~= localPlayer.UserId then
		return
	end
	local pos, ext = topOf(model)
	Juice.worldText(pos + up * (ext.Y * 0.5 + 1.6), Locale.t("trick.cleansed"), Color3.fromRGB(170, 240, 255), 32)
	Juice.burst(pos, Color3.fromRGB(200, 245, 255), 10, "star", 1)
	Audio.playAt("Sparkle", pos, { volume = 0.6, pitch = 1.3 })
end

-- AURAS ------------------------------------------------------------------------------------------
local function emitter(parent: Instance, texture: string, color: Color3): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Texture = texture
	e.Color = ColorSequence.new(color:Lerp(white, 0.25), color)
	e.LightEmission = 0.6
	e.LightInfluence = 0
	e.Rotation = range(0, 360)
	e.RotSpeed = range(-60, 60)
	e.Transparency = seq({ key(0, 1), key(0.2, 0.2), key(0.75, 0.4), key(1, 1) })
	e.Parent = parent
	return e
end

-- Efeito no Runan em campo (alerta): contorno na cor + partícula própria; a Marca ganha uma mira.
local function buildFoe(model: Model, effect: string): { Instance }
	local out: { Instance } = {}
	local body = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
	if not body then
		return out
	end
	local color = WT.FoeColor[effect]
	local size = model:GetExtentsSize()
	local h = math.clamp(size.Y, 1.5, 8)
	local a = Instance.new("Attachment")
	a.Name = "WildFoe_" .. effect
	a.Parent = body
	a.WorldPosition = model:GetPivot().Position + up * size.Y * 0.45
	table.insert(out, a)
	local shell = Instance.new("Highlight")
	shell.Adornee = model
	shell.DepthMode = Enum.HighlightDepthMode.Occluded
	shell.FillColor, shell.OutlineColor = color, color:Lerp(white, 0.2)
	shell.FillTransparency, shell.OutlineTransparency = 0.85, 0.25
	shell.Parent = Juice.folder()
	TweenService:Create(shell, TweenInfo.new(0.45, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ FillTransparency = 0.7, OutlineTransparency = 0 }):Play()
	table.insert(out, shell)
	if effect == "Vulnerable" then
		-- Rachaduras: lascas vermelhas se soltando do corpo.
		local cracks = emitter(a, Juice.TEX.shards, color)
		cracks.Rate, cracks.Lifetime, cracks.Speed = 6, range(0.5, 0.8), range(1, 3)
		cracks.SpreadAngle = Vector2.new(180, 180)
		cracks.Size = seq({ key(0, h * 0.12), key(1, 0) })
		cracks.Acceleration = -up * 8
	elseif effect == "Weaken" then
		-- Névoa roxa escorrendo para baixo: a força indo embora.
		local fumes = emitter(a, Juice.PFX.fumes, color)
		fumes.Rate, fumes.Lifetime, fumes.Speed = 8, range(0.7, 1), range(0.5, 1.5)
		fumes.SpreadAngle = Vector2.new(60, 60)
		fumes.Size = seq({ key(0, h * 0.25), key(1, h * 0.45) })
		fumes.Acceleration = -up * h * 0.8
	elseif effect == "Root" then
		-- Folhas e raízes presas no chão em volta das patas.
		a.WorldPosition = model:GetPivot().Position + up * 0.4
		local leaves = emitter(a, Juice.PFX.leaf, color)
		leaves.Rate, leaves.Lifetime, leaves.Speed = 10, range(0.6, 0.9), range(1, 2.5)
		leaves.SpreadAngle = Vector2.new(70, 70)
		leaves.EmissionDirection = Enum.NormalId.Top
		leaves.Size = seq({ key(0, 0.5), key(1, 0.2) })
		local ring = emitter(a, Juice.PFX.ring, color)
		ring.Rate, ring.Lifetime, ring.Speed = 2, range(0.8, 0.8), range(0.01)
		ring.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
		ring.EmissionDirection = Enum.NormalId.Top
		ring.Size = seq({ key(0, math.max(size.X, size.Z) * 0.5), key(1, math.max(size.X, size.Z) * 0.9) })
		ring.RotSpeed = range(0)
	elseif effect == "Mark" then
		-- Mira girando em cima da cabeça: o próximo golpe vem para cá.
		local gui = Instance.new("BillboardGui")
		gui.Size = UDim2.fromOffset(54, 54)
		gui.StudsOffsetWorldSpace = Vector3.new(0, size.Y * 0.55 + 1.6, 0)
		gui.AlwaysOnTop = true
		gui.LightInfluence = 0
		gui.MaxDistance = 140
		gui.Adornee = body
		local icon = Art.icon("Skill_HunterMark", {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1),
			ImageColor3 = color:Lerp(white, 0.3), Parent = gui,
		})
		TweenService:Create(icon, TweenInfo.new(1.6, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1), { Rotation = 360 }):Play()
		TweenService:Create(icon, TweenInfo.new(0.35, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ Size = UDim2.fromScale(0.8, 0.8) }):Play()
		gui.Parent = Juice.folder()
		table.insert(out, gui)
	end
	return out
end

-- Selvagens com efeito próprio: modelo -> efeito -> visual.
local wildFx: { [Model]: { [string]: { Instance } } } = {}
-- Runan em campo de cada jogador: modelo e efeitos.
type Entry = { Model: Model?, Fx: { [string]: { Instance } } }
local foeFx: { [Player]: Entry } = {}

-- Passa a acompanhar um selvagem que ganhou efeito (o resto é lido do atributo Wb<Efeito>).
function WildTrickFx.watch(model: Model)
	if not wildFx[model] then
		wildFx[model] = {}
	end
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

local function updateWilds(now: number)
	for model, list in wildFx do
		local alive = model.Parent ~= nil
		local any = false
		for _, effect in WT.SelfOrder do
			local at = if alive then model:GetAttribute("Wb" .. effect) else nil
			local on = type(at) == "number" and at > now
			local fx = list[effect]
			if on and not fx then
				list[effect] = TeamBuffFx.buildOn(model, effect)
			elseif not on and fx then
				TeamBuffFx.release(fx)
				list[effect] = nil
			end
			any = any or on
		end
		if not any then
			wildFx[model] = nil
		end
	end
end

local function updateFoes(now: number)
	for _, player in Players:GetPlayers() do
		local busy = false
		for _, effect in WT.FoeOrder do
			if player:GetAttribute("Fd" .. effect) then
				busy = true
				break
			end
		end
		local entry = foeFx[player]
		if not busy and not entry then
			continue
		end
		if not entry then
			entry = { Model = nil, Fx = {} }
			foeFx[player] = entry
		end
		local model = activeModel(player)
		if model ~= entry.Model then
			for effect, list in entry.Fx do
				TeamBuffFx.release(list)
				entry.Fx[effect] = nil
			end
			entry.Model = model
		end
		for _, effect in WT.FoeOrder do
			local at = player:GetAttribute("Fd" .. effect)
			local on = type(at) == "number" and at > now
			local list = entry.Fx[effect]
			if on and not list and model then
				entry.Fx[effect] = buildFoe(model, effect)
			elseif not on and list then
				TeamBuffFx.release(list)
				entry.Fx[effect] = nil
			end
		end
		if not busy and next(entry.Fx) == nil then
			foeFx[player] = nil
		end
	end
end

function WildTrickFx.start()
	Players.PlayerRemoving:Connect(function(player)
		local entry = foeFx[player]
		if entry then
			for _, list in entry.Fx do
				TeamBuffFx.release(list)
			end
			foeFx[player] = nil
		end
	end)
	local nextCheck = 0
	RunService.Heartbeat:Connect(function()
		local t = os.clock()
		if t < nextCheck then
			return
		end
		nextCheck = t + 0.15
		local now = workspace:GetServerTimeNow()
		updateWilds(now)
		updateFoes(now)
	end)
end

return WildTrickFx
