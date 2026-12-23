--!strict
-- Santuário da Fusão (GDD §13, MVP.md §11, Config/Stars, FusionService).
-- O altar conecta os dois pedestais à estrela, sem placas no mundo.
-- Painel "Altar da Ascensão": escolha a principal; as 2 oferendas iguais (mesma espécie e estrelas)
-- se preenchem sozinhas (dá para trocar). Mostra ★ antes → depois e a força nova.
-- Ritual: quando o servidor confirma (Fx "Fusion"), as três aparecem no altar e nos pedestais,
-- os canais acendem, as oferendas sobem e se fundem na principal, flash, estrela nova e fanfarra.
-- Quem fundiu vê em cena (câmera + faixas de cinema + banner); quem está perto vê só o mundo.
-- Só visual e intenção: o servidor decide tudo (Fuse).

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Net = require(Shared.Net)
local Locale = require(Shared.Locale)
local Format = require(Shared.Util.Format)
local Formulas = require(Shared.Util.Formulas)
local Trove = require(Shared.Util.Trove)
local CreatureVisual = require(script.Parent.Parent.Lib.CreatureVisual)
local FormFx = require(script.Parent.Parent.Lib.FormFx)
local Commands = require(script.Parent.Parent.Lib.Commands)
local Theme = require(script.Parent.Parent.UI.Theme)
local Build = require(script.Parent.Parent.UI.Build)
local Art = require(script.Parent.Parent.UI.Art)
local PanelLib = require(script.Parent.Parent.UI.Panel)
local Audio = require(script.Parent.Parent.Lib.Audio)
local Juice = require(script.Parent.Parent.Lib.Juice)
local StarFx = require(script.Parent.Parent.Lib.StarFx)
local VariantFx = require(script.Parent.Parent.Lib.VariantFx)
local StateController = require(script.Parent.StateController)
local MusicController = require(script.Parent.MusicController)

local FusionController = {}

local Stars = Config.Stars
local ARCANE = Color3.fromRGB(150, 95, 255)
local ARCANE_SOFT = Color3.fromRGB(196, 160, 255)
local localPlayer = Players.LocalPlayer

-- Santuário (mapa no Studio) ---------------------------------------------------------------------
local sanctum: Instance? = nil
local altar: BasePart? = nil
local pedestals: { BasePart } = {}
local crystals: { { Model: Model, Base: CFrame, Phase: number } } = {}
local crystalBoost = 0 -- o ritual acelera os cristais

-- Painel -----------------------------------------------------------------------------------------
type Slot = { Frame: Frame, View: ViewportFrame, Stars: TextLabel, Name: TextLabel, Empty: TextLabel, Id: string? }
type Card = { Frame: Frame, Ring: UIStroke, Dim: Frame, Badge: TextLabel, Count: TextLabel }

local panel: PanelLib.Panel
local slots: { Slot } = {} -- 1 = principal, 2 e 3 = oferendas
local cards: { [string]: Card } = {}
local list: ScrollingFrame
local hint: TextLabel
local preview: TextLabel
local powerLabel: TextLabel
local goButton: TextButton
local filter: TextButton
local reset: TextButton
local heading: TextLabel
local onlyReady = false
local confirming = false
local usable: {[string]:number} = {}
local anyReady = false
local selMain: string? = nil
local selAux: { string } = {}
local pending = false
local ritualMine = false

local function creatures(): { [string]: any }
	local data = StateController.data
	return if data then data.Creatures else {}
end

local function isEquipped(id: string): boolean
	local data = StateController.data
	return data ~= nil and table.find(data.Equipped, id) ~= nil
end

local function alike(a: any, b: any): boolean
	return a.Species == b.Species and Stars.clamp(a.Stars) == Stars.clamp(b.Stars)
end

-- A própria criatura pode ser protegida. As duas cópias precisam estar livres.
local function group(rec:any)
	return rec.Species.."@"..Stars.clamp(rec.Stars)
end

local function copies(rec:any):number
	return (usable[group(rec)] or 0) + (if rec.Protected then 1 else 0)
end

local function canFuse(rec:any):boolean
	return Stars.clamp(rec.Stars)<Stars.Max and copies(rec)>=3
end

local function setPreview(view: ViewportFrame, rec: any?)
	view:ClearAllChildren()
	if not rec then
		return
	end
	local model = CreatureVisual.model(rec.Species, rec.Stage)
	CreatureVisual.applyVariants(model, rec.Species, rec.Element, rec.Size, false)
	VariantFx.uiAura(view, rec.Element)
	if model.PrimaryPart and not model.PrimaryPart:IsA("MeshPart") then
		model.PrimaryPart=nil
		model.WorldPivot=CFrame.identity
	end
	local center,size=model:GetBoundingBox()
	local yaw=if rec.Species=="Sylvar" then 18 else -15
	model:PivotTo(CFrame.Angles(0,math.rad(yaw),0)*CFrame.new(-center.Position)*model:GetPivot())
	model.Parent=view
	FormFx.preview(model)
	local cam=Instance.new("Camera")
	cam.FieldOfView=32
	local distance=math.max(size.Y,(size.X+.16*size.Z)/1.1)*1.96+size.Z*.37
	cam.CFrame=CFrame.lookAt(Vector3.new(0,distance*.14,-distance),Vector3.zero)
	cam.Parent=view
	view.CurrentCamera=cam
end

-- Oferendas sugeridas: fora do time primeiro, depois as de menor nível (preserva as treinadas).
local function autoFill()
	local all = creatures()
	local main = selMain and all[selMain]
	if not main then
		return
	end
	local pool = {}
	for id, rec in all do
		if id ~= selMain and not rec.Protected and alike(rec, main) and not table.find(selAux, id) then
			table.insert(pool, id)
		end
	end
	table.sort(pool, function(a, b)
		local ea, eb = isEquipped(a), isEquipped(b)
		if ea ~= eb then
			return not ea
		end
		local la, lb = all[a].Level or 1, all[b].Level or 1
		if la ~= lb then
			return la < lb
		end
		return a < b
	end)
	for _, id in pool do
		if #selAux >= 2 then
			break
		end
		table.insert(selAux, id)
	end
end

