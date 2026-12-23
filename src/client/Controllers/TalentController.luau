--!strict
-- Nível do Domador e árvore de habilidades no cliente (só visual; quem decide é o TalentService).
--  * Selo no HUD (canto superior direito): nível, barra de XP e aviso de pontos livres. Abre a árvore
--    (clique ou tecla K).
--  * Painel da árvore: três ramos (Config.Talents), fileiras que abrem com pontos gastos no ramo,
--    ficha do nó escolhido com "agora → próximo" e o botão de aprender. Redistribuir com confirmação.
--  * Juice: XP subindo no selo, faixa grande de "NÍVEL X!" com coluna de luz no Domador, nó que
--    estoura em faíscas ao aprender, fileira que destrava.
-- Lê: atributos do Player (TamerLevel, TamerXp, TamerNext, TalentPoints) e StateController.data.Talents.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Net = require(Shared.Net)
local Locale = require(Shared.Locale)
local Theme = require(script.Parent.Parent.UI.Theme)
local Build = require(script.Parent.Parent.UI.Build)
local PanelLib = require(script.Parent.Parent.UI.Panel)
local Audio = require(script.Parent.Parent.Lib.Audio)
local Juice = require(script.Parent.Parent.Lib.Juice)
local Commands = require(script.Parent.Parent.Lib.Commands)
local StateController = require(script.Parent.StateController)
local Art = require(script.Parent.Parent.UI.Art)

local TalentController = {}

local localPlayer = Players.LocalPlayer
local Talents = Config.Talents
local Levels = Config.Levels
local rgb = Color3.fromRGB

local DESIGN = Vector2.new(872, 528) -- tamanho de projeto do conteúdo do painel (escala para caber)
local NODE = 50
-- Largura de um ramo: depende de quantos ramos a aba tem (Domador = 3, Elementos = 4).
local function branchWidth(count: number): number
	return (DESIGN.X - 12 * (count - 1)) / count
end
local BRANCH_WIDTH = branchWidth(3)
local function starPoint(tier: number, col: number, width: number?): Vector2
	return Vector2.new((width or BRANCH_WIDTH) / 2 + (col - 2) * (if tier == 1 then 77 else 68), 30 + (tier - 1) * 94)
end

type NodeView = {
	Button: TextButton,
	Icon: ImageLabel,
	Rank: TextLabel,
	Caption: TextLabel,
	Stroke: UIStroke,
	Ring: Frame, -- anel de seleção
}

-- HUD
local badge: TextButton
local badgeLevel: TextLabel
local badgeFill: GuiObject
local badgeDot: TextLabel
local shownLevel = 0

-- Painel
local panel: PanelLib.Panel
local levelCircle: TextLabel
local levelLabel: TextLabel
local xpFill: GuiObject
local xpText: TextLabel
local pointsPill: Frame
local pointsLabel: TextLabel
local resetButton: TextButton
local resetArmed = false
local nodeViews: { [string]: NodeView } = {}
local paths: { [string]: { [number]: { Frame } } } = {}
local gates: { [string]: { [number]: TextLabel } } = {} -- ramo -> fileira -> selo "🔒 N"
local branchSpent: { [string]: TextLabel } = {}
local areas: { [string]: Frame } = {}
-- Abas (Config.Talents.Pages): Domador e Elementos.
local pageFrames: { [string]: Frame } = {}
local pageTabs: { [string]: TextButton } = {}
local currentPage = "Tamer"
local selected: string? = nil
local detail: {
	Frame: Frame,
	Icon: ImageLabel,
	IconBg: Frame,
	Name: TextLabel,
	Rank: TextLabel,
	Desc: TextLabel,
	Values: TextLabel,
	Learn: TextButton,
}
local unlockedTiers: { [string]: number } = {} -- última fileira aberta vista por ramo (para animar a abertura)

local function ranks(): { [string]: number }
	local data = StateController.data
	return (data and data.Talents) or {}
end

local function freePoints(): number
	return (localPlayer:GetAttribute("TalentPoints") :: number?) or 0
end

local function tamerLevel(): number
	return (localPlayer:GetAttribute("TamerLevel") :: number?) or 1
end

local function xpFrac(): number
	if tamerLevel() >= Levels.Tamer.Max then
		return 1
	end
	local xp = (localPlayer:GetAttribute("TamerXp") :: number?) or 0
	local nextXp = (localPlayer:GetAttribute("TamerNext") :: number?) or Levels.tamerXpToNext(tamerLevel())
	return math.clamp(xp / math.max(nextXp, 1), 0, 1)
end

local function branchColor(branch: string): Color3
	local b = Talents.BranchById[branch]
	return if b then b.Color else Theme.Info
end

local function openTier(r: { [string]: number }, branch: string): number
	local spent = Talents.spent(r, branch)
	local tier = 1
	for t = 1, Talents.tiers(branch) do
		if spent >= Talents.tierNeed(branch, t) then
			tier = math.max(tier, t)
		end
	end
	return tier
end

-- Valor de um nó num posto, já no formato da tela ("+10%", "-1").
local function valueText(node: any, rank: number): string
	local n = node
	local v = n.Per * rank
	if Talents.Stats[n.Stat] == "Flat" then
		return `-{math.floor(v)}`
	end
	local pct = math.round(v * 1000) / 10
	local sign = if Talents.Stats[n.Stat] == "Reduction" then "-" else "+"
	return `{sign}{pct}%`
