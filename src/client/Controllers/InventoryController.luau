--!strict
-- Estábulo (Tratador Bento): duas áreas.
--   Esquerda "Seu time": 3 vagas grandes (1ª = líder) + times salvos (presets) para equipar de uma vez.
--   Direita "Coleção": todos os Runans, com ordenação; clicar mostra a ficha embaixo (atributos,
--   levar/guardar, vender com confirmação).
-- Arrastar e soltar: carta da coleção numa vaga entra no time (se a vaga tiver alguém, ele volta
-- para a coleção; se o arrastado já estava no time, os dois trocam de lugar). Vaga para vaga troca.
-- Vaga para a coleção tira do time. Cliente só pede (SetTeam/TeamPreset); o servidor valida tudo.

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Net = require(Shared.Net)
local Commands = require(script.Parent.Parent.Lib.Commands)
local Locale = require(Shared.Locale)
local Format = require(Shared.Util.Format)
local Formulas = require(Shared.Util.Formulas)
local CreatureVisual = require(script.Parent.Parent.Lib.CreatureVisual)
local FormFx = require(script.Parent.Parent.Lib.FormFx)
local Theme = require(script.Parent.Parent.UI.Theme)
local Build = require(script.Parent.Parent.UI.Build)
local PanelLib = require(script.Parent.Parent.UI.Panel)
local ElementBadge = require(script.Parent.Parent.UI.ElementBadge)
local ClassBadge = require(script.Parent.Parent.UI.ClassBadge)
local Art = require(script.Parent.Parent.UI.Art)
local Audio = require(script.Parent.Parent.Lib.Audio)
local VariantFx = require(script.Parent.Parent.Lib.VariantFx)
local StarFx = require(script.Parent.Parent.Lib.StarFx)
local StateController = require(script.Parent.StateController)

local InventoryController = {}
local t = Locale.t

local panel: PanelLib.Panel
local teamPane: Frame
local slotFrames: { Frame } = {}
local presetRow: Frame
local teamPwr: TextLabel
local grid: ScrollingFrame
local countLabel: TextLabel
local sortRow: Frame
local detail: Frame
local emptyLabel: TextLabel
local cards: { [string]: GuiObject } = {}
local spinning: { [Model]: boolean } = {}
local seen: { [string]: boolean } = {}
local firstSync = true
local selectedId: string? = nil
local sortMode = "Level"
local onlyFav = false -- filtro "Favoritos"
local lastTeam: { string } = {}
local pendingFx: string? = nil
local dirty = false -- estado chegou durante um arraste: remonta ao soltar
local SORTS = { "Level", "Pwr", "Rarity", "New" }

-- Guia do tutorial opcional de montar o time (TutorialController): 1 = arrastar o Runan novo para
-- uma vaga; 2 = mostrar os times salvos e "Entendi!".
type Guide = { Id: string, Stage: number, Done: () -> () }
local guide: Guide? = nil
local coachArrow: TextLabel? = nil
local coachTarget: GuiObject? = nil

local GOLD = Color3.fromRGB(255, 214, 110)
local DIM = Color3.fromRGB(16, 14, 28)

function InventoryController.toggle()
	panel:toggle()
end

function InventoryController.open()
	panel:open()
end

local function label(props: { [string]: any }): TextLabel
	return Build.text(props)
end

-- Modelo 3D num viewport. spin = gira devagar (só vagas do time e o fantasma do arraste).
local function preview(parent: GuiObject, rec: any, spin: boolean, props: { [string]: any }?): ViewportFrame
	local base: { [string]: any } = {
		Name = "Preview", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1),
		Ambient = Color3.fromRGB(200, 200, 210), LightColor = Color3.new(1, 1, 1),
		LightDirection = Vector3.new(-1, -1.2, 0.8), Parent = parent,
	}
	for k, v in props or {} do base[k] = v end
	local viewport = Build.new("ViewportFrame", base) :: ViewportFrame
	local model = CreatureVisual.model(rec.Species, rec.Stage)
	CreatureVisual.applyVariants(model, rec.Species, rec.Element, rec.Size, false)
	VariantFx.uiAura(viewport, rec.Element)
	local _, size = model:GetBoundingBox()
	local radius = size.Magnitude / 2
	model:PivotTo(CFrame.new(0, -size.Y / 2, 0) * CFrame.Angles(0, math.rad(if spin then 0 else 200), 0))
	model.Parent = viewport
	FormFx.preview(model)
	local cam = Instance.new("Camera")
	cam.FieldOfView = 38
	cam.CFrame = CFrame.lookAt(Vector3.new(0, radius * 0.35, -radius * 2.8), Vector3.zero)
	cam.Parent = viewport
	viewport.CurrentCamera = cam
	if spin then spinning[model] = true end
	return viewport
end

local function levelMedal(parent: GuiObject, level: number, size: number, pos: UDim2)
	local medal = Art.icon("Medal", { Name = "Level", Position = pos, Size = UDim2.fromOffset(size, size), ZIndex = 4, Parent = parent })
	label({
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.46), Size = UDim2.fromScale(0.56, 0.42),
		Text = tostring(level), TextColor3 = Color3.fromRGB(110, 62, 14), TextStrokeTransparency = 1,
		MaxTextSize = 16, ZIndex = 5, Parent = medal,
	})
end

local function nameColor(rec: any): Color3
	return if rec.Element then VariantFx.color(rec.Element):Lerp(Color3.new(1, 1, 1), 0.3)
		else Config.Rarities[Formulas.rarityOf(rec)].Color
end

local function pwrLine(parent: GuiObject, rec: any, pos: UDim2, size: UDim2, align: Enum.HorizontalAlignment)
	local row = Build.new("Frame", { Name = "Pwr", Position = pos, Size = size, BackgroundTransparency = 1, Parent = parent },
		{ Build.list(Enum.FillDirection.Horizontal, 3, align, Enum.VerticalAlignment.Center) })
	-- Classe (Config/Classes) e elemento: a função e a afinidade lado a lado, para montar o time.
	ClassBadge.icon(row, rec.Species, 19, { LayoutOrder = -1 })
	local element = Formulas.elementOf(rec)
	if element then
		ElementBadge.set(ElementBadge.new(row, 18, { LayoutOrder = 0 }), element)
	end
	Art.icon("Power", { Size = UDim2.fromOffset(16, 16), LayoutOrder = 1, Parent = row })
	Build.text({ Size = UDim2.fromOffset(0, 16), AutomaticSize = Enum.AutomaticSize.X, TextScaled = false, TextSize = 14,
		Text = Format.number(Formulas.stats(rec).Pwr), TextColor3 = Color3.fromRGB(255, 170, 120), LayoutOrder = 2, Parent = row })
	local grade = Formulas.potentialGrade(rec)
	Build.text({ Size = UDim2.fromOffset(0, 16), AutomaticSize = Enum.AutomaticSize.X, TextScaled = false, TextSize = 14,
		Text = grade.Id, TextColor3 = grade.Color, LayoutOrder = 3, Parent = row })