-- Remove da seleção o que sumiu do perfil (vendida, fundida, etc.).
local function sanitize()
	local all = creatures()
	if selMain and (not all[selMain] or Stars.clamp(all[selMain].Stars) >= Stars.Max) then
		selMain = nil
	end
	for i = #selAux, 1, -1 do
		local rec = all[selAux[i]]
		if not selMain or not rec or rec.Protected or not alike(rec, all[selMain]) then
			table.remove(selAux, i)
		end
	end
end

local function ready(): boolean
	return selMain ~= nil and #selAux == 2
end

local function fillSlot(slot: Slot, id: string?)
	local rec = id and creatures()[id]
	if slot.Id ~= id or (rec and not slot.View:FindFirstChildOfClass("Model")) then
		setPreview(slot.View, rec)
		if rec then Build.pop(slot.Frame,.07) end
	end
	slot.Id = id
	slot.Empty.Visible = rec == nil
	slot.Stars.Text = if rec then StarFx.rich(rec.Stars, Stars.Max) else ""
	slot.Name.Text = if rec then `{VariantFx.name(rec.Species, rec.Element)} · Nv.{rec.Level or 1}` else ""

end

local function refreshCards()
	local all = creatures()
	local main = selMain and all[selMain]
	for id, card in cards do
		local rec = all[id]
		if rec then
			local isMain = id == selMain
			local isAux = table.find(selAux, id) ~= nil
			local level = card.Frame:FindFirstChild("Level") :: TextLabel
			local size = if rec.Size and rec.Size~="Normal" then " · "..Locale.t("size."..rec.Size) else ""
			level.Text = `Nv.{rec.Level or 1}{size} · ⚔ {Format.number(Formulas.creaturePower(rec))}`
			card.Ring.Color = if isMain then Theme.Gold elseif isAux then ARCANE_SOFT else Theme.StrokeSoft
			card.Ring.Thickness = if isMain or isAux then 3 else 1
			card.Ring.Transparency = if isMain or isAux then 0 else 0.5
			local maxed = Stars.clamp(rec.Stars) >= Stars.Max
			card.Frame.Visible = if main then alike(rec,main) else not onlyReady or canFuse(rec)
			local off = maxed or (main ~= nil and not isMain and rec.Protected)
			card.Dim.Visible = off
			card.Badge.Text = if isMain then Locale.t("fuse.main")
				elseif isAux then (if isEquipped(id) then Locale.t("fuse.inTeam") else Locale.t("fuse.aux"))
				elseif rec.Protected then Locale.t("fuse.protected")
				elseif isEquipped(id) then Locale.t("fuse.inTeam")
				else ""
			card.Badge.TextColor3 = if isMain then Theme.Gold elseif isAux then ARCANE_SOFT else Theme.TextDim
			local n = copies(rec)
			card.Count.Text = if maxed then "MAX" else tostring(n).."×"
			card.Count.TextColor3 = if n >= 3 and not maxed then Theme.Good else Theme.TextDim
		end
	end
end