end

-- Estrelinhas de UI que saem do centro de um GuiObject (só visual).
local function uiBurst(host: GuiObject, at: UDim2, color: Color3, count: number)
	for i = 1, count do
		local a = (i / count) * math.pi * 2 + math.random() * 0.4
		local dist = 42 + math.random() * 30
		local star = Build.text({
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = at,
			Size = UDim2.fromOffset(18, 18),
			Text = "★",
			TextColor3 = color:Lerp(Color3.new(1, 1, 1), math.random() * 0.5),
			TextStrokeTransparency = 0.4,
			Rotation = math.random(-40, 40),
			ZIndex = 30,
			MaxTextSize = 18,
			Parent = host,
		})
		local target = at + UDim2.fromOffset(math.cos(a) * dist, math.sin(a) * dist)
		TweenService:Create(star, TweenInfo.new(0.55, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
			Position = target, Rotation = star.Rotation + math.random(-120, 120),
		}):Play()
		TweenService:Create(star, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			TextTransparency = 1, TextStrokeTransparency = 1,
		}):Play()
		task.delay(0.6, function()
			star:Destroy()
		end)
	end
	local ring = Build.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = at,
		Size = UDim2.fromOffset(NODE, NODE),
		BackgroundTransparency = 1,
		ZIndex = 29,
		Parent = host,
	}, { Build.corner(UDim.new(1, 0)) })
	local stroke = Build.stroke(color, 4, 0)
	stroke.Parent = ring
	TweenService:Create(ring, TweenInfo.new(0.45, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(NODE * 2.3, NODE * 2.3) }):Play()
	TweenService:Create(stroke, TweenInfo.new(0.45, Enum.EasingStyle.Quad), { Transparency = 1, Thickness = 1 }):Play()
	task.delay(0.5, function()
		ring:Destroy()
	end)
end

---------------------------------------------------------------------------------------------------
-- Selo do HUD

local function renderBadge(animate: boolean)
	local level = tamerLevel()
	local frac = xpFrac()
	badgeLevel.Text = tostring(level)
	local points = freePoints()
	badgeDot.Visible = points > 0
	badgeDot.Text = `+{points}`
	if animate and level > shownLevel and shownLevel > 0 then
		local fill = TweenService:Create(badgeFill, TweenInfo.new(0.25, Enum.EasingStyle.Quad), { Size = UDim2.fromScale(1, 1) })
		fill.Completed:Once(function()
			badgeFill.Size = UDim2.fromScale(0, 1)
			TweenService:Create(badgeFill, TweenInfo.new(0.5, Enum.EasingStyle.Quint), { Size = UDim2.fromScale(frac, 1) }):Play()
		end)
		fill:Play()
	elseif animate then
		TweenService:Create(badgeFill, TweenInfo.new(0.45, Enum.EasingStyle.Quint), { Size = UDim2.fromScale(frac, 1) }):Play()
	else
		badgeFill.Size = UDim2.fromScale(frac, 1)
	end
	shownLevel = level
end

local function badgeFloat(text: string)
	local label = Build.text({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 1, 2),
		Size = UDim2.fromOffset(160, 24),
		Text = text,
		TextColor3 = rgb(255, 226, 120),
		TextStrokeTransparency = 0.2,
		MaxTextSize = 18,
		ZIndex = 6,
		Parent = badge,
	})
	Build.pop(label, 0.4)
	TweenService:Create(label, TweenInfo.new(1.1, Enum.EasingStyle.Quad), { Position = UDim2.new(0.5, 0, 1, 26), TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	task.delay(1.15, function()
		label:Destroy()
	end)
end

local function buildBadge()
	-- Domador na placa do HUD (HudController.TamerSlot): medalhão com o nível, nome e barra de XP.
	local HudController = require(script.Parent.HudController) :: any
	local slot = HudController.TamerSlot :: Frame
	badge = Build.new("TextButton", {
		Name = "Badge",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Text = "",
		Parent = slot,
	})
	local medal = Art.icon("Medal", {
		Name = "Medal",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, -4, 0.5, 0),
		Size = UDim2.fromOffset(58, 58),
		Parent = badge,
	})
	badgeLevel = Build.text({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.46),
		Size = UDim2.fromScale(0.62, 0.5),
		Text = "1",
		TextColor3 = rgb(110, 62, 14),
		TextStrokeTransparency = 1,
		MaxTextSize = 22,
		Parent = medal,
	})
	Build.text({
		Name = "Title",
		Position = UDim2.fromOffset(62, 5),
		Size = UDim2.new(1, -66, 0, 20),
		Text = Locale.t("hud.tamer"),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextStrokeTransparency = 0.15,
		TextStrokeColor3 = rgb(14, 18, 40),
		MaxTextSize = 18,
		Parent = badge,
	})
	local back = Build.new("Frame", {
		Name = "Xp",
		Position = UDim2.fromOffset(60, 30),
		Size = UDim2.new(1, -64, 0, 19),
		BackgroundTransparency = 1,
		Parent = badge,
	})
	badgeFill = Art.bar(back, rgb(255, 200, 70), 0.19) :: any

	-- Botão da árvore no menu da direita, com a bolha de pontos livres.
	local tree = HudController.addMenuButton("Talents", "Book", "K", 50, function()
		panel:toggle()
	end)
	local bubble = Art.icon("Bubble", {
		Name = "Points",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -6, 0, 6),
		Size = UDim2.fromOffset(28, 28),
		Visible = false,
		ZIndex = 4,
		Parent = tree,
	})
	badgeDot = Build.text({
		Size = UDim2.new(1, 0, 0.8, 0),
		Text = "+1",
		TextStrokeTransparency = 0.3,
		Visible = false,
		ZIndex = 5,
		MaxTextSize = 14,
		Parent = bubble,
	})
	badgeDot:GetPropertyChangedSignal("Visible"):Connect(function()
		bubble.Visible = badgeDot.Visible
	end)
	-- Pontos livres: a bolha balança de leve.
	RunService.PreRender:Connect(function()
		if bubble.Visible then
			bubble.Rotation = math.sin(os.clock() * 5) * 8
		end
	end)

	local scale = Build.scaleOf(badge)
	badge.MouseEnter:Connect(function()
		TweenService:Create(scale, Theme.Ease.Quick, { Scale = 1.04 }):Play()
	end)
	badge.MouseLeave:Connect(function()
		TweenService:Create(scale, Theme.Ease.Quick, { Scale = 1 }):Play()
	end)
	badge.Activated:Connect(function()
		Audio.play("UiClick")
		panel:toggle()
	end)
	Locale.Changed:Connect(function()
		(badge:FindFirstChild("Title") :: TextLabel).Text = Locale.t("hud.tamer")
	end)