end

---------------------------------------------------------------- arrastar e soltar
type Drag = { Id: string, From: number?, Start: Vector2, Ghost: Frame?, Source: GuiObject }
local drag: Drag? = nil
local hoverSlot: number? = nil

local function inside(gui: GuiObject, p: Vector2): boolean
	local a, s = gui.AbsolutePosition, gui.AbsoluteSize
	return p.X >= a.X and p.Y >= a.Y and p.X <= a.X + s.X and p.Y <= a.Y + s.Y
end

local function slotAt(p: Vector2): number?
	for i, slot in slotFrames do
		if inside(slot, p) then return i end
	end
	return nil
end

local function setSlotGlow(i: number, mode: string)
	local slot = slotFrames[i]
	local rim = slot and slot:FindFirstChild("Rim") :: UIStroke?
	if not rim then return end
	local color = if mode == "hover" then GOLD elseif mode == "ready" then Theme.Info else Theme.StrokeSoft
	TweenService:Create(rim, Theme.Ease.Quick, {
		Color = color, Thickness = if mode == "hover" then 3.5 elseif mode == "ready" then 2.2 else 1.4,
		Transparency = if mode == "idle" then 0.4 else 0,
	}):Play()
	TweenService:Create(Build.scaleOf(slot), Theme.Ease.Quick, { Scale = if mode == "hover" then 1.04 else 1 }):Play()
end

local function beginGhost(d: Drag, p: Vector2)
	local rec = StateController.data and StateController.data.Creatures[d.Id]
	if not rec then return end
	local ghost = Build.new("Frame", {
		Name = "DragGhost", AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(112, 112),
		Position = UDim2.fromOffset(p.X, p.Y), BackgroundColor3 = Theme.BgDark, BackgroundTransparency = 0.25,
		ZIndex = 50, Parent = panel.Gui,
	}, { Build.corner(UDim.new(1, 0)), Build.stroke(GOLD, 2.5, 0) })
	local view = preview(ghost, rec, true)
	view.ZIndex = 51
	local s = Build.scaleOf(ghost)
	s.Scale = 0.6
	TweenService:Create(s, Theme.Ease.Pop, { Scale = 1 }):Play()
	d.Ghost = ghost
	d.Source.Visible = d.From == nil -- a carta da coleção fica (apagada); a vaga esvazia
	if d.From == nil then
		TweenService:Create(Build.scaleOf(d.Source), Theme.Ease.Quick, { Scale = 0.92 }):Play()
	end
	for i in slotFrames do setSlotGlow(i, "ready") end
	Audio.play("UiHover", { pitch = 1.25 })
end