local function refreshTop()
	local all = creatures()
	fillSlot(slots[1], selMain)
	fillSlot(slots[2], selAux[1])
	fillSlot(slots[3], selAux[2])
	local main = selMain and all[selMain]
	if main then
		local from = Stars.clamp(main.Stars)
		preview.Text = `{StarFx.rich(from, from)}  <font color="#B9B9D7">→</font>  {StarFx.rich(from + 1, from + 1)}`
		local after = table.clone(main)
		after.Stars = from + 1
		powerLabel.Text = Locale.t("fuse.power", {
			from = Format.number(Formulas.stats(main).Pwr),
			to = Format.number(Formulas.stats(after).Pwr),
		})
	else
		preview.Text = StarFx.rich(1,1).."   +   "..StarFx.rich(1,1).."   +   "..StarFx.rich(1,1).."   →   "..StarFx.rich(2,2)
		powerLabel.Text = Locale.t("fuse.gain")
	end
	if not ready() then confirming=false end
	local team = (selAux[1] and isEquipped(selAux[1])) or (selAux[2] and isEquipped(selAux[2]))
	heading.Text = Locale.t(if main then "fuse.compatible" else "fuse.collection")
	reset.Visible = main ~= nil
	reset.Text = Locale.t("fuse.reset")
	filter.Visible = not main and anyReady
	filter.Text = Locale.t(if onlyReady then "fuse.all" else "fuse.available")
	hint.Text = if not main then Locale.t(if anyReady then "fuse.pickMain" else "fuse.none")
		elseif not ready() then Locale.t("fuse.pickAux",{n=2-#selAux})
		elseif team then Locale.t("fuse.teamLoss")
		else Locale.t("fuse.consume")
	hint.TextColor3 = if team or confirming then Theme.Gold else Theme.Text
	goButton.Text=if pending then "…" else Locale.t(if confirming then "fuse.confirm" else "fuse.go")
	goButton:SetAttribute("BaseColor", if confirming then Color3.fromRGB(206,88,38) else Color3.fromRGB(127,73,211))
	Build.setDisabled(goButton, not ready() or pending)
end

local function refresh()
	sanitize()
	refreshTop()
	refreshCards()
end

local function errorShake(gui: GuiObject)
	Audio.play("Error")
	Build.shake(gui, 6)
end

local function pick(id: string)
	local all = creatures()
	local rec = all[id]
	local card = cards[id]
	if not rec or not card or pending then
		return
	end
	confirming=false
	if id == selMain then
		selMain = nil
		table.clear(selAux)
		Audio.play("Unequip")
	elseif table.find(selAux, id) then
		table.remove(selAux, table.find(selAux, id) :: number)
		Audio.play("Unequip")
	elseif selMain and alike(rec, all[selMain]) then
		if rec.Protected then
			errorShake(card.Frame)
			return
		end
		if #selAux >= 2 then
			selAux[2] = id
		else
			table.insert(selAux, id)
		end
		Audio.play("Equip", { pitch = 1.15 })
	else
		if Stars.clamp(rec.Stars) >= Stars.Max then
			errorShake(card.Frame)
			return
		end
		selMain = id
		table.clear(selAux)
		autoFill()
		list.CanvasPosition=Vector2.zero
		Audio.play("Equip")
	end
	Build.pop(card.Frame, 0.06)
	refresh()
end

local function makeCard(id: string): Card
	local frame = Build.new("Frame", { Name = id, BackgroundTransparency = 1, Parent = list })
	Art.frame("Card", { Name = "Skin", ZIndex = 0, ImageColor3 = Color3.fromRGB(205, 190, 255), Parent = frame }, 0.16)
	local ring = Build.stroke(Theme.StrokeSoft, 1, 0.5)
	Build.new("Frame", {
		Name = "Ring",
		Size = UDim2.new(1, -6, 1, -6),
		Position = UDim2.fromOffset(3, 3),
		BackgroundTransparency = 1,
		ZIndex = 6,
		Parent = frame,
	}, { Build.corner(UDim.new(0, 12)), ring })
	local view = Build.new("ViewportFrame", {
		Name = "Preview",
		Size = UDim2.new(1, -16, 0, 64),
		Position = UDim2.fromOffset(8, 18),
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(200, 200, 210),
		LightColor = Color3.new(1, 1, 1),
		Parent = frame,
	})
	local rec = creatures()[id]
	setPreview(view, rec)
	Build.text({
		Name = "Stars",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 5),
		Size = UDim2.new(1, -40, 0, 15),
		Text = StarFx.rich(rec.Stars, Stars.Max),
		RichText = true,
		TextStrokeTransparency = 0.2,
		TextStrokeColor3 = Color3.fromRGB(14, 12, 28),
		MaxTextSize = 14,
		ZIndex = 4,
		Parent = frame,
	})
	local count = Build.text({
		Name = "Count",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 4),
		Size = UDim2.fromOffset(28, 16),
		TextXAlignment = Enum.TextXAlignment.Right,
		MaxTextSize = 13,
		ZIndex = 4,
		Parent = frame,
	})
	Build.text({
		Name = "Name",
		Position = UDim2.fromOffset(8, 82),
		Size = UDim2.new(1, -16, 0, 17),
		Text = VariantFx.name(rec.Species, rec.Element),
		TextColor3 = if rec.Element then VariantFx.color(rec.Element):Lerp(Color3.new(1, 1, 1), 0.3) else Theme.Text,
		MaxTextSize = 15,
		Parent = frame,
	})
	Build.text({
		Name = "Level",
		Position = UDim2.fromOffset(8, 98),
		Size = UDim2.new(1, -16, 0, 14),
		Text = `Nv.{rec.Level or 1}`,
		TextColor3 = Theme.TextDim,
		Font = Theme.FontBody,
		MaxTextSize = 12,
		Parent = frame,
	})
	local badge = Build.text({
		Name = "Badge",
		Position = UDim2.fromOffset(8, 112),
		Size = UDim2.new(1, -16, 0, 14),
		Text = "",
		MaxTextSize = 12,
		ZIndex = 7,
		Parent = frame,
	})
	local dim = Build.new("Frame", {
		Name = "Dim",
		Size = UDim2.new(1, -6, 1, -6),
		Position = UDim2.fromOffset(3, 3),
		BackgroundColor3 = Theme.BgDark,
		BackgroundTransparency = 0.35,
		ZIndex = 5,
		Visible = false,
		Parent = frame,
	}, { Build.corner(UDim.new(0, 12)) })
	local hit = Build.new("TextButton", {
		Name = "Hit",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 8,
		Parent = frame,
	})
	hit.MouseEnter:Connect(function()
		Audio.play("UiHover", { volume = 0.4 })
		TweenService:Create(Build.scaleOf(frame), Theme.Ease.Quick, { Scale = 1.04 }):Play()
	end)
	hit.MouseLeave:Connect(function()
		TweenService:Create(Build.scaleOf(frame), Theme.Ease.Quick, { Scale = 1 }):Play()
	end)
	hit.Activated:Connect(function()
		pick(id)
	end)
	return { Frame = frame, Ring = ring, Dim = dim, Badge = badge, Count = count }
end

-- Lista: grupos com 3+ (dá para fundir) primeiro; dentro, espécie, estrelas e nível.
local function rebuildList()
	local all = creatures()
	for id, card in cards do
		if not all[id] then
			card.Frame:Destroy()
			cards[id] = nil
		end
	end
	table.clear(usable)
	local ids = {}
	for id,rec in all do
		local k=group(rec)
		if not rec.Protected then usable[k]=(usable[k] or 0)+1 end
		table.insert(ids, id)
		if not cards[id] then
			cards[id] = makeCard(id)
		end
	end
	local fusable: { [string]: boolean } = {}
	for _, id in ids do
		local rec = all[id]
		fusable[id] = canFuse(rec)
	end
	table.sort(ids, function(a, b)
		local ra, rb = all[a], all[b]
		if fusable[a] ~= fusable[b] then
			return fusable[a]
		end
		if ra.Species ~= rb.Species then
			return ra.Species < rb.Species
		end
		local sa, sb = Stars.clamp(ra.Stars), Stars.clamp(rb.Stars)
		if sa ~= sb then
			return sa > sb
		end
		local la, lb = ra.Level or 1, rb.Level or 1
		if la ~= lb then
			return la > lb
		end
		return a < b
	end)
	local anyFusable = false
	for i, id in ids do
		cards[id].Frame.LayoutOrder = i
		anyFusable = anyFusable or fusable[id]
	end
	anyReady=anyFusable
	if not anyReady then onlyReady=false end
end