end

---------------------------------------------------------------------------------------------------
-- Painel da árvore

local function renderDetail()
	local id = selected
	local node = id and Talents.ById[id]
	if not node then
		Art.setIcon(detail.Icon, "Book")
		detail.Name.Text = Locale.t("talent.pick")
		detail.Name.TextColor3 = Theme.Gold
		detail.Rank.Text = ""
		detail.Desc.Text = Locale.t("talent.pickHint")
		detail.Values.Text = ""
		detail.Learn.Visible = false
		return
	end
	local r = ranks()
	local rank = r[node.Id] or 0
	local color = branchColor(node.Branch)
	Art.setIcon(detail.Icon, node.Icon)
	detail.Name.Text = Locale.t(`talent.node.{node.Id}`)
	detail.Name.TextColor3 = color:Lerp(Color3.new(1, 1, 1), 0.25)
	detail.Rank.Text = Locale.t("talent.rank", { a = rank, b = node.Max })
	detail.Desc.Text = Locale.t(`talent.desc.{node.Id}`)
	local bits = {}
	if node.Kind == "Passive" then
		-- Passiva: não tem número por posto; mostra o que ela é e se já está ativa.
		table.insert(bits, if rank > 0 then `✓ {Locale.t("talent.passiveOn")}` else `✦ {Locale.t("talent.passive")}`)
	else
		if rank > 0 then
			table.insert(bits, Locale.t("talent.now", { v = valueText(node, rank) }))
		end
		if rank < node.Max then
			table.insert(bits, Locale.t("talent.next", { v = valueText(node, rank + 1) }))
		end
	end
	detail.Values.Text = table.concat(bits, "   →   ")
	detail.Learn.Visible = true
	local why = Talents.blocker(r, node.Id)
	local can = why == nil and freePoints() > 0
	if why == "Maxed" then
		detail.Learn.Text = Locale.t("talent.maxed")
	elseif why == "Locked" then
		detail.Learn.Text = Locale.t("talent.lockedTier", {
			n = Talents.tierNeed(node.Branch, node.Tier), branch = Locale.t(`talent.branch.{node.Branch}`),
		})
	elseif freePoints() <= 0 then
		detail.Learn.Text = Locale.t("talent.needPoints")
	else
		detail.Learn.Text = Locale.t("talent.learn")
	end
	detail.Learn:SetAttribute("BaseColor", Theme.Good)
	Build.setDisabled(detail.Learn, not can)
	if why == "Maxed" then
		Build.setButtonColor(detail.Learn, Theme.Gold)
	end
end