local function endDrag(p: Vector2?)
	local d = drag
	drag = nil
	if not d then return end
	for i in slotFrames do setSlotGlow(i, "idle") end
	hoverSlot = nil
	if not d.Ghost then
		-- Não arrastou: é um clique.
		if d.From then
			local id = lastTeam[d.From]
			if id then selectedId = id end
		else
			selectedId = d.Id
		end
		Audio.play("UiClick")
		InventoryController.refreshDetail()
		InventoryController.refreshSelection()
		return
	end
	local ghost = d.Ghost :: Frame
	d.Source.Visible = true
	TweenService:Create(Build.scaleOf(d.Source), Theme.Ease.Quick, { Scale = 1 }):Play()
	local team = table.clone(lastTeam)
	local target = p and slotAt(p)
	local changed = false
	if target then
		local at = table.find(team, d.Id)
		if at then
			if target > #team then
				table.remove(team, at)
				table.insert(team, d.Id)
			else
				team[at], team[target] = team[target], team[at]
			end
		elseif target <= #team then
			team[target] = d.Id
		else
			table.insert(team, d.Id)
		end
		for i = 1, math.max(#team, #lastTeam) do
			if team[i] ~= lastTeam[i] then changed = true end
		end
	elseif d.From and p and not inside(teamPane, p) then
		if #team <= 1 then
			Build.shake(slotFrames[d.From], 8)
			Audio.play("Error", { volume = 0.6 })
			local Notify = require(script.Parent.NotifyController) :: any
			Notify.show(t("n.teamEmpty"), "error")
		else
			table.remove(team, d.From)
			changed = true
		end
	end
	if changed then
		pendingFx = "Drop"
		Commands.setTeam(team)
		-- O fantasma "voa" até a vaga e some (o servidor manda o estado novo logo em seguida).
		local dest = if target then slotFrames[target] else grid
		local c = dest.AbsolutePosition + dest.AbsoluteSize / 2
		TweenService:Create(ghost, Theme.Ease.Smooth, { Position = UDim2.fromOffset(c.X, c.Y) }):Play()
		TweenService:Create(Build.scaleOf(ghost), Theme.Ease.In, { Scale = 0.2 }):Play()
		task.delay(0.22, function() ghost:Destroy() end)
	else
		TweenService:Create(Build.scaleOf(ghost), Theme.Ease.In, { Scale = 0 }):Play()
		task.delay(0.2, function() ghost:Destroy() end)
		if target or (p and not inside(teamPane, p) and d.From) then Build.shake(ghost, 4) end
	end
end

local function draggable(gui: GuiObject, id: string, from: number?)
	gui.InputBegan:Connect(function(input)
		local kind = input.UserInputType
		if drag or (kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch) then return end
		local fav = gui:FindFirstChild("Fav") :: GuiObject?
		if fav and inside(fav, Vector2.new(input.Position.X, input.Position.Y)) then return end
		drag = { Id = id, From = from, Start = Vector2.new(input.Position.X, input.Position.Y), Source = gui }
	end)
end

---------------------------------------------------------------- coleção
local function sortedIds(data: any): { string }
	local ids = {}
	for id, rec in data.Creatures do
		if not onlyFav or rec.Favorite then table.insert(ids, id) end
	end
	local pwr, rarity = {}, {}
	for _, id in ids do
		local rec = data.Creatures[id]
		pwr[id] = Formulas.stats(rec).Pwr
		rarity[id] = Config.Rarities[Formulas.rarityOf(rec)].Index
	end
	table.sort(ids, function(a, b)
		local ra, rb = data.Creatures[a], data.Creatures[b]
		if (ra.Favorite == true) ~= (rb.Favorite == true) then return ra.Favorite == true end -- favoritos primeiro
		local ka, kb
		if sortMode == "Pwr" then ka, kb = pwr[a], pwr[b]
		elseif sortMode == "Rarity" then ka, kb = rarity[a] * 1e6 + pwr[a], rarity[b] * 1e6 + pwr[b]
		elseif sortMode == "New" then ka, kb = ra.At or 0, rb.At or 0
		else ka, kb = (ra.Level or 1) * 1e6 + pwr[a], (rb.Level or 1) * 1e6 + pwr[b] end
		if ka ~= kb then return ka > kb end
		return a < b
	end)
	return ids
end

local function buildCard(id: string, rec: any, slot: number?, order: number): TextButton
	local card = Build.new("TextButton", { Name = id, LayoutOrder = order, Text = "", AutoButtonColor = false, BackgroundTransparency = 1 })
	local tint = if slot then GOLD elseif rec.Element then VariantFx.color(rec.Element) else Config.Rarities[Formulas.rarityOf(rec)].Color
	Art.frame("Card", { Name = "Skin", ZIndex = 0, ImageColor3 = tint:Lerp(Color3.new(1, 1, 1), 0.4), Parent = card }, 0.14)
	local view = preview(card, rec, false, { Size = UDim2.new(1, -16, 0, 86), Position = UDim2.fromOffset(8, 10) })
	view.ZIndex = 1
	label({ Name = "Stars", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 5), Size = UDim2.fromOffset(84, 15),
		Text = StarFx.rich(rec.Stars, Config.Stars.Max), RichText = true, TextStrokeTransparency = 0.2,
		TextStrokeColor3 = DIM, MaxTextSize = 14, ZIndex = 4, Parent = card })
	levelMedal(card, rec.Level or 1, 32, UDim2.fromOffset(2, 2))
	label({ Name = "Name", Size = UDim2.new(1, -14, 0, 18), Position = UDim2.fromOffset(7, 98),
		Text = VariantFx.name(rec.Species, rec.Element), TextColor3 = nameColor(rec), MaxTextSize = 17, Parent = card })
	pwrLine(card, rec, UDim2.fromOffset(6, 118), UDim2.new(1, -12, 0, 18), Enum.HorizontalAlignment.Center)
	local level = rec.Level or 1
	local frac = if level >= Config.Levels.Max then 1 else math.clamp((rec.Xp or 0) / Config.Levels.xpToNext(level), 0, 1)
	local xp = Build.new("Frame", { Name = "Xp", Size = UDim2.new(1, -26, 0, 4), Position = UDim2.fromOffset(13, 141),
		BackgroundColor3 = DIM, Parent = card }, { Build.corner(UDim.new(1, 0)) })
	Build.new("Frame", { Size = UDim2.fromScale(frac, 1), BackgroundColor3 = Color3.new(1, 1, 1), Parent = xp },
		{ Build.corner(UDim.new(1, 0)), Build.gradient(Color3.fromRGB(255, 236, 140), Color3.fromRGB(255, 170, 60)) })
	if slot then
		local pill = label({ Name = "InTeam", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -6, 0, 6),
			Size = UDim2.fromOffset(52, 18), Text = t("inv.slotTag", { n = slot }), TextColor3 = Theme.BgDark,
			TextStrokeTransparency = 1, BackgroundColor3 = Theme.Gold, BackgroundTransparency = 0, MaxTextSize = 12,
			ZIndex = 4, Parent = card })
		Build.corner(UDim.new(1, 0)).Parent = pill
	end
	-- Estrela de favorito (clique liga/desliga; não inicia arraste).
	local star = Build.new("ImageButton", { Name = "Fav", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -6, 0, if slot then 27 else 6),
		Size = UDim2.fromOffset(24, 24), BackgroundTransparency = 1, ZIndex = 7, Parent = card })
	Art.setIcon(star, "XpStar")
	star.ImageColor3 = if rec.Favorite then Color3.new(1, 1, 1) else Color3.fromRGB(90, 90, 110)
	star.ImageTransparency = if rec.Favorite then 0 else 0.35
	star.MouseEnter:Connect(function() TweenService:Create(Build.scaleOf(star), Theme.Ease.Quick, { Scale = 1.25 }):Play() end)
	star.MouseLeave:Connect(function() TweenService:Create(Build.scaleOf(star), Theme.Ease.Quick, { Scale = 1 }):Play() end)
	star.Activated:Connect(function()
		Build.pop(star, 0.5)
		Commands.favorite(id, not rec.Favorite)
	end)
	if not firstSync and not seen[id] then
		local newTag = label({ Name = "New", Position = UDim2.fromOffset(30, 26), Size = UDim2.fromOffset(52, 20),
			Text = "NEW!", TextColor3 = Theme.Gold, MaxTextSize = 18, Rotation = -12, ZIndex = 6, Parent = card })
		task.spawn(function()
			while newTag.Parent do
				Build.pop(newTag, 0.15)
				task.wait(0.9)
			end
		end)
	end
	-- Hover: cresce um pouco.
	local s = Build.scaleOf(card)
	card.MouseEnter:Connect(function()
		if not drag then TweenService:Create(s, Theme.Ease.Quick, { Scale = 1.04 }):Play() end
	end)
	card.MouseLeave:Connect(function()
		if not (drag and drag.Source == card) then TweenService:Create(s, Theme.Ease.Quick, { Scale = 1 }):Play() end
	end)
	draggable(card, id, nil)
	return card
end

