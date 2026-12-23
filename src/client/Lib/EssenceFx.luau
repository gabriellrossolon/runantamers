--!strict
-- Execução: o Runan derrotado se desfaz num FLUXO de essência que corre até o Domador que o venceu.
-- Mesmo formato do DefeatFx: devolve um passo (now) -> terminou? (WorldFxController.flights).
--   0,00–0,30 s: trava branco (impacto) e começa a flutuar.
--   0,30–1,60 s: três correntes de luz entrelaçadas saem do corpo em arco e entram na LANTERNA do Domador
--                (Lib/Lantern; sem lanterna, no peito); o corpo se desfaz de baixo para cima; cada gole pulsa a lanterna.
--   1,60–2,00 s: a cauda da corrente "solta" do chão e é sugada; a lanterna dá um clarão (gulp) e anel no chão.
-- onAbsorb(fração): chamado em pulsos enquanto a essência chega (soma 1); o HUD sobe ao vivo.
-- Só visual; o servidor já deu a recompensa.

local Players = game:GetService("Players")

local Juice = require(script.Parent.Juice)
local Audio = require(script.Parent.Audio)
local Lantern = require(script.Parent.Lantern)

local WHITE = Color3.new(1, 1, 1)
local ESSENCE = Color3.fromRGB(120, 245, 220)

local FLOW_START, FLOW_END, DONE = 0.3, 1.6, 2.0
local TICKS = 14 -- pulsos do contador enquanto a essência chega

local function characterOf(userId: number?): Model?
	local player = userId and Players:GetPlayerByUserId(userId)
	return player and player.Character
end

local function rootOf(character: Model?): BasePart?
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function anchorPart(folder: Instance): BasePart
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Transparency = 1
	p.Size = Vector3.one * 0.2
	p.Parent = folder
	return p
end

local function attach(parent: BasePart): Attachment
	local a = Instance.new("Attachment")
	a.Axis = Vector3.yAxis -- a curva do feixe sobe (arco), e não vai de lado
	a.SecondaryAxis = Vector3.xAxis
	a.Parent = parent
	return a
end