local function render()
	if not panel then
		return
	end
	local r = ranks()
	local points = freePoints()
	local level = tamerLevel()
	levelCircle.Text = tostring(level)
	levelLabel.Text = Locale.t("talent.levelLine", { n = level })
	if level >= Levels.Tamer.Max then
		xpText.Text = Locale.t("talent.maxLevel")
	else
		xpText.Text = Locale.t("talent.xpLine", {
			a = (localPlayer:GetAttribute("TamerXp") :: number?) or 0,
			b = (localPlayer:GetAttribute("TamerNext") :: number?) or Levels.tamerXpToNext(level),
		})
	end
	TweenService:Create(xpFill, TweenInfo.new(0.4, Enum.EasingStyle.Quint), { Size = UDim2.fromScale(xpFrac(), 1) }):Play()
	pointsLabel.Text = if points <= 0 then Locale.t("talent.noFree")
		elseif points == 1 then Locale.t("talent.point")
		else Locale.t("talent.points", { n = points })
	pointsLabel.TextColor3 = if points > 0 then Theme.Gold else Theme.TextDim
	local hasAny = next(r) ~= nil
	Build.setDisabled(resetButton, not hasAny)

	for _, branch in Talents.Branches do
		local id = branch.Id
		local spent = Talents.spent(r, id)
		local capacity = 0
		for _, node in Talents.Nodes do
			if node.Branch == id then capacity += node.Max end
		end
		branchSpent[id].Text = `{spent}/{capacity}`
		local open = openTier(r, id)
		for tier, lines in paths[id] do
			local on = open >= tier
			for _, line in lines do
				line.BackgroundColor3 = if on then branch.Color else rgb(107, 116, 153)
				line.BackgroundTransparency = if on then 0.12 else 0.45
			end
			local gate = gates[id][tier]
			gate.Visible = not on
			gate.Text = `{spent}/{Talents.tierNeed(id, tier)}`
		end
		local was = unlockedTiers[id]
		if was and open > was then
			-- Fileira nova: o selo some, o trilho acende e os nós dela pulam em sequência.
			Audio.play("EggShimmer", { volume = 0.5 })
			for tier = was + 1, open do
				local k = 0
				for _, node in Talents.Nodes do
					if node.Branch == id and node.Tier == tier then
						k += 1
						task.delay(0.08 * k, function()
							local view = nodeViews[node.Id]
							Build.pop(view.Button, 0.35)
							uiBurst(areas[id], view.Button.Position, branch.Color, 8)
						end)
					end
				end
			end
		end
		unlockedTiers[id] = open
	end

	for _, node in Talents.Nodes do
		local view = nodeViews[node.Id]
		local rank = r[node.Id] or 0
		local color = branchColor(node.Branch)
		local why = Talents.blocker(r, node.Id)
		local locked = why == "Locked"
		local maxed = why == "Maxed"
		local learnable = why == nil and points > 0
		view.Caption.Text = Locale.t(`talent.node.{node.Id}`)
		view.Caption.TextColor3 = if selected == node.Id then Theme.Gold elseif locked then rgb(158, 167, 197) else Theme.Text
		view.Rank.Text = `{rank}/{node.Max}`
		view.Rank.TextColor3 = if maxed then Theme.Gold elseif rank > 0 then color:Lerp(Color3.new(1, 1, 1), 0.3) else Theme.TextDim
		-- Medalhão: aceso quando tem posto, apagado quando falta, escuro quando a fileira está trancada.
		view.Icon.ImageColor3 = if rank > 0 then Color3.new(1, 1, 1) elseif locked then rgb(80, 82, 96) else rgb(224, 227, 242)
		view.Icon.ImageTransparency = if locked then 0.15 else 0
		view.Stroke.Color = if maxed then Theme.Gold else color:Lerp(Color3.new(1, 1, 1), 0.4)
		view.Stroke.Thickness = 3
		view.Stroke.Enabled = not locked
		view.Button:SetAttribute("Learnable", learnable)
		view.Ring.Visible = selected == node.Id
	end
	renderDetail()
end

local function select(id: string)
	if selected == id then
		return
	end
	selected = id
	local view = nodeViews[id]
	if view then
		Build.pop(view.Button, 0.12)
	end
	Build.pop(detail.Frame, 0.03)
	render()
end