function InventoryController.refreshSelection()
	for id, card in cards do
		local skin = card:FindFirstChild("Skin") :: ImageLabel?
		local sel = card:FindFirstChild("Selected")
		if id == selectedId and not sel then
			Build.new("UIStroke", { Name = "Selected", Color = Color3.new(1, 1, 1), Thickness = 2.5,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = card })
			Build.new("UICorner", { CornerRadius = UDim.new(0, 12), Parent = card })
			if skin then Build.pop(card, 0.06) end
		elseif id ~= selectedId and sel then
			sel:Destroy()
			local corner = card:FindFirstChildOfClass("UICorner")
			if corner then corner:Destroy() end
		end
	end
	for i, slot in slotFrames do
		local mark = slot:FindFirstChild("Selected")
		local on = selectedId ~= nil and lastTeam[i] == selectedId
		if mark then (mark :: GuiObject).Visible = on end
	end
end

---------------------------------------------------------------- ficha do selecionado
function InventoryController.refreshDetail()
	detail:ClearAllChildren()
	local data = StateController.data
	local rec = data and selectedId and data.Creatures[selectedId]
	if not rec or not data then
		selectedId = nil
		label({ Size = UDim2.fromScale(1, 1), Text = t("inv.select"), TextColor3 = Theme.TextDim, MaxTextSize = 18,
			Font = Theme.FontBody, Parent = detail })
		return
	end
	local id = selectedId :: string
	local slot = table.find(data.Equipped, id)
	-- Brasão da classe antes do nome; o nome da classe abre a linha de baixo, na cor dela.
	local class = Config.Classes.of(rec.Species)
	ClassBadge.icon(detail, rec.Species, 28, { Position = UDim2.fromOffset(8, 5) })
	label({ Position = UDim2.fromOffset(if class then 40 else 12, 6), Size = UDim2.new(0.34, if class then -28 else 0, 0, 26), Text = VariantFx.name(rec.Species, rec.Element),
		TextColor3 = nameColor(rec), MaxTextSize = 24, TextXAlignment = Enum.TextXAlignment.Left, Parent = detail })
	local classText = if class then `<font color="#{class.Color:Lerp(Color3.new(1, 1, 1), 0.3):ToHex()}">{t("class." .. class.Id)}</font>  ·  ` else ""
	label({ Position = UDim2.fromOffset(12, 32), Size = UDim2.new(0.42, 0, 0, 18), RichText = true,
		Text = `{classText}{t("rarity." .. Formulas.rarityOf(rec))}  ·  {t("size." .. rec.Size)}  ·  {t("inv.lvl", { n = rec.Level or 1 })}`,
		TextColor3 = Theme.TextDim, MaxTextSize = 15, Font = Theme.FontBody, TextXAlignment = Enum.TextXAlignment.Left, Parent = detail })
	-- Atributos (cor = nota do Potencial daquele atributo).
	local stats = Formulas.stats(rec)
	local attrs = Build.new("Frame", { Position = UDim2.fromOffset(10, 56), Size = UDim2.new(0.44, 0, 0, 34),
		BackgroundTransparency = 1, Parent = detail }, { Build.list(Enum.FillDirection.Horizontal, 4, Enum.HorizontalAlignment.Left) })
	for i, key in Config.Attributes.Keys do
		local cell = Build.new("Frame", { Size = UDim2.new(0.25, -4, 1, 0), BackgroundColor3 = DIM, BackgroundTransparency = 0.3,
			LayoutOrder = i, Parent = attrs }, { Build.corner(UDim.new(0, 6)) })
		label({ Size = UDim2.new(1, 0, 0, 12), Position = UDim2.fromOffset(0, 2), Text = t(`attr.{key}`), TextColor3 = Theme.TextDim,
			Font = Theme.FontBody, MaxTextSize = 10, Parent = cell })
		label({ Size = UDim2.new(1, -2, 0, 17), Position = UDim2.fromOffset(1, 14), Text = Format.number((stats :: any)[key]),
			TextColor3 = Formulas.potentialGrade(rec, key).Color, MaxTextSize = 16, Parent = cell })
	end
	-- Comida favorita (se já descoberta).
	local entry = data.Bestiary[rec.Species]
	if type(entry) == "table" and type(entry.Tastes) == "table" then
		for _, food in Config.Food.Types do
			if entry.Tastes[food.Id] == "Love" then
				Art.icon("Heart", { Position = UDim2.new(0.34, 16, 0, 10), Size = UDim2.fromOffset(18, 18), Parent = detail })
				Art.icon(food.Art, { Position = UDim2.new(0.34, 36, 0, 6), Size = UDim2.fromOffset(26, 26), Parent = detail })
			end
		end
	end
	local full = #data.Equipped >= data.Slots
	local action = Build.button({
		Name = "Action", Size = UDim2.fromOffset(150, 44), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -170, 0, 14),
		Text = if slot then t("inv.unequip") elseif full then t("inv.full") else t("inv.equip"),
		Color = if slot then Theme.Locked else Theme.Good, TextSize = 18, Parent = detail,
	}, function()
		if slot then
			if #data.Equipped <= 1 then
				local Notify = require(script.Parent.NotifyController) :: any
				Notify.show(t("n.teamEmpty"), "error")
				return
			end
			pendingFx = "Drop"
			Commands.unequip(id)
		else
			pendingFx = "Drop"
			Commands.equip(id)
		end
	end)
	if full and not slot then
		Build.setDisabled(action, true)
		label({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -170, 0, 60), Size = UDim2.fromOffset(150, 30),
			Text = t("inv.dragSwap"), TextColor3 = Theme.TextDim, MaxTextSize = 12, Font = Theme.FontBody, Parent = detail })
	end
	local price = Formulas.sellPrice(rec)
	local canSell = not slot and not rec.Protected and not rec.Favorite and price > 0
	local favBtn = Build.iconButton("XpStar", { Name = "Fav", Size = UDim2.fromOffset(46, 46), AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -330, 0, 13), Parent = detail }, function()
		Commands.favorite(id, not rec.Favorite)
	end)
	favBtn.ImageColor3 = if rec.Favorite then Color3.new(1, 1, 1) else Color3.fromRGB(90, 90, 110)
	label({ AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(1, -353, 0, 60), Size = UDim2.fromOffset(80, 16),
		Text = t(if rec.Favorite then "inv.unfav" else "inv.fav"), TextColor3 = if rec.Favorite then GOLD else Theme.TextDim,
		MaxTextSize = 12, Font = Theme.FontBody, Parent = detail })
	local armed = false
	local sell: TextButton
	sell = Build.button({
		Name = "Sell", Size = UDim2.fromOffset(150, 44), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 14),
		Text = if canSell then t("inv.sell", { n = Format.number(price) }) else t(if rec.Protected then "inv.protected" elseif rec.Favorite then "inv.favTag" else "inv.inTeam"),
		Color = Color3.fromRGB(200, 150, 50), TextSize = 17, Parent = detail,
	}, function()
		if not armed then
			armed = true
			sell.Text = t("inv.sellConfirm")
			Build.setButtonColor(sell, Theme.Bad)
			Build.pop(sell, 0.12)
			task.delay(2.5, function()
				if armed and sell.Parent then
					armed = false
					sell.Text = t("inv.sell", { n = Format.number(price) })
					Build.setButtonColor(sell, Color3.fromRGB(200, 150, 50))
				end
			end)
			return
		end
		armed = false
		Commands.sell(id)
	end)
	if not canSell then Build.setDisabled(sell, true) end
	Build.pop(detail, 0.03)