local function makeSlot(parent: Instance, labelKey: string, size: Vector2, x: number, accent: Color3): Slot
	local frame = Build.new("Frame", {
		Size = UDim2.fromOffset(size.X, size.Y),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, x, 0.5, 0),
		BackgroundTransparency = 1,
		Parent = parent,
	})
	Art.frame("Card", { Name = "Skin", ZIndex = 0, ImageColor3 = accent:Lerp(Color3.new(1, 1, 1), 0.35), Parent = frame }, 0.16)
	Build.new("Frame",{Name="Edge",BackgroundTransparency=1,Position=UDim2.fromOffset(3,3),Size=UDim2.new(1,-6,1,-6),Parent=frame},
		{Build.stroke(accent,2),Build.corner(UDim.new(0,14))})
	local view = Build.new("ViewportFrame", {
		Name = "Preview",
		Size = UDim2.new(1, -20, 1, -64),
		Position = UDim2.fromOffset(10, 26),
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(200, 200, 215),
		LightColor = Color3.new(1, 1, 1),
		Parent = frame,
	})
	local label = Build.text({
		Name = "Label",
		Position = UDim2.fromOffset(10, 6),
		Size = UDim2.new(1, -20, 0, 18),
		Text = Locale.t(labelKey),
		TextColor3 = accent,
		MaxTextSize = 16,
		Parent = frame,
	})
	label:SetAttribute("LocKey", labelKey)
	local empty = Build.text({
		Name = "Empty",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.48),
		Size = UDim2.fromOffset(50, 50),
		Text = "+",
		TextColor3 = accent,
		TextTransparency = 0.45,
		MaxTextSize = 48,
		Parent = frame,
	})
	local starsLabel = Build.text({
		Name = "Stars",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -22),
		Size = UDim2.new(1, -20, 0, 17),
		Text = "",
		RichText = true,
		TextStrokeTransparency = 0.2,
		TextStrokeColor3 = Color3.fromRGB(14, 12, 28),
		MaxTextSize = 16,
		Parent = frame,
	})
	local name = Build.text({
		Name = "CreatureName",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -6),
		Size = UDim2.new(1, -20, 0, 16),
		Text = "",
		MaxTextSize = 14,
		Parent = frame,
	})
	return { Frame = frame, View = view, Stars = starsLabel, Name = name, Empty = empty, Id = nil }
end

local function buildPanel()
	panel=PanelLib.new("FusionPanel","fuse.title",Vector2.new(854,752))
	local body=panel.Body
	local holder=Build.new("Frame",{Name="Fit",AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),
		BackgroundTransparency=1,Parent=panel.Gui})
	local fit=Build.new("UIScale",{Parent=holder})
	panel.Root.Parent=holder
	panel.Root.Size=UDim2.fromScale(1,1)
	panel.Root.Position=UDim2.fromScale(.5,.5)
	local inventory=Build.new("Frame",{Name="Inventory",BackgroundTransparency=1,Parent=body})
	heading=Build.text({Name="Heading",Size=UDim2.new(1,-152,0,38),Text="",MaxTextSize=21,
		TextColor3=Theme.Gold,TextXAlignment=Enum.TextXAlignment.Left,Parent=inventory})
	local function option(name:string,callback:()->())
		return Build.button({Name=name,Text="",Color=Theme.Info,Position=UDim2.new(1,-2,0,1),
			AnchorPoint=Vector2.new(1,0),Size=UDim2.fromOffset(142,35),TextSize=16,Parent=inventory},callback)
	end
	filter=option("Filter",function()
		onlyReady=not onlyReady
		list.CanvasPosition=Vector2.zero
		refresh()
	end)
	reset=option("Reset",function()
		if pending then return end
		selMain=nil
		table.clear(selAux)
		list.CanvasPosition=Vector2.zero
		refresh()
	end)
	list=Build.new("ScrollingFrame",{Name="List",Position=UDim2.fromOffset(0,45),Size=UDim2.new(1,0,1,-45),
		BackgroundTransparency=1,BorderSizePixel=0,ScrollBarThickness=4,ScrollBarImageColor3=ARCANE_SOFT,
		AutomaticCanvasSize=Enum.AutomaticSize.Y,CanvasSize=UDim2.new(),Parent=inventory})
	Build.new("UIGridLayout",{CellSize=UDim2.fromOffset(108,132),CellPadding=UDim2.fromOffset(8,8),
		HorizontalAlignment=Enum.HorizontalAlignment.Center,SortOrder=Enum.SortOrder.LayoutOrder,Parent=list})
	Build.new("UIPadding",{PaddingTop=UDim.new(0,3),PaddingBottom=UDim.new(0,6),PaddingRight=UDim.new(0,5),Parent=list})

	local stage=Build.new("Frame",{Name="Ritual",BackgroundColor3=Color3.new(1,1,1),Parent=body},{
		Build.corner(UDim.new(0,18)),Build.stroke(Color3.fromRGB(105,83,164),2),
		Build.gradient(Color3.fromRGB(55,42,101),Color3.fromRGB(19,17,44))})
	local subtitle=Build.text({Name="Guide",Position=UDim2.fromOffset(10,7),Size=UDim2.new(1,-20,0,26),
		Text=Locale.t("fuse.subtitle"),TextColor3=ARCANE_SOFT,MaxTextSize=16,Parent=stage})
	local top=Build.new("Frame",{Name="Altar",Position=UDim2.fromOffset(0,33),Size=UDim2.new(1,0,1,-221),
		BackgroundTransparency=1,Parent=stage})
	slots[1]=makeSlot(top,"fuse.main",Vector2.new(146,186),0,Theme.Gold)
	slots[2]=makeSlot(top,"fuse.aux",Vector2.new(112,146),-146,ARCANE_SOFT)
	slots[3]=makeSlot(top,"fuse.aux",Vector2.new(112,146),146,ARCANE_SOFT)
	for i,slot in slots do
		local hit=Build.new("TextButton",{Name="Change",Size=UDim2.fromScale(1,1),BackgroundTransparency=1,
			Text="",ZIndex=8,Parent=slot.Frame})
		hit.Activated:Connect(function()
			if pending then return end
			if slot.Id then pick(slot.Id)
			elseif selMain then
				confirming=false
				autoFill()
				refresh()
			end
		end)
	end
	local result=Build.new("Frame",{Name="Result",Position=UDim2.new(0,14,1,-180),Size=UDim2.new(1,-28,0,60),
		BackgroundColor3=Color3.fromRGB(17,16,42),Parent=stage},{Build.corner(UDim.new(0,12))})
	preview=Build.text({Name="Stars",Size=UDim2.new(1,-12,0,30),Position=UDim2.fromOffset(6,2),Text="",RichText=true,
		MaxTextSize=24,TextStrokeTransparency=.3,Parent=result})
	powerLabel=Build.text({Name="Power",Size=UDim2.new(1,-12,0,23),Position=UDim2.fromOffset(6,31),Text="",
		TextColor3=Theme.Good,MaxTextSize=18,Parent=result})
	hint=Build.text({Name="Hint",Position=UDim2.new(0,14,1,-116),Size=UDim2.new(1,-28,0,44),
		Text="",TextWrapped=true,MaxTextSize=16,Parent=stage})
	goButton=Build.button({Name="Go",Text=Locale.t("fuse.go"),Color=ARCANE,
		AnchorPoint=Vector2.new(.5,1),Position=UDim2.new(.5,0,1,-14),Size=UDim2.new(1,-44,0,52),TextSize=23,Parent=stage},function()
		if not ready() or pending then return end
		if not confirming then
			confirming=true
			refreshTop()
			Build.pop(goButton,.07)
			return
		end
		confirming=false
		pending=true
		refreshTop()
		Commands.fuse(selMain :: string,selAux[1],selAux[2])
		task.delay(2.5,function()
			if pending then pending=false refreshTop() end
		end)
	end)
	local function arrange()
		local size=panel.Gui.AbsoluteSize
		local portrait=size.X<size.Y*1.08
		local short=not portrait and size.Y<490
		local w,h=if portrait then 410 else 854,if portrait then 752 elseif short then 450 else 548
		holder.Size=UDim2.fromOffset(w,h)
		fit.Scale=math.min(1,size.X*.97/w,size.Y*.96/h)
		inventory.Size=if portrait then UDim2.new(1,0,1,-364) else UDim2.new(0,360,1,0)
		inventory.Position=UDim2.fromOffset(0,if portrait then 364 else 0)
		stage.Size=if portrait then UDim2.new(1,0,0,352) else UDim2.new(1,-380,1,0)
		stage.Position=UDim2.fromOffset(if portrait then 0 else 380,0)
		slots[1].Frame.Size=if portrait or short then UDim2.fromOffset(128,132) else UDim2.fromOffset(146,190)
		for i=2,3 do
			slots[i].Frame.Size=if portrait or short then UDim2.fromOffset(102,116) else UDim2.fromOffset(114,150)
			slots[i].Frame.Position=UDim2.new(.5,(if i==2 then -1 else 1)*(if portrait then 121 else 146),.5,0)
		end
	end
	panel.Gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(arrange)
	panel.Opened:Connect(function()
		arrange()
		confirming=false
		onlyReady=false
		selMain=nil
		table.clear(selAux)
		list.CanvasPosition=Vector2.zero
		rebuildList()
		refresh()
	end)
	Locale.Changed:Connect(function()
		subtitle.Text=Locale.t("fuse.subtitle")
		for _,slot in slots do
			local label=slot.Frame:FindFirstChild("Label") :: TextLabel
			label.Text=Locale.t(label:GetAttribute("LocKey") :: string)
		end
		for id,card in cards do card.Frame:Destroy() cards[id]=nil end
		if panel.IsOpen then rebuildList() refresh() end
	end)