local function buildPanel()
	panel = PanelLib.new("TalentPanel", "talent.title", Vector2.new(920, 640))
	local holder = Build.new("Frame", {
		Name = "Holder",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = panel.Body,
	})
	local content = Build.new("Frame", {
		Name = "Content",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(DESIGN.X, DESIGN.Y),
		BackgroundTransparency = 1,
		Parent = holder,
	})
	local fit = Build.new("UIScale", { Parent = content })
	local function refit()
		local s = holder.AbsoluteSize
		fit.Scale = math.clamp(math.min(s.X / DESIGN.X, s.Y / DESIGN.Y), 0.3, 1)
	end
	holder:GetPropertyChangedSignal("AbsoluteSize"):Connect(refit)
	refit()

	-- Topo: nível, XP, pontos e redistribuir.
	local top = Build.new("Frame", { Name = "Top", Size = UDim2.new(1, 0, 0, 56), BackgroundTransparency = 1, Parent = content })
	local circle = Art.icon("Medal", { Size = UDim2.fromOffset(58, 58), Position = UDim2.fromOffset(-4, -1), Parent = top })
	levelCircle = Build.text({
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.46), Size = UDim2.fromScale(0.6, 0.5),
		Text = "1", TextColor3 = rgb(110, 62, 14), TextStrokeTransparency = 1, MaxTextSize = 26, Parent = circle,
	})
	levelLabel = Build.text({
		Position = UDim2.fromOffset(64, 2),
		Size = UDim2.fromOffset(300, 28),
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.Gold,
		MaxTextSize = 24,
		Parent = top,
	})
	local back = Build.new("Frame", {
		Position = UDim2.fromOffset(64, 33),
		Size = UDim2.fromOffset(180, 18),
		BackgroundTransparency = 1,
		Parent = top,
	})
	xpFill = Art.bar(back, rgb(255, 200, 70), 0.2) :: any
	xpText = Build.text({
		Position = UDim2.fromOffset(250, 32),
		Size = UDim2.fromOffset(112, 20),
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.TextDim,
		MaxTextSize = 16,
		Parent = top,
	})
	resetButton = Build.button({
		Name = "Reset",
		Text = Locale.t("talent.reset"),
		Color = rgb(120, 110, 170),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(150, 42),
		TextSize = 18,
		Parent = top,
	}, function()
		if not resetArmed then
			resetArmed = true
			resetButton.Text = Locale.t("talent.resetConfirm")
			Build.setButtonColor(resetButton, Theme.Bad)
			Build.pop(resetButton, 0.12)
			task.delay(2.5, function()
				if resetArmed then
					resetArmed = false
					resetButton.Text = Locale.t("talent.reset")
					Build.setButtonColor(resetButton, rgb(120, 110, 170))
				end
			end)
			return
		end
		resetArmed = false
		resetButton.Text = Locale.t("talent.reset")
		Build.setButtonColor(resetButton, rgb(120, 110, 170))
		Commands.resetTalents()
	end)
	pointsPill = Build.new("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -162, 0.5, 0),
		Size = UDim2.fromOffset(172, 42),
		BackgroundTransparency = 1,
		Parent = top,
	})
	Art.frame("Pill", { ZIndex = 0, Parent = pointsPill }, 0.3)
	pointsLabel = Build.text({ Size = UDim2.new(1, -16, 1, -8), Position = UDim2.fromOffset(8, 4), Text = "", MaxTextSize = 19, Parent = pointsPill })

	-- Ramos.
	-- Um céu contínuo. Cada estrela tem posição fixa para manter o mapa estável ao reabrir.
	local sky = Build.new("Frame", {
		Name = "Sky", Position = UDim2.fromOffset(0, 66), Size = UDim2.new(1, 0, 1, -190),
		BorderSizePixel = 0, BackgroundColor3 = Color3.new(1, 1, 1), Parent = content,
	}, { Build.corner(UDim.new(0, 18)), Build.gradient(rgb(31, 42, 73), rgb(12, 13, 34)), Build.stroke(rgb(103, 119, 172), 1.5, 0.35) })
	local random = Random.new(712)
	for i = 1, 94 do
		local size = if i % 8 == 0 then 3 else 1.5
		Build.new("Frame", {
			Position = UDim2.fromScale(random:NextNumber(0.015, 0.985), random:NextNumber(0.04, 0.96)),
			Size = UDim2.fromOffset(size, size), BackgroundColor3 = rgb(191, 216, 255),
			BorderSizePixel = 0, Rotation = 45, BackgroundTransparency = random:NextNumber(0.32, 0.84), Parent = sky,
		})
	end
	-- Uma faixa de ramos por aba; só a aba escolhida aparece.
	local pageCount: { [string]: number } = {}
	for _, branch in Talents.Branches do
		pageCount[branch.Page] = (pageCount[branch.Page] or 0) + 1
	end
	for _, page in Talents.Pages do
		pageFrames[page] = Build.new("Frame", {
			Name = "Branches_" .. page,
			Position = UDim2.fromOffset(0, 66),
			Size = UDim2.new(1, 0, 1, -66 - 124),
			BackgroundTransparency = 1,
			Visible = page == currentPage,
			Parent = content,
		}, { Build.list(Enum.FillDirection.Horizontal, 12) })
	end
	-- Abas no topo, entre o XP e os pontos.
	local tabs = Build.new("Frame", {
		Name = "Tabs", Position = UDim2.fromOffset(372, 8), Size = UDim2.fromOffset(164, 40),
		BackgroundTransparency = 1, Parent = top,
	}, { Build.list(Enum.FillDirection.Horizontal, 6) })
	for i, page in Talents.Pages do
		local tab = Build.button({
			Name = page, LayoutOrder = i, Text = Locale.t(`talent.page.{page}`),
			Color = if page == currentPage then Theme.Gold else rgb(70, 74, 110),
			Size = UDim2.fromOffset(79, 40), TextSize = 15, Parent = tabs,
		}, function()
			if currentPage == page then
				return
			end
			currentPage = page
			for p, frame in pageFrames do
				frame.Visible = p == page
			end
			for p, button in pageTabs do
				Build.setButtonColor(button, if p == page then Theme.Gold else rgb(70, 74, 110))
			end
			-- Troca com um deslize curto (só visual).
			local frame = pageFrames[page]
			frame.Position = UDim2.fromOffset(if i == 1 then -22 else 22, 66)
			TweenService:Create(frame, Theme.Ease.Smooth, { Position = UDim2.fromOffset(0, 66) }):Play()
			Build.pop(pageTabs[page], 0.12)
			Audio.play("UiClick")
		end)
		pageTabs[page] = tab
		Locale.Changed:Connect(function()
			tab.Text = Locale.t(`talent.page.{page}`)
		end)
	end
	for order, branch in Talents.Branches do
		local id = branch.Id
		local count = pageCount[branch.Page] or 3
		local width = branchWidth(count)
		local col = Build.new("Frame", {
			Name = id,
			LayoutOrder = order,
			Size = UDim2.new(1 / count, -12 * (count - 1) / count, 1, 0),
			BackgroundTransparency = 1,
			Parent = pageFrames[branch.Page],
		})
		Build.new("Frame", {
			Position = UDim2.fromOffset(12, 46), Size = UDim2.new(1, -24, 0, 2),
			BackgroundColor3 = branch.Color, BorderSizePixel = 0, Parent = col,
		}, { Build.new("UIGradient", { Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.1), NumberSequenceKeypoint.new(1, 1),
		}) }) })
		local header = Build.new("Frame", { Position = UDim2.fromOffset(0, 6), Size = UDim2.new(1, 0, 0, 38), BackgroundTransparency = 1, Parent = col })
		Art.icon(branch.Icon, { Position = UDim2.fromOffset(12, 2), Size = UDim2.fromOffset(38, 38), ZIndex = 3, Parent = header })
		local title = Build.text({
			Position = UDim2.fromOffset(54, 6),
			Size = UDim2.new(1, -110, 0, 30),
			Text = Locale.t(`talent.branch.{id}`),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = branch.Color:Lerp(Color3.new(1, 1, 1), 0.25),
			MaxTextSize = 24,
			Parent = header,
		})
		Locale.Changed:Connect(function()
			title.Text = Locale.t(`talent.branch.{id}`)
		end)
		local spentPill = Build.text({
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -14, 0.5, 4),
			Size = UDim2.fromOffset(46, 24),
			Text = "0",
			BackgroundColor3 = branch.Color:Lerp(Color3.new(0, 0, 0), 0.5),
			BackgroundTransparency = 0,
			TextStrokeTransparency = 1,
			MaxTextSize = 16,
			Parent = header,
		})
		Build.corner(UDim.new(1, 0)).Parent = spentPill
		branchSpent[id] = spentPill

		local area = Build.new("Frame", {
			Name = "Area",
			Position = UDim2.fromOffset(0, 48),
			Size = UDim2.new(1, 0, 1, -56),
			BackgroundTransparency = 1,
			Parent = col,
		})
		areas[id] = area
		-- Cada par converge no requisito da próxima fileira.
		paths[id], gates[id] = {}, {}
		for tier = 2, Talents.tiers(id) do
			local hub = starPoint(tier - 1, 2, width) + Vector2.new(0, 47)
			local lines = {} :: { Frame }
			paths[id][tier] = lines
			for _, node in Talents.Nodes do
				if node.Branch ~= id or (node.Tier ~= tier - 1 and node.Tier ~= tier) then continue end
				local point = starPoint(node.Tier, node.Col, width)
				local mid = (point + hub) / 2
				local delta = point - hub
				table.insert(lines, Build.new("Frame", {
					AnchorPoint = Vector2.one * 0.5, Position = UDim2.fromOffset(mid.X, mid.Y),
					Size = UDim2.fromOffset(delta.Magnitude, 2.5), Rotation = math.deg(math.atan2(delta.Y, delta.X)),
					BorderSizePixel = 0, Parent = area,
				}))
			end
			Build.new("Frame", {
				AnchorPoint = Vector2.one * 0.5, Position = UDim2.fromOffset(hub.X, hub.Y),
				Size = UDim2.fromOffset(9, 9), Rotation = 45, BackgroundColor3 = branch.Color,
				BorderSizePixel = 0, ZIndex = 2, Parent = area,
			})
			local gate = Build.text({
				AnchorPoint = Vector2.one * 0.5, Position = UDim2.fromOffset(hub.X, hub.Y),
				Size = UDim2.fromOffset(48, 22), Text = "", TextColor3 = Theme.Text,
				BackgroundColor3 = rgb(32, 37, 62), BackgroundTransparency = 0, ZIndex = 4, MaxTextSize = 14, Parent = area,
			})
			Build.corner(UDim.new(1, 0)).Parent = gate
			Build.stroke(Theme.Locked, 1, 0.3).Parent = gate
			Build.new("UIPadding", { PaddingLeft = UDim.new(0, 16), Parent = gate })
			Art.icon("Lock", {
				AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, -15, 0.5, 0),
				Size = UDim2.fromOffset(17, 17), ZIndex = 5, Parent = gate,
			})
			gates[id][tier] = gate
		end
		-- Nós.
		for _, node in Talents.Nodes do
			if node.Branch == id then
				local point = starPoint(node.Tier, node.Col, width)
				local pos = UDim2.fromOffset(point.X, point.Y)
				local button = Build.new("TextButton", {
					Name = node.Id,
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = pos,
					Size = UDim2.fromOffset(NODE, NODE),
					BackgroundColor3 = branch.Color:Lerp(rgb(10, 13, 31), 0.78),
					BorderSizePixel = 0,
					AutoButtonColor = false,
					Text = "",
					ZIndex = 3,
					Parent = area,
				}, { Build.corner(UDim.new(1, 0)) })
				local stroke = Build.stroke(branch.Color, 2)
				stroke.Parent = button
				local caption = Build.text({
					AnchorPoint = Vector2.one * 0.5, Position = UDim2.fromOffset(point.X + (node.Col - 2) * 6, point.Y + 45),
					Size = UDim2.fromOffset(if node.Col == 2 then 180 else 99, 19), Text = "",
					MaxTextSize = 15, ZIndex = 5, Parent = area,
				})
				local icon = Art.icon(node.Icon, { Size = UDim2.fromScale(1, 1), ZIndex = 4, Parent = button })
				-- Posto num selinho colado na base do nó (fica longe dos selos "Requer N" entre fileiras).
				local rank = Build.text({
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.new(0.5, 0, 1, -1),
					Size = UDim2.fromOffset(40, 18),
					Text = "0/1",
					BackgroundColor3 = rgb(18, 20, 36),
					BackgroundTransparency = 0.05,
					TextStrokeTransparency = 1,
					ZIndex = 6,
					MaxTextSize = 14,
					Parent = button,
				})
				Build.corner(UDim.new(1, 0)).Parent = rank
				Build.stroke(branch.Color, 1.5, 0.2).Parent = rank
				local ring = Build.new("Frame", {
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
					Size = UDim2.new(1, 11, 1, 11),
					BackgroundTransparency = 1,
					Visible = false,
					ZIndex = 2,
					Parent = button,
				}, { Build.corner(UDim.new(1, 0)), Build.stroke(Theme.Gold, 2.5, 0.05) })
				local scale = Build.scaleOf(button)
				button.MouseEnter:Connect(function()
					TweenService:Create(scale, Theme.Ease.Quick, { Scale = 1.1 }):Play()
					Audio.play("UiHover")
				end)
				button.MouseLeave:Connect(function()
					TweenService:Create(scale, Theme.Ease.Quick, { Scale = 1 }):Play()
				end)
				button.Activated:Connect(function()
					Audio.play("UiClick")
					if selected == node.Id and button:GetAttribute("Learnable") then
						-- Segundo clique no nó escolhido: aprende direto.
						Commands.learnTalent(node.Id)
						return
					end
					select(node.Id)
				end)
				nodeViews[node.Id] = { Button = button, Icon = icon, Caption = caption, Rank = rank, Stroke = stroke, Ring = ring }
			end
		end
	end

	-- Ficha do nó escolhido.
	local frame = Build.new("Frame", {
		Name = "Detail",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 112),
		BackgroundTransparency = 1,
		Parent = content,
	})
	Art.frame("Card", { Name = "Skin", ZIndex = 0, Parent = frame }, 0.2)
	local iconBg = Build.new("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 16, 0.5, 0),
		Size = UDim2.fromOffset(86, 86),
		BackgroundTransparency = 1,
		Parent = frame,
	})
	local bigIcon = Art.icon("Book", { Size = UDim2.fromScale(1, 1), Parent = iconBg })
	local name = Build.text({
		Position = UDim2.fromOffset(110, 12),
		Size = UDim2.new(1, -330, 0, 30),
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Left,
		MaxTextSize = 26,
		Parent = frame,
	})
	local rankLabel = Build.text({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -226, 0, 16),
		Size = UDim2.fromOffset(110, 22),
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = Theme.TextDim,
		MaxTextSize = 17,
		Parent = frame,
	})
	local desc = Build.text({
		Position = UDim2.fromOffset(110, 44),
		Size = UDim2.new(1, -340, 0, 24),
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.TextDim,
		TextWrapped = true,
		MaxTextSize = 18,
		Parent = frame,
	})
	local values = Build.text({
		Position = UDim2.fromOffset(110, 74),
		Size = UDim2.new(1, -340, 0, 24),
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = rgb(255, 226, 120),
		MaxTextSize = 19,
		Parent = frame,
	})
	local learn = Build.button({
		Name = "Learn",
		Text = Locale.t("talent.learn"),
		Color = Theme.Good,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0.5, 0),
		Size = UDim2.fromOffset(200, 60),
		TextSize = 19,
		Parent = frame,
	}, function()
		if selected then
			Commands.learnTalent(selected)
		end
	end)
	detail = { Frame = frame, Icon = bigIcon, IconBg = iconBg, Name = name, Rank = rankLabel, Desc = desc, Values = values, Learn = learn }

	-- Nó com ponto disponível: o contorno respira.
	RunService.PreRender:Connect(function()
		if not panel.IsOpen then
			return
		end
		local pulse = (math.sin(os.clock() * 4) + 1) / 2
		for _, view in nodeViews do
			if view.Button:GetAttribute("Learnable") then
				view.Stroke.Transparency = pulse * 0.55
			else
				view.Stroke.Transparency = 0
			end
		end
	end)

	panel.Opened:Connect(function()
		if not selected then
			for _, node in Talents.Nodes do
				if Talents.blocker(ranks(), node.Id) == nil then
					selected = node.Id
					break
				end
			end
		end
		render()
	end)
	Locale.Changed:Connect(function()
		if not resetArmed then
			resetButton.Text = Locale.t("talent.reset")
		end
		render()
	end)