return function(model: Model, ground: Vector3, color: Color3, ownerUserId: number?, onAbsorb: ((number) -> ())?, fall: number?): (number) -> boolean
	local start = os.clock()
	local pivot = model:GetPivot()
	local _, size = model:GetBoundingBox()
	local height = math.max(size.Y, 1)
	local pieces: { BasePart } = {}
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			item.CanCollide, item.CanTouch, item.CanQuery = false, false, false
			if item.Transparency < 1 then
				table.insert(pieces, item)
			end
		elseif item:IsA("BillboardGui") or item:IsA("ParticleEmitter") or item:IsA("Highlight") then
			item.Enabled = false
		end
	end
	local glow = Instance.new("Highlight")
	glow.FillColor = WHITE
	glow.OutlineColor = color:Lerp(WHITE, 0.4)
	glow.FillTransparency = 0.05
	glow.DepthMode = Enum.HighlightDepthMode.Occluded
	glow.Parent = model
	local tint = color:Lerp(WHITE, 0.2)
	local center = ground + Vector3.yAxis * height * 0.5
	local mine = ownerUserId == Players.LocalPlayer.UserId
	Juice.burst(center, WHITE, if mine then 14 else 5, "spark", 1.1)
	Audio.playAt("Hit", ground, { volume = 0.7, pitch = 0.62 })

	-- Corrente: origem no corpo, ponta no peito do Domador (as duas seguem a cada passo).
	local folder = Instance.new("Folder")
	folder.Name = "EssenceFlow"
	folder.Parent = Juice.folder()
	local source = anchorPart(folder)
	local tip = anchorPart(folder)
	source.Position, tip.Position = center, center
	type Strand = { Beam: Beam, A0: Attachment, A1: Attachment, Phase: number, Curve: number, Width: number, Core: boolean }
	local strands: { Strand } = {}
	local specs = {
		{ Curve = 7, Width = 1.8, Core = true, Phase = 0 },
		{ Curve = 4.5, Width = 0.75, Core = false, Phase = 0 },
		{ Curve = 9, Width = 0.65, Core = false, Phase = 2.1 },
		{ Curve = 6, Width = 0.55, Core = false, Phase = 4.2 },
	}
	for _, spec in specs do
		if not mine and not spec.Core then continue end
		local a0, a1 = attach(source), attach(tip)
		local beam = Instance.new("Beam")
		beam.Attachment0, beam.Attachment1 = a0, a1
		beam.FaceCamera = true
		beam.LightEmission = 1
		beam.LightInfluence = 0
		beam.Segments = 40
		beam.CurveSize0, beam.CurveSize1 = spec.Curve, -spec.Curve * 0.6
		beam.Width0, beam.Width1 = 0, 0
		if spec.Core then
			beam.Color = ColorSequence.new(tint, ESSENCE)
			beam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(0.5, 0.15), NumberSequenceKeypoint.new(1, 0.05) })
		else
			beam.Texture = Juice.PFX.wind
			beam.TextureMode = Enum.TextureMode.Wrap
			beam.TextureLength = 3
			beam.TextureSpeed = 2.4
			beam.Color = ColorSequence.new(WHITE, tint)
			beam.Transparency = NumberSequence.new(0.05)
		end
		beam.Parent = source
		table.insert(strands, { Beam = beam, A0 = a0, A1 = a1, Phase = spec.Phase, Curve = spec.Curve, Width = spec.Width, Core = spec.Core })
	end
	-- Fiapos subindo do corpo e brilho no peito do Domador.
	local wisps = Instance.new("ParticleEmitter")
	wisps.Texture = Juice.PFX.sparkle
	wisps.Color = ColorSequence.new(WHITE, tint)
	wisps.LightEmission = 1
	wisps.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 0) })
	wisps.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	wisps.Lifetime = NumberRange.new(0.5, 0.9)
	wisps.Speed = NumberRange.new(2, 4)
	wisps.SpreadAngle = Vector2.new(35, 35)
	wisps.EmissionDirection = Enum.NormalId.Top
	wisps.Rate = 0
	wisps.Parent = source
	local orb = Instance.new("Part")
	orb.Shape = Enum.PartType.Ball
	orb.Material = Enum.Material.Neon
	orb.Color = ESSENCE
	orb.Anchored, orb.CanCollide, orb.CanQuery, orb.CanTouch, orb.CastShadow = true, false, false, false, false
	orb.Size = Vector3.one * 0.1
	orb.Transparency = 0.3
	orb.Parent = folder
	local light = Instance.new("PointLight")
	light.Color = ESSENCE
	light.Range = 10
	light.Brightness = 0
	light.Parent = orb

	local ticks, paid, done = 0, 0, false
	local function pay(f: number)
		if onAbsorb and f > 0 then
			paid += f
			pcall(onAbsorb, f)
		end
	end
	local function finish()
		pay(1 - paid)
		if glow.Parent then glow:Destroy() end
		folder:Destroy()
		done = true
	end
	Audio.playAt("EggShimmer", center, { volume = if mine then 0.7 else 0.4, pitch = 1.2 })

	return function(now: number): boolean
		if done then return true end
		local t = now - start
		local owner = characterOf(ownerUserId)
		local target = rootOf(owner)
		local lantern = Lantern.anchor(owner)
		local goal = if lantern then lantern.Position elseif target then target.Position + Vector3.yAxis * 0.5 else center + Vector3.yAxis * 6

		-- Corpo: trava branco, volta para a cor do elemento, flutua, treme e se desfaz de baixo para cima.
		local lift = math.clamp((t - 0.2) / 1.3, 0, 1)
		local dissolve = math.clamp((t - FLOW_START) / (FLOW_END - FLOW_START - 0.1), 0, 1)
		if model.Parent then
			local shake = if t > 0.2 and t < FLOW_END then 0.06 + lift * 0.08 else 0
			local bank = (fall or 0)*math.sin(math.clamp(t/.58,0,1)*math.pi)
			model:PivotTo(pivot*CFrame.Angles(-bank*.45,0,bank) + Vector3.new((math.random() - 0.5) * shake, lift * 0.8, (math.random() - 0.5) * shake))
			if t > 0.2 then
				local k = math.clamp((t - 0.2) / 0.4, 0, 1)
				glow.FillColor = WHITE:Lerp(color, k)
				glow.FillTransparency = 0.05 + 0.35 * k
			end
			for _, part in pieces do
				local h = math.clamp((part.Position.Y - ground.Y - lift * 0.8) / height, 0, 1)
				part.LocalTransparencyModifier = math.clamp(dissolve * 1.35 - h * 0.35, 0, 1)
			end
		end

		-- A origem sobe junto com o que ainda resta do corpo.
		source.Position = ground + Vector3.yAxis * (height * (0.35 + 0.5 * dissolve) + lift * 0.8)
		tip.Position = goal
		orb.Position = goal

		-- Largura: abre, mantém enquanto corre, e a cauda solta do corpo no fim (Width0 → 0 primeiro).
		local open = math.clamp((t - FLOW_START) / 0.25, 0, 1)
		local tail = math.clamp((t - FLOW_END) / 0.35, 0, 1)
		local headIn = math.clamp((t - FLOW_START - 0.2) / 0.25, 0, 1) -- a frente chega no Domador
		local scale = math.min(1, height / 4) * 0.6 + 0.6
		for _, s in strands do
			-- Os fios finos giram em volta do principal (trança).
			local spin = t * 7 + s.Phase
			local r = if s.Core then 0 else 0.35 * scale
			s.A0.Position = Vector3.new(math.cos(spin) * r, math.sin(spin) * r, 0)
			s.A1.Position = Vector3.new(math.cos(-spin) * r * 0.5, math.sin(-spin) * r * 0.5, 0)
			s.Beam.CurveSize0 = s.Curve * (0.85 + 0.15 * math.sin(t * 3 + s.Phase))
			local w = s.Width * scale * open
			s.Beam.Width0 = w * (1 - tail) * (1.15 - 0.4 * dissolve)
			s.Beam.Width1 = w * headIn * (1 - math.clamp((t - FLOW_END - 0.2) / 0.2, 0, 1)) * 0.7
		end
		wisps.Rate = if t > FLOW_START and t < FLOW_END then 45 else 0
		-- Brilho no peito cresce enquanto absorve e estoura no fim.
		local absorb = math.clamp((t - FLOW_START - 0.3) / (FLOW_END - FLOW_START), 0, 1)
		orb.Size = Vector3.one * (if lantern then 0.3 + 0.6 * absorb else 0.4 + 1.1 * absorb) * (1 - tail * 0.8)
		light.Brightness = 3 * absorb * (1 - tail)

		-- Contador ao vivo: pulsos enquanto a essência chega.
		local due = math.floor(math.clamp((t - FLOW_START - 0.3) / (FLOW_END + 0.2 - FLOW_START - 0.3), 0, 1) * TICKS)
		while ticks < due do
			ticks += 1
			pay(1 / TICKS)
			Lantern.sip(owner, 0.22)
			if mine then
				Audio.play("UiHover", { pitch = 1 + ticks * 0.05, volume = 0.4 })
			end
		end

		-- Fim: anel de absorção no Domador.
		if t >= DONE then
			if target then
				local feet = target.Position - Vector3.yAxis * 2.8
				Juice.shockwave(feet + Vector3.yAxis * 0.2, ESSENCE, if lantern then 6 else 9)
				if lantern then
					Lantern.gulp(owner)
				else
					Juice.column(feet, 4, ESSENCE, 1.6)
					Juice.burst(target.Position, ESSENCE, 18, "star", 0.9)
				end
				Audio.playAt("Sparkle", goal, { volume = 0.7, pitch = 1.15 })
			end
			finish()
			return true
		end
		if t > 4 then
			finish()
			return true
		end
		return false
	end
end