end

---------------------------------------------------------------- time
local function buildSlot(i: number, id: string?, rec: any?)
	local slot = slotFrames[i]
	slot:ClearAllChildren()
	Build.corner(Theme.Corner).Parent = slot
	Build.new("UIStroke", { Name = "Rim", Color = Theme.StrokeSoft, Thickness = 1.4, Transparency = 0.4, Parent = slot })
	Build.new("Frame", { Name = "Selected", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 4, Parent = slot },
		{ Build.corner(Theme.Corner), Build.stroke(Color3.new(1, 1, 1), 2.5, 0) })
	-- Número da vaga (a 1ª é a líder, com coroa).
	local tagColor = if i == 1 then GOLD else Theme.TextDim
	if i == 1 then
		Art.icon("Crown", { Position = UDim2.fromOffset(8, 6), Size = UDim2.fromOffset(22, 22), ZIndex = 3, Parent = slot })
	end
	label({ Position = UDim2.fromOffset(if i == 1 then 32 else 10, 7), Size = UDim2.fromOffset(90, 20),
		Text = if i == 1 then t("inv.leader") else `#{i}`, TextColor3 = tagColor, MaxTextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 3, Parent = slot })
	if not (id and rec) then
		slot.BackgroundColor3 = DIM
		local plus = Art.icon("Plus", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.42),
			Size = UDim2.fromOffset(30, 30), ImageTransparency = 0.45, Parent = slot })
		label({ AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.42, 20), Size = UDim2.new(1, -20, 0, 20),
			Text = t("inv.dropHere"), TextColor3 = Theme.TextDim, MaxTextSize = 14, Font = Theme.FontBody, Parent = slot })
		task.spawn(function() -- respira devagar, chamando o arraste
			while plus.Parent do
				TweenService:Create(plus, TweenInfo.new(1.1, Enum.EasingStyle.Sine), { ImageTransparency = 0.15 }):Play()
				task.wait(1.1)
				TweenService:Create(plus, TweenInfo.new(1.1, Enum.EasingStyle.Sine), { ImageTransparency = 0.55 }):Play()
				task.wait(1.1)
			end
		end)
		return
	end
	local color = if rec.Element then VariantFx.color(rec.Element) else Config.Rarities[Formulas.rarityOf(rec)].Color
	slot.BackgroundColor3 = Color3.new(1, 1, 1)
	Build.gradient(color:Lerp(Theme.Bg, 0.5), Theme.BgDark, 0).Parent = slot
	local view = preview(slot, rec, true, { Position = UDim2.fromOffset(6, 18), Size = UDim2.new(0, 112, 1, -20) })
	view.ZIndex = 2
	label({ Position = UDim2.fromOffset(124, 14), Size = UDim2.new(1, -164, 0, 24), Text = (if rec.Favorite then "★ " else "") .. VariantFx.name(rec.Species, rec.Element),
		TextColor3 = nameColor(rec), MaxTextSize = 21, TextXAlignment = Enum.TextXAlignment.Left, Parent = slot })
	label({ Position = UDim2.fromOffset(124, 38), Size = UDim2.new(1, -134, 0, 16), Text = StarFx.rich(rec.Stars, Config.Stars.Max),
		RichText = true, MaxTextSize = 14, TextXAlignment = Enum.TextXAlignment.Left, TextStrokeTransparency = 0.2,
		TextStrokeColor3 = DIM, Parent = slot })
	pwrLine(slot, rec, UDim2.fromOffset(124, 58), UDim2.new(1, -134, 0, 18), Enum.HorizontalAlignment.Left)
	local level = rec.Level or 1
	local frac = if level >= Config.Levels.Max then 1 else math.clamp((rec.Xp or 0) / Config.Levels.xpToNext(level), 0, 1)
	label({ Position = UDim2.fromOffset(124, 80), Size = UDim2.fromOffset(46, 16), Text = t("inv.lvl", { n = level }), TextColor3 = GOLD,
		MaxTextSize = 14, TextXAlignment = Enum.TextXAlignment.Left, Parent = slot })
	local xp = Build.new("Frame", { Position = UDim2.fromOffset(172, 86), Size = UDim2.new(1, -186, 0, 5), BackgroundColor3 = DIM, Parent = slot },
		{ Build.corner(UDim.new(1, 0)) })
	Build.new("Frame", { Size = UDim2.fromScale(frac, 1), BackgroundColor3 = Color3.new(1, 1, 1), Parent = xp },
		{ Build.corner(UDim.new(1, 0)), Build.gradient(Color3.fromRGB(255, 236, 140), Color3.fromRGB(255, 170, 60)) })
	-- X: guarda na coleção (o servidor não deixa o time ficar vazio).
	local close = Build.iconButton("Close", { Name = "Remove", Size = UDim2.fromOffset(28, 28), AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -6, 0, 6), Parent = slot }, function()
		if #lastTeam <= 1 then
			Build.shake(slot, 8)
			local Notify = require(script.Parent.NotifyController) :: any
			Notify.show(t("n.teamEmpty"), "error")
			return
		end
		pendingFx = "Drop"
		Commands.unequip(id)
	end)
	close.ZIndex = 6
	-- A área inteira da vaga é arrastável (o X por cima continua só clicável).
	local hit = Build.new("TextButton", { Name = "Grab", Text = "", BackgroundTransparency = 1, Size = UDim2.new(1, -40, 1, 0),
		ZIndex = 5, Parent = slot })
	draggable(hit, id, i)