end

---------------------------------------------------------------------------------------------------
-- Efeitos

-- Faixa grande no meio da tela (só para quem subiu).
local function levelBanner(level: number, gained: number)
	local gui = Build.new("ScreenGui", {
		Name = "TamerLevelUp",
		ResetOnSpawn = false,
		DisplayOrder = 30,
		IgnoreGuiInset = true,
		Parent = localPlayer:WaitForChild("PlayerGui"),
	})
	local holder = Build.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.3),
		Size = UDim2.fromOffset(620, 150),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	local glow = Build.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.45),
		Size = UDim2.new(1.3, 0, 0, 96),
		BackgroundColor3 = rgb(255, 200, 80),
		BackgroundTransparency = 0.35,
		Parent = holder,
	}, {
		Build.new("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.3, 0.55),
				NumberSequenceKeypoint.new(0.5, 0.35),
				NumberSequenceKeypoint.new(0.7, 0.55),
				NumberSequenceKeypoint.new(1, 1),
			}),
		}),
	})
	local title = Build.text({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.4),
		Size = UDim2.new(1, 0, 0, 84),
		Text = Locale.t("tamer.levelUp", { n = level }),
		TextColor3 = Theme.Gold,
		TextStrokeColor3 = rgb(110, 60, 10),
		TextStrokeTransparency = 0,
		MaxTextSize = 78,
		Parent = holder,
	})
	Build.new("UIGradient", {
		Color = ColorSequence.new(rgb(255, 250, 200), rgb(255, 180, 50)),
		Rotation = 90,
		Parent = title,
	})
	local sub = Build.text({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.4, 44),
		Size = UDim2.new(1, 0, 0, 34),
		Text = Locale.t(if gained == 1 then "tamer.levelUpSub" else "tamer.levelUpSubMany", { p = gained }),
		TextStrokeTransparency = 0.3,
		MaxTextSize = 28,
		Parent = holder,
	})
	local scale = Build.scaleOf(holder)
	scale.Scale = 0.2
	title.Rotation = -8
	TweenService:Create(scale, TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	TweenService:Create(title, TweenInfo.new(0.7, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out), { Rotation = 0 }):Play()
	glow.Size = UDim2.new(0, 0, 0, 96)
	TweenService:Create(glow, TweenInfo.new(0.45, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), { Size = UDim2.new(1.3, 0, 0, 96) }):Play()
	uiBurst(holder, UDim2.fromScale(0.5, 0.4), Theme.Gold, 16)
	task.delay(2.3, function()
		TweenService:Create(holder, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = UDim2.fromScale(0.5, 0.24) }):Play()
		for _, label in { title, sub } do
			TweenService:Create(label, TweenInfo.new(0.5), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
		TweenService:Create(glow, TweenInfo.new(0.5), { BackgroundTransparency = 1 }):Play()
		task.delay(0.55, function()
			gui:Destroy()
		end)
	end)
end

local function onFx(name: string, payload: any)
	if name == "TamerXp" then
		badgeFloat(Locale.t("tamer.xp", { n = payload.Amount }))
		Build.pop(badge, 0.06)
	elseif name == "TamerLevelUp" then
		local player = Players:GetPlayerByUserId(payload.UserId)
		local character = player and player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local mine = player == localPlayer
		if root then
			local feet = root.Position - Vector3.yAxis * 3
			Juice.column(feet, 4, rgb(255, 214, 110), 2)
			Juice.shockwave(feet + Vector3.yAxis * 0.2, Theme.Gold, 10)
			Juice.burst(root.Position, Theme.Gold, 24, "star", 1.2)
			Juice.burst(root.Position + Vector3.yAxis * 2, rgb(255, 245, 200), 14, "spark", 1.1)
			if not mine then
				Audio.playAt("LevelUp", root.Position, { volume = 0.5 })
				Juice.worldText(root.Position + Vector3.yAxis * 5, Locale.t("tamer.levelUp", { n = payload.Level }), Theme.Gold, 40)
			end
		end
		if mine then
			Audio.play("Fanfare", { volume = 0.7 })
			Audio.play("LevelUp", { volume = 0.9 })
			Juice.flash(rgb(255, 220, 120), 0.18)
			Juice.shake(0.2)
			levelBanner(payload.Level, payload.Gained or 1)
			Build.pop(badge, 0.25)
			task.delay(0.1, function()
				Build.pop(badgeDot.Parent :: GuiObject, 0.6)
			end)
		end
	elseif name == "TalentLearned" then
		local node = Talents.ById[payload.Id]
		local view = node and nodeViews[payload.Id]
		if node and view then
			local color = branchColor(node.Branch)
			Audio.play("Equip", { pitch = 0.95 + 0.12 * (payload.Rank or 1) })
			Audio.play("Sparkle", { volume = 0.6 })
			Build.pop(view.Button, 0.45)
			uiBurst(areas[node.Branch], view.Button.Position, if payload.Rank >= node.Max then Theme.Gold else color, 12)
			Build.pop(pointsPill, 0.12)
			Build.flash(detail.Frame, color, 0.35)
			Build.pop(detail.IconBg, 0.3)
		end
	elseif name == "TalentReset" then
		Audio.play("Unequip")
		for _, view in nodeViews do
			Build.shake(view.Button, 4)
		end
		Build.pop(pointsPill, 0.2)
		local NotifyController = require(script.Parent.NotifyController) :: any
		NotifyController.show(Locale.t("talent.n.reset", { n = payload.Points or 0 }), "info")
	end
end

function TalentController.open()
	panel:open()
end

function TalentController.toggle()
	panel:toggle()
end

function TalentController.Init()
	buildBadge()
	buildPanel()
	-- K abre/fecha a árvore (Input Action System).
	local inputs = ReplicatedStorage:FindFirstChild("Inputs") or Build.new("Folder", { Name = "Inputs", Parent = ReplicatedStorage })
	local context = Build.new("InputContext", { Name = "TalentContext", Priority = 100, Parent = inputs })
	local action = Build.new("InputAction", { Name = "ToggleTalents", Parent = context })
	Build.new("InputBinding", { Name = "Keyboard", KeyCode = Enum.KeyCode.K, Parent = action })
	action.Pressed:Connect(function()
		if localPlayer:GetAttribute("Cinema") or localPlayer:GetAttribute("TamerLevel") == nil then
			return
		end
		panel:toggle()
	end)
end

function TalentController.Start()
	renderBadge(false)
	for _, attr in { "TamerLevel", "TamerXp", "TamerNext", "TalentPoints" } do
		localPlayer:GetAttributeChangedSignal(attr):Connect(function()
			renderBadge(true)
			if panel.IsOpen then
				render()
			end
		end)
	end
	StateController.Changed:Connect(function()
		if panel.IsOpen then
			render()
		end
	end)
	Net.event("Fx").OnClientEvent:Connect(onFx)
end

return TalentController