end

-- Mundo ------------------------------------------------------------------------------------------
local function makePrompt(part: BasePart)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "FusionPrompt"
	prompt.ActionText = Locale.t("fuse.prompt")
	prompt.ObjectText = Locale.t("fuse.title")
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 11
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt:SetAttribute("Kind", "Fusion")
	prompt:SetAttribute("LocKey", "fuse.prompt")
	prompt:SetAttribute("LocObjectKey", "fuse.title")
	prompt.Triggered:Connect(function()
		if ritualMine or localPlayer:GetAttribute("BattleTarget") ~= nil then
			return
		end
		Audio.play("UiClick")
		panel:open()
	end)
	prompt.Parent = part
end

local function bindSanctum(s: Instance)
	sanctum = s
	local a = s:WaitForChild("Altar", 20)
	if a and a:IsA("BasePart") then
		altar = a
		makePrompt(a)
	end
	for _, name in { "PedestalA", "PedestalB" } do
		local p = s:WaitForChild(name, 20)
		if p and p:IsA("BasePart") then
			table.insert(pedestals, p)
		end
	end
	local folder = s:WaitForChild("Crystals", 20)
	if folder then
		for i, m in folder:GetChildren() do
			if m:IsA("Model") then
				table.insert(crystals, { Model = m, Base = m:GetPivot(), Phase = i * 1.7 })
			end
		end
	end
end

-- Cristais flutuam e giram devagar (o ritual acelera); só perto do santuário.
local function animateCrystals(dt: number)
	if #crystals == 0 or not altar then
		return
	end
	local camera = workspace.CurrentCamera
	if (camera.CFrame.Position - altar.Position).Magnitude > 220 then
		return
	end
	local t = os.clock()
	for _, c in crystals do
		local spin = t * (0.5 + crystalBoost * 4) + c.Phase
		local bob = math.sin(t * 1.4 + c.Phase) * 0.35 + crystalBoost * 0.6
		c.Model:PivotTo(c.Base * CFrame.new(0, bob, 0) * CFrame.Angles(0, spin, 0))
	end
end

-- Ritual -----------------------------------------------------------------------------------------
local function ritualModel(species: string, element: string?, size: string, stars: number?, maxSize: number, stage: number?): Model
	local m = CreatureVisual.model(species, stage)
	CreatureVisual.applyVariants(m, species, element, size, true)
	m.Name = "FusionRitual"
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored, d.CanCollide, d.CanQuery, d.CanTouch = true, false, false, false
		elseif d:IsA("Script") or d:IsA("LocalScript") or d:IsA("ProximityPrompt") or d:IsA("BillboardGui") then
			d:Destroy()
		end
	end
	local extents = m:GetExtentsSize()
	local biggest = math.max(extents.X, extents.Y, extents.Z)
	if biggest > maxSize then
		m:ScaleTo(m:GetScale() * maxSize / biggest)
	end
	if stars and stars > 1 then
		StarFx.apply(m, stars)
	end
	return m
end

-- Onde a pivô fica para o pé do modelo tocar `surfaceY`.
local function footOffset(m: Model): number
	local pivot = m:GetPivot()
	local cf, size = m:GetBoundingBox()
	return pivot.Y - (cf.Y - size.Y / 2)
end

local function beamPart(color: Color3): BasePart
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Transparency = 0.25
	p.Size = Vector3.new(0.1, 0.1, 0.1)
	p.Parent = Juice.folder()
	return p
end

type Cinema = { Gui: ScreenGui, Top: Frame, Bottom: Frame, Caption: TextLabel, Banner: Frame, Title: TextLabel, StarsLabel: TextLabel, Result: TextLabel }