end

local function buildPresets(data: any)
	presetRow:ClearAllChildren()
	Build.list(Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Center).Parent = presetRow
	for i = 1, Config.Combat.TeamPresets do
		local ids = data.TeamPresets and data.TeamPresets[i] or {}
		local active = #ids > 0 and #ids == #data.Equipped
		if active then
			for k, v in ids do
				if data.Equipped[k] ~= v then active = false end
			end
		end
		local tile = Build.new("Frame", { Name = "Preset" .. i, LayoutOrder = i, Size = UDim2.new(1 / Config.Combat.TeamPresets, -6, 1, 0),
			BackgroundColor3 = if active then Color3.fromRGB(70, 60, 30) else Theme.BgDark, Parent = presetRow },
			{ Build.corner(Theme.CornerSmall), Build.stroke(if active then GOLD else Theme.StrokeSoft, if active then 2 else 1, if active then 0 else 0.4) })
		label({ Position = UDim2.fromOffset(0, 4), Size = UDim2.new(1, 0, 0, 18), Text = t("inv.preset", { n = i }),
			TextColor3 = if active then GOLD else Theme.Text, MaxTextSize = 15, Parent = tile })
		-- Mini retratos: nomes curtos das espécies do preset.
		local names = {}
		for _, pid in ids do
			local rec = data.Creatures[pid]
			if rec then table.insert(names, string.sub(rec.Species, 1, 5)) end
		end
		label({ Position = UDim2.fromOffset(4, 22), Size = UDim2.new(1, -8, 0, 15), Text = if #names > 0 then table.concat(names, " · ") else t("inv.presetEmpty"),
			TextColor3 = Theme.TextDim, MaxTextSize = 12, Font = Theme.FontBody, Parent = tile })
		local load = Build.button({ Name = "Load", Size = UDim2.new(0.5, -5, 0, 38), Position = UDim2.new(0, 4, 1, -42),
			Text = t("inv.load"), Color = Theme.Good, TextSize = 18, Parent = tile }, function()
			pendingFx = "Preset"
			Commands.teamPreset("Load", i)
		end)
		if #names == 0 or active then Build.setDisabled(load, true) end
		Build.button({ Name = "Save", Size = UDim2.new(0.5, -5, 0, 38), Position = UDim2.new(0.5, 1, 1, -42),
			Text = t("inv.save"), Color = Color3.fromRGB(200, 150, 50), TextSize = 18, Parent = tile }, function()
			Commands.teamPreset("Save", i)
		end)
	end
end

---------------------------------------------------------------- guia (tutorial do time)
local function clearCoach()
	for _, gui in { panel.Gui:FindFirstChild("CoachArrow"), detail.Parent and detail.Parent:FindFirstChild("Coach"),
		teamPane:FindFirstChild("CoachGlow") } do
		if gui then gui:Destroy() end
	end
	for _, card in cards do
		local glow = card:FindFirstChild("CoachGlow")
		if glow then glow:Destroy() end
	end
	coachArrow, coachTarget = nil, nil
	detail.Visible = true
end

local function pulse(stroke: UIStroke)
	task.spawn(function()
		while stroke.Parent do
			TweenService:Create(stroke, TweenInfo.new(0.55, Enum.EasingStyle.Sine), { Transparency = 0 }):Play()
			task.wait(0.55)
			TweenService:Create(stroke, TweenInfo.new(0.55, Enum.EasingStyle.Sine), { Transparency = 0.6 }):Play()
			task.wait(0.55)
		end
	end)
end

local function renderCoach()
	clearCoach()
	local g = guide
	local data = StateController.data
	if not g or not data or not panel.IsOpen then return end
	-- O Runan do guia sumiu (vendido): usa qualquer um fora do time.
	if not data.Creatures[g.Id] then
		for id in data.Creatures do
			if not table.find(data.Equipped, id) then g.Id = id break end
		end
	end
	if g.Stage == 1 and (table.find(data.Equipped, g.Id) or not data.Creatures[g.Id]) then
		g.Stage = 2
	end
	local right = detail.Parent :: Frame
	detail.Visible = false
	local coach = Build.new("Frame", { Name = "Coach", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1),
		Size = detail.Size, BackgroundColor3 = Color3.fromRGB(44, 36, 18), ZIndex = 20, Parent = right },
		{ Build.corner(Theme.Corner) })
	local rim = Build.stroke(GOLD, 2.5, 0)
	rim.Parent = coach
	pulse(rim)
	Art.icon("Barn", { Position = UDim2.fromOffset(10, 16), Size = UDim2.fromOffset(64, 64), ZIndex = 21, Parent = coach })
	local rec = data.Creatures[g.Id]
	local name = if rec then VariantFx.name(rec.Species, rec.Element) else "Runan"
	label({ Position = UDim2.fromOffset(84, 10), Size = UDim2.new(1, if g.Stage == 2 then -250 else -96, 1, -20),
		Text = if g.Stage == 1 then t("tut.team.drag", { name = name }) else t("tut.team.presets"),
		TextColor3 = Theme.Text, MaxTextSize = 19, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 21, Parent = coach })
	Build.pop(coach, 0.08)
	if g.Stage == 1 then
		local card = cards[g.Id]
		if not card then return end
		local glow = Build.new("UIStroke", { Name = "CoachGlow", Color = GOLD, Thickness = 4, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = card })
		pulse(glow)
		Build.new("UICorner", { CornerRadius = UDim.new(0, 12), Parent = card })
		task.defer(function() -- rola a coleção até a carta
			if card.Parent then
				grid.CanvasPosition = Vector2.new(0, math.max(0, card.AbsolutePosition.Y - grid.AbsolutePosition.Y + grid.CanvasPosition.Y - 8))
			end
		end)
		coachTarget = card
	else
		local glow = Build.new("Frame", { Name = "CoachGlow", Position = presetRow.Position - UDim2.fromOffset(4, 30),
			Size = presetRow.Size + UDim2.fromOffset(8, 34), BackgroundTransparency = 1, ZIndex = 0, Parent = teamPane },
			{ Build.corner(Theme.Corner) })
		pulse(Build.new("UIStroke", { Color = GOLD, Thickness = 3, Parent = glow }))
		coachTarget = presetRow
		Build.button({ Name = "Ok", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 0),
			Size = UDim2.fromOffset(150, 48), Text = t("tut.team.ok"), Color = Theme.Good, TextSize = 20, Parent = coach }, function()
			local done = g.Done
			guide = nil
			clearCoach()
			done()
		end).ZIndex = 22
	end
	coachArrow = label({ Name = "CoachArrow", AnchorPoint = Vector2.new(0.5, 1), Size = UDim2.fromOffset(60, 60), Text = "⬇",
		TextColor3 = GOLD, TextStrokeTransparency = 0, MaxTextSize = 56, ZIndex = 45, Parent = panel.Gui })
end

function InventoryController.startGuide(id: string, done: () -> ())
	guide = { Id = id, Stage = 1, Done = done }
	if panel.IsOpen then
		InventoryController.rebuild()
	else
		panel:open()
	end
end

function InventoryController.guiding(): boolean
	return guide ~= nil
end

---------------------------------------------------------------- montagem
local function rebuild()
	local data = StateController.data
	if not data then
		return
	end
	if drag then
		dirty = true
		return
	end
	dirty = false
	for _, card in cards do card:Destroy() end
	table.clear(cards)
	table.clear(spinning)
	local before = lastTeam
	lastTeam = table.clone(data.Equipped)
	-- Time
	local total = 0
	for i = 1, data.Slots do
		local id = data.Equipped[i]
		local rec = id and data.Creatures[id]
		if rec then total += Formulas.stats(rec).Pwr end
		buildSlot(i, id, rec)
		if pendingFx and id ~= before[i] then
			local slot = slotFrames[i]
			Build.pop(slot, 0.1)
			Build.flash(slot, if id then GOLD else Theme.Locked, 0.35)
		end
	end
	teamPwr.Text = t("inv.teamPwr", { n = Format.number(total) })
	buildPresets(data)
	-- Coleção
	local ids = sortedIds(data)
	for i, id in ids do
		local card = buildCard(id, data.Creatures[id], table.find(data.Equipped, id), i)
		card.Parent = grid
		cards[id] = card
	end
	emptyLabel.Visible = #ids == 0
	emptyLabel.Text = t(if onlyFav and next(data.Creatures) then "inv.noFav" else "inv.empty")
	countLabel.Text = `{t("inv.collection")}  ·  {t("inv.count", { n = #ids, max = Config.Economy.InventoryLimit })}`
	for _, b in sortRow:GetChildren() do
		if b:IsA("TextButton") then
			Build.setButtonColor(b, if b.Name == sortMode then Theme.Info
				elseif b.Name == "OnlyFav" and onlyFav then Color3.fromRGB(230, 170, 40) else Theme.Locked)
		end
	end
	if pendingFx == "Drop" or pendingFx == "Preset" then
		Audio.play("Equip", { pitch = if pendingFx == "Preset" then 1.15 else 1 })
	end
	pendingFx = nil
	if selectedId and not data.Creatures[selectedId] then selectedId = nil end
	InventoryController.refreshDetail()
	InventoryController.refreshSelection()
	if guide and guide.Stage == 1 and table.find(data.Equipped, guide.Id) then
		guide.Stage = 2 -- conseguiu: entra no time → passo dos times salvos
		Audio.play("Sparkle", { pitch = 1.2 })
	end
	renderCoach()
end
InventoryController.rebuild = rebuild

local function markAllSeen()
	local data = StateController.data
	if data then
		for id in data.Creatures do seen[id] = true end
	end
end