local function buildCinema(): Cinema
	local gui = Build.new("ScreenGui", {
		Name = "FusionCinema",
		IgnoreGuiInset = true,
		ResetOnSpawn = false,
		DisplayOrder = 40,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = localPlayer:WaitForChild("PlayerGui"),
	})
	local top = Build.new("Frame", { Size = UDim2.new(1, 0, 0.11, 0), Position = UDim2.fromScale(0, -0.11), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, Parent = gui })
	local bottom = Build.new("Frame", { Size = UDim2.new(1, 0, 0.11, 0), Position = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, Parent = gui })
	local caption = Build.text({
		Size = UDim2.new(0.8, 0, 0.45, 0),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Text = "",
		TextColor3 = ARCANE_SOFT,
		TextTransparency = 1,
		MaxTextSize = 26,
		Parent = bottom,
	})
	local banner = Build.new("Frame", {
		Name = "Banner",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.25),
		Size = UDim2.fromOffset(520, 150),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = gui,
	})
	local title = Build.text({
		Size = UDim2.new(1, 0, 0, 64),
		Text = Locale.t("fuse.ascend"),
		TextColor3 = Theme.Gold,
		TextStrokeColor3 = Color3.fromRGB(60, 30, 110),
		TextStrokeTransparency = 0,
		MaxTextSize = 60,
		Parent = banner,
	})
	local starsLabel = Build.text({
		Position = UDim2.fromOffset(0, 64),
		Size = UDim2.new(1, 0, 0, 46),
		RichText = true,
		Text = "",
		TextStrokeColor3 = Color3.fromRGB(14, 12, 28),
		TextStrokeTransparency = 0,
		MaxTextSize = 44,
		Parent = banner,
	})
	local result = Build.text({
		Position = UDim2.fromOffset(0, 112),
		Size = UDim2.new(1, 0, 0, 30),
		RichText = true,
		Text = "",
		MaxTextSize = 22,
		Parent = banner,
	})
	return { Gui = gui, Top = top, Bottom = bottom, Caption = caption, Banner = banner, Title = title, StarsLabel = starsLabel, Result = result }
end

-- Esconde HUD/CoreGui, para o boneco e abaixa a música; devolve a função que desfaz.
local function enterCinema(): () -> ()
	local hidden: { ScreenGui } = {}
	for _, screen in localPlayer:WaitForChild("PlayerGui"):GetChildren() do
		if screen:IsA("ScreenGui") and screen.Enabled and screen.Name ~= "FusionCinema" and screen.Name ~= "JuiceOverlay" then
			screen.Enabled = false
			table.insert(hidden, screen)
		end
	end
	local core: { [Enum.CoreGuiType]: boolean } = {}
	for _, kind in Enum.CoreGuiType:GetEnumItems() do
		if kind ~= Enum.CoreGuiType.All then
			core[kind] = StarterGui:GetCoreGuiEnabled(kind)
		end
	end
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, false)
	end)
	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if humanoid then
		humanoid:Move(Vector3.zero)
	end
	if root then
		root.AssemblyLinearVelocity = Vector3.zero
		root.Anchored = true
	end
	MusicController.duck(true)
	localPlayer:SetAttribute("Cinema", true)
	return function()
		localPlayer:SetAttribute("Cinema", nil)
		for _, screen in hidden do
			screen.Enabled = true
		end
		for kind, on in core do
			pcall(function()
				StarterGui:SetCoreGuiEnabled(kind, on)
			end)
		end
		if root and root.Parent then
			root.Anchored = false
		end
		MusicController.duck(false)
	end
end

local function easeOut(x: number): number
	x = math.clamp(x, 0, 1)
	return 1 - (1 - x) ^ 3
end

local function easeBack(x: number): number
	x = math.clamp(x, 0, 1)
	local c = 1.7
	return 1 + (c + 1) * (x - 1) ^ 3 + c * (x - 1) ^ 2
end