function InventoryController.Init()
	panel = PanelLib.new("InventoryPanel", "inv.title", Vector2.new(1000, 640))
	local body = panel.Body

	-- Esquerda: time + presets.
	teamPane = Build.new("Frame", { Name = "Team", Size = UDim2.new(0, 340, 1, 0), BackgroundColor3 = Theme.BgDark,
		BackgroundTransparency = 0.35, Parent = body }, { Build.corner(Theme.Corner), Build.padding(8) })
	label({ Size = UDim2.new(0.5, 0, 0, 26), Text = t("inv.team"), TextColor3 = GOLD, MaxTextSize = 22,
		TextXAlignment = Enum.TextXAlignment.Left, Name = "Title", Parent = teamPane })
	teamPwr = label({ Position = UDim2.fromScale(0.5, 0), Size = UDim2.new(0.5, 0, 0, 26), Text = "", TextColor3 = Color3.fromRGB(255, 170, 120),
		MaxTextSize = 16, TextXAlignment = Enum.TextXAlignment.Right, Parent = teamPane })
	for i = 1, Config.Combat.TeamSize do
		slotFrames[i] = Build.new("Frame", { Name = "Slot" .. i, Position = UDim2.new(0, 0, 0, 32 + (i - 1) * 110),
			Size = UDim2.new(1, 0, 0, 102), BackgroundColor3 = DIM, Parent = teamPane })
	end
	local presetTop = 32 + Config.Combat.TeamSize * 110 + 4
	label({ Position = UDim2.fromOffset(0, presetTop), Size = UDim2.new(1, 0, 0, 22), Text = t("inv.presets"), TextColor3 = GOLD,
		MaxTextSize = 17, TextXAlignment = Enum.TextXAlignment.Left, Name = "PresetTitle", Parent = teamPane })
	presetRow = Build.new("Frame", { Name = "Presets", Position = UDim2.fromOffset(0, presetTop + 26), Size = UDim2.new(1, 0, 0, 94),
		BackgroundTransparency = 1, Parent = teamPane })

	-- Direita: coleção + ficha.
	local right = Build.new("Frame", { Name = "Collection", Position = UDim2.fromOffset(350, 0), Size = UDim2.new(1, -350, 1, 0),
		BackgroundTransparency = 1, Parent = body })
	countLabel = label({ Size = UDim2.new(0.38, 0, 0, 26), Text = "", TextColor3 = GOLD, MaxTextSize = 20,
		TextXAlignment = Enum.TextXAlignment.Left, Parent = right })
	sortRow = Build.new("Frame", { Name = "Sort", AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0.62, 0, 0, 30), BackgroundTransparency = 1, Parent = right },
		{ Build.list(Enum.FillDirection.Horizontal, 4, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center) })
	for i, mode in SORTS do
		Build.button({ Name = mode, LayoutOrder = i, Size = UDim2.fromOffset(66, 30), Text = t("inv.sort." .. mode),
			Color = Theme.Locked, TextSize = 13, Parent = sortRow }, function()
			if sortMode == mode then return end
			sortMode = mode
			rebuild()
		end)
	end
	Build.button({ Name = "OnlyFav", LayoutOrder = 0, Size = UDim2.fromOffset(84, 30), Text = "★ " .. t("inv.favs"),
		Color = Theme.Locked, TextSize = 13, Parent = sortRow }, function()
		onlyFav = not onlyFav
		rebuild()
	end)
	label({ Position = UDim2.fromOffset(0, 28), Size = UDim2.new(1, 0, 0, 16), Text = t("inv.hint"), TextColor3 = Theme.TextDim,
		MaxTextSize = 13, Font = Theme.FontBody, TextXAlignment = Enum.TextXAlignment.Left, Name = "Hint", Parent = right })
	grid = Build.new("ScrollingFrame", {
		Name = "Grid", Position = UDim2.fromOffset(0, 48), Size = UDim2.new(1, 0, 1, -160),
		BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 6, ScrollBarImageColor3 = Theme.Gold,
		AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), Parent = right,
	}, {
		Build.new("UIGridLayout", { CellSize = UDim2.fromOffset(126, 152), CellPadding = UDim2.fromOffset(8, 8),
			SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Left }),
		Build.padding(6),
	})
	emptyLabel = label({ Name = "Empty", Position = UDim2.fromOffset(0, 60), Size = UDim2.new(1, 0, 0.4, 0), Text = t("inv.empty"),
		TextColor3 = Theme.TextDim, MaxTextSize = 24, Visible = false, Parent = right })
	detail = Build.new("Frame", { Name = "Detail", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 104), BackgroundColor3 = Theme.BgDark, BackgroundTransparency = 0.2, Parent = right },
		{ Build.corner(Theme.Corner), Build.stroke(Theme.StrokeSoft, 1, 0.4) })

	panel.Opened:Connect(rebuild)
	panel.Closed:Connect(function()
		markAllSeen()
		if drag then endDrag(nil) end
	end)
	Locale.Changed:Connect(function()
		emptyLabel.Text = t("inv.empty")
		if panel.IsOpen then rebuild() end
	end)

	-- Arraste: segue o dedo/mouse; solta em qualquer lugar.
	UserInputService.InputChanged:Connect(function(input)
		local d = drag
		if not d then return end
		if input.UserInputType ~= Enum.UserInputType.MouseMovement and input.UserInputType ~= Enum.UserInputType.Touch then return end
		local p = Vector2.new(input.Position.X, input.Position.Y)
		if not d.Ghost then
			if (p - d.Start).Magnitude < 8 then return end
			beginGhost(d, p)
		end
		local ghost = d.Ghost
		if ghost then ghost.Position = UDim2.fromOffset(p.X, p.Y) end
		local over = slotAt(p)
		if over ~= hoverSlot then
			if hoverSlot then setSlotGlow(hoverSlot, "ready") end
			hoverSlot = over
			if over then
				setSlotGlow(over, "hover")
				Audio.play("UiHover", { pitch = 1.1 + over * 0.08 })
			end
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if not drag then return end
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then return end
		endDrag(Vector2.new(input.Position.X, input.Position.Y))
		if dirty then task.defer(function() if panel.IsOpen and not drag then rebuild() end end) end
	end)

	-- Gira só os modelos marcados (vagas do time e fantasma), só com o painel aberto.
	RunService.PreRender:Connect(function()
		if not panel.IsOpen then return end
		local now = os.clock()
		local arrow, target = coachArrow, coachTarget
		if arrow and target and target.Parent then
			local c = target.AbsolutePosition
			arrow.Visible = drag == nil
			arrow.Position = UDim2.fromOffset(c.X + target.AbsoluteSize.X / 2, c.Y + 6 - math.abs(math.sin(now * 4)) * 12)
		end
		for model in spinning do
			if model.Parent then
				local _, size = model:GetBoundingBox()
				model:PivotTo(CFrame.new(0, -size.Y / 2 + math.sin(now * 2) * 0.12, 0) * CFrame.Angles(0, now * 0.8, 0))
			else
				spinning[model] = nil
			end
		end
	end)
end

function InventoryController.Start()
	StateController.Changed:Connect(function(data)
		if firstSync then
			firstSync = false
			for id in data.Creatures do seen[id] = true end
		end
		if panel.IsOpen then rebuild() end
	end)
	Net.event("Fx").OnClientEvent:Connect(function(name: string, payload)
		local Notify = require(script.Parent.NotifyController) :: any
		if name == "CreatureSold" then
			Audio.play("Purchase", { pitch = 1.1 })
			Notify.show(t("n.sold", { species = payload.Species, n = Format.number(payload.Amount) }), "reward")
		elseif name == "Equipped" or name == "Unequipped" then
			Audio.play(if name == "Equipped" then "Equip" else "Unequip")
		elseif name == "Favorited" then
			Audio.play(if payload.On then "Sparkle" else "UiClick", { pitch = if payload.On then 1.3 else 0.9 })
			task.defer(function()
				local card = cards[payload.CreatureId]
				local fav = card and card:FindFirstChild("Fav") :: GuiObject?
				if fav then Build.pop(fav, 0.6) end
			end)
		elseif name == "PresetSaved" then
			Audio.play("Collect", { pitch = 1.2 })
			Notify.show(t("n.presetSaved", { n = payload.Index }), "success")
			task.defer(function()
				local tile = presetRow and presetRow:FindFirstChild("Preset" .. tostring(payload.Index)) :: GuiObject?
				if tile then
					Build.pop(tile, 0.15)
					Build.flash(tile, GOLD, 0.4)
				end
			end)
		elseif name == "PresetLoaded" then
			Audio.play("Sparkle")
			Notify.show(t("n.presetLoaded"), "success")
		elseif name == "AutoEquipped" then
			-- Domou com vaga no time: avisa depois da revelação da captura.
			local ids = payload.Ids or {}
			task.delay(3.2, function()
				local rec = StateController.data and StateController.data.Creatures[ids[#ids]]
				Audio.play("Equip", { pitch = 1.1 })
				Notify.show(t("n.autoTeam", { name = if rec then VariantFx.name(rec.Species, rec.Element) else "Runan" }), "success")
			end)
		end
	end)
end

return InventoryController