local function playRitual(payload: any, mine: boolean)
	if mine then
		ritualMine = true
		-- Fecha o painel e espera a animação: ao sumir ele religa a HUD (Main.showGameplay).
		if panel.IsOpen then
			panel:close()
			task.wait(0.25)
		end
	end
	local center = altar
	if not center or #pedestals < 2 then
		if mine then
			ritualMine = false
		end
		return
	end
	local trove = Trove.new()
	local altarTop = center.Position + Vector3.new(0, center.Size.X / 2, 0)
	local newColor = Stars.color(payload.Stars)
	local camera = workspace.CurrentCamera

	-- Quem assiste: as três criaturas de frente para o portal (ou para a câmera).
	local front = Vector3.new(52,0,-64).Unit
	local faceTo = if mine then altarTop+front else Vector3.new(camera.CFrame.Position.X, altarTop.Y, camera.CFrame.Position.Z)
	local main = ritualModel(payload.Species, payload.Element, payload.Size, payload.From, 6, payload.Stage)
	local mainFoot = footOffset(main)
	local mainBase = CFrame.lookAt(altarTop, faceTo) * CFrame.new(0, mainFoot, 0)
	main:PivotTo(mainBase)
	main.Parent = Juice.folder()
	trove:add(main)
	local mainScale = main:GetScale()
	main:ScaleTo(mainScale * 0.01)

	type Aux = { Model: Model, Base: CFrame, Scale: number, Beam: BasePart, Color: Color3 }
	local aux: { Aux } = {}
	for i, rec in payload.Consumed or {} do
		local ped = pedestals[i]
		if not ped then
			break
		end
		local top = ped.Position + Vector3.new(0, ped.Size.X / 2, 0)
		local m = ritualModel(payload.Species, rec.Element, rec.Size, payload.From, 4.2, rec.Stage)
		local base = CFrame.lookAt(top, Vector3.new(altarTop.X, top.Y, altarTop.Z)) * CFrame.new(0, footOffset(m), 0)
		m:PivotTo(base)
		m.Parent = Juice.folder()
		trove:add(m)
		local s = m:GetScale()
		m:ScaleTo(s * 0.01)
		local color = if rec.Element then VariantFx.color(rec.Element) else ARCANE
		local beam = beamPart(color)
		trove:add(beam)
		table.insert(aux, { Model = m, Base = base, Scale = s, Beam = beam, Color = color })
	end

	-- Brilho da cena: canais e auréolas acendem (local), luz no altar.
	local glows: { [BasePart]: number } = {}
	if sanctum then
		for _, d in sanctum:GetDescendants() do
			if d:IsA("BasePart") and d.Material == Enum.Material.Neon then
				glows[d] = d.Transparency
			end
		end
	end
	trove:add(function()
		for part, t in glows do
			if part.Parent then
				TweenService:Create(part, TweenInfo.new(0.8), { Transparency = t }):Play()
			end
		end
	end)
	local light = Instance.new("PointLight")
	light.Color = ARCANE
	light.Range = 22
	light.Brightness = 0
	light.Shadows = false
	light.Parent = center
	trove:add(light)

	local restore: (() -> ())? = nil
	local cinema: Cinema? = nil
	local grade: ColorCorrectionEffect? = nil
	local startCam = camera.CFrame
	local hiddenParts: { [Instance]: boolean } = {}
	if mine then
		restore = enterCinema()
		cinema = buildCinema()
		local c = cinema :: Cinema
		trove:add(c.Gui)
		TweenService:Create(c.Top, TweenInfo.new(0.6, Enum.EasingStyle.Quint), { Position = UDim2.fromScale(0, 0) }):Play()
		TweenService:Create(c.Bottom, TweenInfo.new(0.6, Enum.EasingStyle.Quint), { Position = UDim2.fromScale(0, 0.89) }):Play()
		c.Caption.Text = Locale.t("fuse.channel")
		TweenService:Create(c.Caption, TweenInfo.new(0.6), { TextTransparency = 0 }):Play()
		local g = Instance.new("ColorCorrectionEffect")
		g.Name = "FusionGrade"
		g.Parent = Lighting
		trove:add(g)
		grade = g
		TweenService:Create(g, TweenInfo.new(1.2), { Brightness = -0.06, Contrast = 0.12, Saturation = 0.1, TintColor = Color3.fromRGB(235, 222, 255) }):Play()
		camera.CameraType = Enum.CameraType.Scriptable
		trove:add(function()
			for d in hiddenParts do
				if d.Parent then
					(d :: any).LocalTransparencyModifier = 0
				end
			end
		end)
	end

	Audio.playAt("EggShimmer", altarTop, { volume = 0.9 })
	Audio.playAt("Sparkle", altarTop, { pitch = 0.8 })

	-- Câmera orbita o altar saindo do lado do jogador.
	local angle0 = math.atan2(front.Z,front.X)-.24
	local FUSE_AT = 3.6
	local END_AT = 7.2
	local t0 = os.clock()
	local fused = false
	local sparkleAt = 0
	local done = false

	local function hideLocally(root: Instance?)
		if not root then
			return
		end
		for _, d in root:GetDescendants() do
			if d:IsA("BasePart") or d:IsA("Decal") then
				hiddenParts[d] = true
				d.LocalTransparencyModifier = 1
			end
		end
	end

	local function fuseMoment()
		fused = true
		local at = altarTop + Vector3.new(0, 2, 0)
		Juice.burst(at, newColor, 46, "star", 1.5)
		Juice.burst(at, ARCANE, 30, "energy", 1.3)
		Juice.pillar(altarTop, newColor)
		Audio.playAt("RareReveal", at, { volume = 1 })
		if mine then
			Juice.flash(Color3.fromRGB(230, 210, 255), 0.85)
			Juice.shake(0.55)
			Juice.fovPunch(-8, 0.5)
			Audio.play("Fanfare")
		end
		StarFx.apply(main, payload.Stars)
		if mine and cinema then
			local c = cinema
			c.Caption.Text = ""
			c.Banner.Visible = true
			c.Title.Text = Locale.t("fuse.ascend")
			c.StarsLabel.Text = StarFx.rich(payload.From, payload.Stars)
			local name = VariantFx.name(payload.Species, payload.Element)
			c.Result.Text = Locale.t("fuse.result", { name = name, stars = StarFx.rich(payload.Stars, payload.Stars) })
			c.Result.TextTransparency = 1
			local fit=math.min(1,c.Gui.AbsoluteSize.X/560,c.Gui.AbsoluteSize.Y/625)
			Build.scaleOf(c.Banner).Scale = .4*fit
			TweenService:Create(Build.scaleOf(c.Banner), Theme.Ease.Elastic, { Scale = fit }):Play()
			-- A estrela nova acende um instante depois, com brilho próprio.
			task.delay(0.45, function()
				if c.Gui.Parent then
					c.StarsLabel.Text = StarFx.rich(payload.Stars, payload.Stars)
					Build.pop(c.StarsLabel, 0.35)
					Audio.play("LevelUp", { pitch = 1.1 })
					TweenService:Create(c.Result, TweenInfo.new(0.4), { TextTransparency = 0 }):Play()
				end
			end)
		end
	end

	local function finish()
		if done then
			return
		end
		done = true

		if mine then
			camera.CameraType = Enum.CameraType.Custom
			if restore then
				restore()
			end
			ritualMine = false
			crystalBoost = 0
		end
		Juice.burst(altarTop + Vector3.new(0, 2, 0), newColor, 18, "specs", 1)
		trove:clean()
	end

	local step = if mine then "FusionRitual" else `FusionRitual{payload.UserId}{t0}`
	RunService:BindToRenderStep(step, Enum.RenderPriority.Camera.Value + 1, function()
		local t = os.clock() - t0
		if mine then
			hideLocally(localPlayer.Character)
			for _, follower in CollectionService:GetTagged("FollowerCreature") do
				if follower:GetAttribute("OwnerUserId") == localPlayer.UserId then
					hideLocally(follower)
				end
			end
		end
		-- Aparecer (pop) das três.
		local appear = easeBack(t / 0.5)
		main:ScaleTo(mainScale * math.max(0.01, if fused then 1 + math.max(0, 0.3 - (t - FUSE_AT)) * 0.9 else appear))
		local hover = math.clamp((t - 0.8) / 1.2, 0, 1)
		local rise = easeOut(hover) * 1.4 + math.sin(t * 2.2) * 0.15 * hover
		main:PivotTo(mainBase * CFrame.new(0, rise, 0) * CFrame.Angles(0, easeOut(math.clamp((t-1)/3.4,0,1))*math.pi*2, 0))
		for i, a in aux do
			local into = math.clamp((t - 2.7) / (FUSE_AT - 2.7), 0, 1)
			if t < FUSE_AT then
				local lift = easeOut(math.clamp((t - 0.6) / 1.4, 0, 1)) * 2.6 + math.sin(t * 2.4 + i) * 0.18
				local base = a.Base * CFrame.new(0, lift, 0) * CFrame.Angles(0, t * (1 + into * 10), 0)
				local target = CFrame.new(altarTop + Vector3.new(0, 2.2, 0)) * base.Rotation
				local cf = base:Lerp(target, easeOut(into) ^ 2)
				a.Model:PivotTo(cf)
				a.Model:ScaleTo(a.Scale * math.max(0.01, math.min(appear, 1 - into * 0.97)))
				-- Raio da oferenda até a principal: nasce aos 1s, engrossa e pulsa.
				local from = cf.Position + Vector3.new(0, 1, 0)
				local to = altarTop + Vector3.new(0, 2 + rise, 0)
				local len = (to - from).Magnitude
				local grow = math.clamp((t - 1) / 0.6, 0, 1)
				local w = (0.18 + grow * 0.35) * (1 + math.sin(t * 18 + i) * 0.25)
				if grow > 0 and len > 0.2 then
					a.Beam.Size = Vector3.new(w, w, len * grow)
					a.Beam.CFrame = CFrame.lookAt(from, to) * CFrame.new(0, 0, -len * grow / 2)
					a.Beam.Transparency = 0.15
				else
					a.Beam.Transparency = 1
				end
			elseif a.Model.Parent then
				a.Model.Parent = nil
				a.Beam.Transparency = 1
			end
		end
		-- Faíscas subindo pelos raios.
		if not fused and t > 1.1 and os.clock() > sparkleAt then
			sparkleAt = os.clock() + 0.22
			for _, a in aux do
				local p = a.Beam.Position
				Juice.burst(p, a.Color, 4, "specs", 0.6)
			end
			if math.random() < 0.5 then
				Audio.playAt("Sparkle", altarTop, { volume = 0.35, pitch = 0.9 + t * 0.12 })
			end
		end
		-- Canais e auréolas: acendem até a fusão, depois voltam.
		local charge = math.clamp(t / FUSE_AT, 0, 1)
		for part, base in glows do
			part.Transparency = base * (1 - charge * 0.9) + math.sin(t * 10) * 0.03 * charge
		end
		light.Brightness = if fused then math.max(0, 6 - (t - FUSE_AT) * 2) else charge * 4
		if mine then
			crystalBoost = if fused then math.max(0, 1 - (t - FUSE_AT) * 0.4) else charge
		end
		if not fused and t >= FUSE_AT then
			fuseMoment()
		end
		-- Câmera em órbita, aproximando até a fusão e abrindo depois.
		if mine then
			local ang = angle0 + t * 0.067
			local radius = 21 - easeOut(charge) * 8 + (if fused then easeOut((t - FUSE_AT) / 1.2) * 2 else 0)
			local ratio=camera.ViewportSize.X/math.max(1,camera.ViewportSize.Y)
			radius=math.max(radius,(if fused then 7 else 19)/math.max(.4,ratio))
			local height = 7.5 - easeOut(charge) * 2.5
			local focus = altarTop + Vector3.new(0, 2.4, 0)
			local goal = CFrame.lookAt(focus + Vector3.new(math.cos(ang) * radius, height, math.sin(ang) * radius), focus)
			local blendIn = easeOut(t / 0.9)
			local blendOut = if t > END_AT - 0.6 then easeOut((t - (END_AT - 0.6)) / 0.6) else 0
			local cf = startCam:Lerp(goal, blendIn)
			if blendOut > 0 then
				cf = cf:Lerp(startCam, blendOut)
				if cinema and blendOut > 0.05 and cinema.Banner.Visible then
					local c = cinema
					TweenService:Create(c.Top, TweenInfo.new(0.5, Enum.EasingStyle.Quint), { Position = UDim2.fromScale(0, -0.11) }):Play()
					TweenService:Create(c.Bottom, TweenInfo.new(0.5, Enum.EasingStyle.Quint), { Position = UDim2.fromScale(0, 1) }):Play()
					TweenService:Create(Build.scaleOf(c.Banner), Theme.Ease.In, { Scale = 0.6 }):Play()
					c.Banner.Visible = false
					if grade then
						TweenService:Create(grade, TweenInfo.new(0.5), { Brightness = 0, Contrast = 0, Saturation = 0, TintColor = Color3.new(1, 1, 1) }):Play()
					end
				end
			end
			camera.CFrame = cf
		end
		if t >= END_AT then
			finish()
		end
	end)
	trove:add(function()
		RunService:UnbindFromRenderStep(step)
	end)
	-- Segurança: se algo travar, a cena fecha sozinha.
	task.delay(END_AT + 3, finish)
end

-- Ciclo -----------------------------------------------------------------------------------------
function FusionController.Init()
	buildPanel()
end

function FusionController.Start()
	task.spawn(function()
		local world = workspace:WaitForChild("World", 60)
		local hub = world and world:WaitForChild("Hub", 60)
		local s = hub and hub:WaitForChild("FusionSanctum", 60)
		if s then
			bindSanctum(s)
		end
	end)
	RunService.PreRender:Connect(animateCrystals)
	StateController.Changed:Connect(function()
		if panel.IsOpen then
			rebuildList()
			refresh()
		end
	end)
	Net.event("Notify").OnClientEvent:Connect(function(key: string)
		if pending and type(key) == "string" and string.sub(key, 1, 9) == "fuse.err." then
			pending = false
			refreshTop()
		end
	end)
	Net.event("Fx").OnClientEvent:Connect(function(name: string, payload)
		if name ~= "Fusion" or type(payload) ~= "table" then
			return
		end
		local mine = payload.UserId == localPlayer.UserId
		if mine then
			pending = false
			selMain = nil
			table.clear(selAux)
		end
		local camera = workspace.CurrentCamera
		if not mine and altar and (camera.CFrame.Position - altar.Position).Magnitude > 160 then
			return
		end
		if mine and ritualMine then
			mine = false -- já tem uma cena rolando: esta só no mundo
		end
		playRitual(payload, mine)
	end)
end

return FusionController
