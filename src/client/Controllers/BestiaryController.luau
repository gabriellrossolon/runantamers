--!strict
-- O registro vem do servidor. Experimentar comida pode criar uma entrada sem coleta.
local player = game.Players.LocalPlayer
local Shared = game.ReplicatedStorage.Shared
local Config = require(Shared.Config)
local CreatureVisual = require(script.Parent.Parent.Lib.CreatureVisual)
local FormFx = require(script.Parent.Parent.Lib.FormFx)
local Locale = require(Shared.Locale)
local UI = script.Parent.Parent.UI
local Build = require(UI.Build)
local Art = require(UI.Art)
local Theme = require(UI.Theme)
local Badge = require(UI.ElementBadge)
local Panel = require(UI.Panel)
local Hud = require(script.Parent.HudController)
local State = require(script.Parent.StateController)
local Audio = require(script.Parent.Parent.Lib.Audio)

local Bestiary = {}
-- Só espécies com modelo pronto (ReplicatedStorage.Assets.Creatures/RiggedCreatures): as que ainda
-- não têm modelo ficam fora do Bestiário até o modelo chegar (pedido do dono, 20/12/2026).
local species = {}
do
	local assets = game.ReplicatedStorage:WaitForChild("Assets", 10)
	local folders = if assets then { assets:FindFirstChild("RiggedCreatures"), assets:FindFirstChild("Creatures") } else {}
	for _, sp in Config.Species.List do
		for _, folder in folders do
			local m = folder and folder:FindFirstChild(sp.Id)
			if m and m:IsA("Model") and m.PrimaryPart then
				table.insert(species, sp)
				break
			end
		end
	end
end
local t = Locale.t
local panel: Panel.Panel
local grid: ScrollingFrame
local detail: ScrollingFrame
local selected = 0
local cards: { TextButton } = {}
local lastSnapshot = ""

local function entry(index: number): any
	local data = State.data
	local record = data and data.Bestiary and data.Bestiary[species[index].Id]
	return if record and (record.Count or 0) > 0 then record else nil
end

local function label(parent: Instance, value: string, x: number, y: number, width: number,
	height: number, size: number, color: Color3, left: boolean?): TextLabel
	return Build.text({
		Text = value, Position = UDim2.new(x,0,0,y), Size = UDim2.new(width,0,0,height),
		TextColor3 = color, MaxTextSize = size, TextWrapped = true,
		TextXAlignment = if left then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center,
		Parent = parent,
	})
end

local function collected(record: any): (string,string)
	local elements, sizes = {}, {}
	for key, found in record.Variants or {} do
		local el, size = string.match(key, "^([^|]+)|([^|]+)$")
		if found and el and size then
			elements[el] = true
			sizes[size] = true
		end
	end
	local forms, measures = {}, {}
	for id in elements do
		if Config.Elements.ById[id] then table.insert(forms, t("el." .. id)) end
	end
	table.sort(forms)
	for _, size in Config.Variants.Sizes do
		if sizes[size.Id] then table.insert(measures, t("size." .. size.Id)) end
	end
	return table.concat(forms, " · "), table.concat(measures, " · ")
end

-- Formas da espécie: Normal, cada variante elemental (Config.Variants) e os estágios de evolução.
-- Estágio sem modelo enviado ainda aparece (preparado), mas trancado e fora da contagem.
type Form = { Key: string, Stage: number, Variant: string?, Name: string, Found: boolean, Ready: boolean }

local function formsOf(sp: any, record: any): ({ Form }, number, number)
	local seen = {}
	for key, found in (record and record.Variants) or {} do
		local el = string.match(key, "^([^|]+)|")
		if found and el then seen[el] = true end
	end
	local list: { Form } = {
		{ Key = "Base", Stage = 1, Name = t("dex.form.base"), Found = seen[sp.Element] == true, Ready = true },
	}
	for _, v in Config.Variants.Elemental[sp.Id] or {} do
		table.insert(list, { Key = v.Element, Stage = 1, Variant = v.Element, Name = t("el." .. v.Element),
			Found = seen[v.Element] == true, Ready = true })
	end
	if sp.Id ~= "Runebark" then
		local stages = record and record.Stages or {}
		for s = 2, #Config.Evolution.Stages do
			local id = Config.Evolution.Stages[s].Id
			table.insert(list, { Key = id, Stage = s, Name = t("evo.stage." .. id),
				Found = stages[id] == true, Ready = Config.Evolution.hasModel(sp.Id, s) })
		end
	end
	local found, total = 0, 0
	for _, f in list do
		if f.Ready then
			total += 1
			if f.Found then found += 1 end
		end
	end
	return list, found, total
end

-- A silhueta usa a própria malha. O filtro preto também cobre texturas e materiais.
local function preview(parent: GuiObject, id: string, hidden: boolean, thumbnail: boolean, stage: number?, variant: string?)
	local view = Build.new("ViewportFrame", {
		Name="Model", Position=if thumbnail then UDim2.fromOffset(0,12) else UDim2.fromScale(.01,.025),
		Size=if thumbnail then UDim2.new(1,0,1,-32) else UDim2.fromScale(.44,.95),
		ImageColor3=if hidden then Color3.new(0,0,0) else Color3.new(1,1,1),
		BackgroundTransparency=1, Ambient=Color3.fromRGB(212,212,228),
		LightColor=Color3.new(1,1,1), LightDirection=Vector3.new(-1,-1.2,.8), Parent=parent,
	})
	local model = CreatureVisual.model(id, stage)
	if variant and not hidden then CreatureVisual.applyVariants(model, id, variant, "Normal", false) end
	if hidden then model.Name = "Silhouette" end
	-- A malha tem pivô nos pés, mas as formas provisórias podem ter pivô no
	-- centro ou girado. Enquadra a caixa inteira sem mudar a pose de origem.
	if model.PrimaryPart and not model.PrimaryPart:IsA("MeshPart") then
		model.PrimaryPart=nil
		model.WorldPivot=CFrame.identity
	end
	local center, size = model:GetBoundingBox()
	local yaw = if id=="Sylvar" then 18 else -15
	model:PivotTo(CFrame.Angles(0,math.rad(yaw),0)*CFrame.new(-center.Position)*model:GetPivot())
	model.Parent=view
	if not hidden then FormFx.preview(model) end
	local camera=Instance.new("Camera")
	camera.FieldOfView=32
	local function fit()
		local bounds=view.AbsoluteSize
		local ratio=math.max(.5,bounds.X/math.max(1,bounds.Y))
		local distance=math.max(size.Y,(size.X+.16*size.Z)/ratio)*1.98 + size.Z*.37
		camera.CFrame=CFrame.lookAt(Vector3.new(0,distance*.14,-distance),Vector3.zero)
	end
	camera.Parent=view
	view.CurrentCamera=camera
	view:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
end

-- Só monta os retratos visíveis. Nenhum laço de animação em segundo plano.
local function refreshThumbnails()
	if not panel.IsOpen then return end
	local origin, bounds = grid.AbsolutePosition, grid.AbsoluteWindowSize
	for i,card in cards do
		local pos = card.AbsolutePosition - origin
		local size = card.AbsoluteSize
		local visible = pos.X < bounds.X and pos.Y < bounds.Y and pos.X + size.X > 0 and pos.Y + size.Y > 0
		local view = card:FindFirstChild("Model")
		if visible and not view then
			preview(card, species[i].Id, entry(i)==nil, true)
		elseif not visible and view then
			view:Destroy()
		end
	end
end

local function showPage()
	detail:ClearAllChildren()
	detail.CanvasPosition = Vector2.zero
	local record = entry(selected)
	local sp = species[selected]
	local number = string.format("#%03d", selected)
	if not record then
		detail.CanvasSize = UDim2.fromOffset(0,335)
		local mystery=Build.new("Frame",{Name="Mystery",Size=UDim2.new(.96,0,0,202),
			Position=UDim2.new(.02,0,0,5),BackgroundColor3=Color3.new(1,1,1),Parent=detail},
			{Build.corner(),Build.gradient(Theme.StrokeSoft,Theme.BgLight)})
		preview(mystery,sp.Id,true,false)
		local view=mystery:FindFirstChild("Model") :: ViewportFrame
		view.Size=UDim2.fromScale(.98,.95)
		label(detail,number,0,216,1,24,17,Theme.Gold)
		label(detail,t("dex.hidden"),.03,243,.94,36,25,Theme.Text)
		label(detail,t("dex.hint"),.09,280,.82,53,17,Theme.TextDim).Font = Theme.FontBody
		return
	end

	local element = sp.Element or "Sylvan"
	local color = Config.Elements.ById[element].Color
	local rarity = Config.Rarities[sp.Rarity].Color
	local hero = Build.new("Frame",{
		Name="Portrait",Position=UDim2.new(.02,0,0,5),Size=UDim2.new(.96,0,0,162),
		BackgroundColor3=Color3.new(1,1,1),Parent=detail,
	},{Build.corner(),Build.stroke(color,1.4,.35),Build.gradient(color:Lerp(Theme.Bg,.44),Theme.BgDark,22)})
	preview(hero,sp.Id,false,false)
	local heroName = label(hero,sp.Id,.46,38,.52,45,34,Theme.Text,true)
	label(hero,number.."   ·   "..t("rarity."..sp.Rarity),.465,15,.51,22,16,rarity,true)
	local badge = Badge.new(hero,25,{Position=UDim2.new(.465,0,0,86)})
	Badge.set(badge,element)
	local el = label(hero,t("el."..element),.465,85,.51,26,18,color:Lerp(Theme.Text,.42),true)
	el.Position += UDim2.fromOffset(30,0)
	el.Size -= UDim2.fromOffset(30,0)
	label(hero,t(if sp.Biome=="Any" then "dex.any" else "biome."..sp.Biome),.465,116,.51,25,17,Theme.TextDim,true)

	-- Formas em duas fileiras: Variantes (elemento) e Evoluções (estágio). Clicar numa
	-- descoberta troca o modelo grande.
	local list = formsOf(sp, record)
	local variants, stages = {}, {}
	for _, form in list do
		table.insert(if form.Stage > 1 then stages else variants, form)
	end
	-- O Filhote é a própria espécie: abre a fileira de evoluções, sempre descoberto.
	if #stages > 0 then
		table.insert(stages, 1, { Key = "Filhote", Stage = 1, Name = t("evo.stage.Filhote"), Found = true, Ready = true })
	end
	local tiles: { [string]: GuiObject } = {}
	local current = "Base"
	local function choose(form: Form)
		if form.Key==current then return end
		current = form.Key
		local old = hero:FindFirstChild("Model")
		if old then old:Destroy() end
		preview(hero,sp.Id,false,false,form.Stage,form.Variant)
		local shown = form.Variant or element
		Badge.set(badge,shown)
		el.Text = t("el."..shown)
		el.TextColor3 = Config.Elements.ById[shown].Color:Lerp(Theme.Text,.42)
		heroName.Text = if form.Key=="Base" or form.Key=="Filhote" then sp.Id else sp.Id.." "..form.Name
		for key, tile in tiles do
			local rim = tile:FindFirstChildOfClass("UIStroke")
			if rim then
				rim.Thickness = if key==current then 2.5 else 1.2
				rim.Transparency = if key==current then 0 else .45
			end
		end
		Build.pop(tiles[current], .12)
		Build.pop(hero, .03)
	end
	local function row(titleKey: string, forms: { Form }, y: number, arrows: boolean)
		local found, total = 0, 0
		for _, f in forms do
			if f.Ready then
				total += 1
				if f.Found then found += 1 end
			end
		end
		label(detail,t(titleKey),.045,y,.5,22,16,Theme.Gold,true)
		local counter = label(detail,t("dex.formsCount",{n=found,total=total}),.5,y,.455,22,15,
			if found>=total then Theme.Gold else Theme.TextDim)
		counter.TextXAlignment = Enum.TextXAlignment.Right
		local step = if arrows then 108 else 90
		local strip = Build.new("ScrollingFrame",{Name=titleKey,Position=UDim2.new(.02,0,0,y+24),
			Size=UDim2.new(.96,0,0,112),BackgroundTransparency=1,BorderSizePixel=0,ScrollBarThickness=3,
			ScrollBarImageColor3=Theme.Gold,ScrollingDirection=Enum.ScrollingDirection.X,
			CanvasSize=UDim2.fromOffset(#forms*step+4,0),Parent=detail})
		for i, form in forms do
			local tint = Config.Elements.ById[form.Variant or element].Color
			local x = 2+(i-1)*step
			if arrows and i > 1 then
				local arrow = label(strip,"›",0,30,0,40,34,if form.Found then Theme.Gold else Theme.TextDim)
				arrow.Position = UDim2.fromOffset(x-22,30)
				arrow.Size = UDim2.fromOffset(20,40)
			end
			local tile = Build.new("TextButton",{Name=form.Key,Text="",AutoButtonColor=false,
				Position=UDim2.fromOffset(x,4),Size=UDim2.fromOffset(84,104),
				BackgroundColor3=if form.Found then tint:Lerp(Theme.BgDark,.62) else Theme.BgDark,
				BorderSizePixel=0,Parent=strip},{Build.corner(Theme.CornerSmall),
				Build.stroke(if form.Found then tint else Theme.StrokeSoft,if form.Key==current then 2.5 else 1.2,
					if form.Key==current then 0 else .45)})
			tiles[form.Key] = tile
			preview(tile,sp.Id,not form.Found,true,form.Stage,form.Variant)
			local view = tile:FindFirstChild("Model") :: ViewportFrame
			view.Position = UDim2.fromOffset(0,4)
			view.Size = UDim2.new(1,0,1,-26)
			if not form.Ready then view.ImageTransparency = .55 end
			local name = label(tile,if form.Found or not form.Ready then form.Name else "???",
				.04,0,.92,20,14,if form.Found then tint:Lerp(Theme.Text,.35) else Theme.TextDim)
			name.Position = UDim2.new(.04,0,1,-22)
			if not form.Ready then
				Art.icon("Lock",{Position=UDim2.new(.5,-14,0,18),Size=UDim2.fromOffset(28,28),Parent=tile})
				label(tile,t("dex.form.soon"),.04,50,.92,16,12,Theme.TextDim)
			elseif not form.Found then
				label(tile,"?",0,22,1,40,34,Theme.TextDim)
			end
			tile.Activated:Connect(function()
				if form.Found then
					Audio.play("UiHover")
					choose(form)
				else
					Build.pop(tile,.08)
				end
			end)
		end
	end
	row("dex.variants", variants, 175, false)
	if #stages > 0 then row("dex.evolutions", stages, 317, true) end

	local F = if #stages > 0 then 282 else 142
	local lore = label(detail,t("dex.lore."..sp.Id),.045,177+F,.91,69,17,Theme.Text,true)
	lore.Font = Theme.FontBody
	lore.TextStrokeTransparency = 1
	-- Classe (Config/Classes): brasão, nome da classe na cor dela e a especialidade da espécie.
	local class = Config.Classes.of(sp.Id)
	local role = Build.new("Frame",{Name="Role",Position=UDim2.new(.02,0,0,255+F),
		Size=UDim2.new(.96,0,0,52),BackgroundColor3=Theme.BgLight,Parent=detail},{Build.corner(Theme.CornerSmall)})
	if class then
		Art.icon(class.Icon,{Position=UDim2.fromOffset(6,3),Size=UDim2.fromOffset(46,46),Parent=role})
		local title = label(role,t("class."..class.Id),0,4,1,24,20,class.Color:Lerp(Theme.Text,.25),true)
		title.Position = UDim2.fromOffset(58,4)
		title.Size = UDim2.new(1,-64,0,22)
	else
		Art.icon("Power",{Position=UDim2.fromOffset(8,10),Size=UDim2.fromOffset(32,32),Parent=role})
	end
	local specialty = label(role,t("dex.role."..sp.Id),0,4,1,20,15,Theme.Gold,true)
	specialty.Position = UDim2.fromOffset(58,27)
	specialty.Size = UDim2.new(1,-64,0,20)
	local skills = {}
	for _, id in Config.Skills.forSpecies(sp.Id) do table.insert(skills,t("skill."..id)) end
	label(detail,t("dex.skills"),.045,316+F,.91,22,16,Theme.Gold,true)
	label(detail,table.concat(skills,"  ·  "),.045,338+F,.91,38,17,Theme.Text,true)
	local y = 384+F
	local function line(key: string, value: string)
		Build.new("Frame",{Position=UDim2.new(.04,0,0,y),Size=UDim2.new(.92,0,0,1),
			BackgroundColor3=Theme.StrokeSoft,BackgroundTransparency=.55,BorderSizePixel=0,Parent=detail})
		label(detail,t("dex."..key),.045,y+3,.39,28,15,Theme.TextDim,true)
		local field = label(detail,if value=="" then "—" else value,.45,y+3,.505,28,16,Theme.Text)
		field.TextXAlignment = Enum.TextXAlignment.Right
		y += 34
	end
	local _, sizes = collected(record)
	local favorite = t("dex.unknown")
	for _, food in Config.Food.Types do
		if record.Tastes and record.Tastes[food.Id]=="Love" then favorite=t("foodType."..food.Id) end
	end
	line("count", tostring(record.Count))
	line("sizes", sizes)
	line("favorite", favorite)
	-- Gacha do Laboratório: quantas vezes esta espécie saiu de fusão.
	local fused = State.data and State.data.Fusions and State.data.Fusions[sp.Id]
	if fused then line("fused", tostring(fused)) end
	detail.CanvasSize = UDim2.fromOffset(0,y+5)
end

local function selectCard(index: number)
	for i, card in cards do
		local rim = card:FindFirstChildOfClass("UIStroke")
		if rim then
			rim.Color = if i==index then Theme.Gold else Theme.StrokeSoft
			rim.Thickness = if i==index then 2.5 else 1
			rim.Transparency = if i==index then 0 else .48
		end
		card.BackgroundColor3 = if entry(i) then (if i==index then Theme.BgLight else Theme.BgDark)
			else (if i==index then Theme.StrokeSoft else Color3.fromRGB(57,64,103))
	end
	selected=index
	showPage()
end

local function layout()
	local width = math.min(932, panel.Gui.AbsoluteSize.X * .94) - 48
	local short = panel.Gui.AbsoluteSize.Y < 480
	local narrow = width < 590 and not short
	panel.Root.Size = UDim2.fromScale(.94, if short then .96 else .88)
	panel.Root.Position = UDim2.fromScale(.5,.5)
	local header = panel.Root:FindFirstChild("Header") :: Frame
	header.Size = UDim2.new(1,-20,0,if short then 44 else 58)
	local top = if short then 52 else 68
	panel.Body.Position = UDim2.fromOffset(10,top)
	panel.Body.Size = UDim2.new(1,-20,1,-top-10)
	local w = if narrow then width else math.floor(width*.43)
	local columns = if narrow then #species else math.clamp(math.floor(w/85),1,3)
	local cell = if narrow then 84 else math.floor((w-32)/columns)
	local h = math.clamp(cell,92,123)
	grid.Size = if narrow then UDim2.new(1,0,0,h+14) else UDim2.new(0,w,1,-44)
	grid.ScrollingDirection = if narrow then Enum.ScrollingDirection.X else Enum.ScrollingDirection.Y
	grid.CanvasSize = if narrow then UDim2.fromOffset(columns*(cell+8)+4,0)
		else UDim2.fromOffset(0,math.ceil(#species/columns)*(h+8)+4)
	for i, card in cards do
		card.Size=UDim2.fromOffset(cell,h)
		card.Position=UDim2.fromOffset(4+((i-1)%columns)*(cell+8),4+math.floor((i-1)/columns)*(h+8))
	end
	detail.Position = if narrow then UDim2.fromOffset(0,h+66) else UDim2.fromOffset(w+9,0)
	detail.Size = if narrow then UDim2.new(1,0,1,-h-66) else UDim2.new(1,-w-9,1,0)
	local progress = panel.Body:FindFirstChild("Progress") :: Frame
	progress.Size=UDim2.fromOffset(w-8,39)
	task.defer(refreshThumbnails)
end

local function draw()
	if not panel.IsOpen then return end
	local counts = {}
	local total, first = 0,0
	for i in species do
		local record = entry(i)
		if record then
			total+=1
			if first==0 then first=i end
		end
		local _, found, all = formsOf(species[i], record)
		counts[i]=tostring(if record then record.Count else 0).."/"..found.."/"..all
		if record and record.Tastes then
			for _,food in Config.Food.Types do
				if record.Tastes[food.Id]=="Love" then counts[i]..=food.Id end
			end
		end
	end
	local snapshot = table.concat(counts,",")..Locale.language
	if snapshot==lastSnapshot then return end
	lastSnapshot=snapshot
	if selected==0 and State.data then selected=math.max(1,first) end
	if selected==0 then return end
	local progress = panel.Body:FindFirstChild("Progress") :: Frame
	local text = progress:FindFirstChild("Count") :: TextLabel
	text.Text=t("dex.progress",{n=total,total=#species})
	local fill = progress:FindFirstChild("Fill",true) :: Frame
	fill.Size=UDim2.fromScale(total/#species,1)
	grid:ClearAllChildren()
	table.clear(cards)
	for i, sp in species do
		local known = entry(i)~=nil
		local card = Build.new("TextButton",{Name="Entry"..i,Text="",AutoButtonColor=false,
			BackgroundColor3=Theme.BgDark,BorderSizePixel=0,Parent=grid},{Build.corner(),Build.stroke()})
		cards[i]=card
		local color = if known then Config.Rarities[sp.Rarity].Color else Theme.TextDim
		label(card,string.format("#%03d",i),.08,2,.84,16,13,color,true)
		local name=label(card,if known then sp.Id else "???",.04,0,.92,21,17,color)
		local _, found, all = formsOf(sp, entry(i))
		if known and found>=all then
			local star = Art.icon("XpStar",{Position=UDim2.new(1,-25,0,3),Size=UDim2.fromOffset(22,22),Parent=card})
			star.ZIndex += 2
		end
		name.Position=UDim2.new(.04,0,1,-24)
		-- Selo de fusão (espécie que já saiu do Laboratório).
		if known and State.data and State.data.Fusions and State.data.Fusions[sp.Id] then
			local tag = Build.new("Frame",{Name="Fused",Position=UDim2.fromOffset(4,20),Size=UDim2.fromOffset(58,18),
				BackgroundColor3=Color3.fromRGB(150,45,140),ZIndex=3,Parent=card},
				{Build.corner(UDim.new(1,0)),Build.stroke(Color3.fromRGB(255,150,240),1.2),
				Build.gradient(Color3.fromRGB(255,120,235),Color3.fromRGB(120,60,220))})
			Build.text({Size=UDim2.fromScale(1,1),Text=t("dex.fusedTag"),MaxTextSize=12,ZIndex=4,Parent=tag})
		end
		card.Activated:Connect(function()
			if selected~=i then Audio.play("UiHover") selectCard(i) end
		end)
	end
	layout()
	selectCard(selected)
end

function Bestiary.Init()
	panel=Panel.new("Bestiary","dex.title",Vector2.new(932,636))
	local progress=Build.new("Frame",{Name="Progress",Position=UDim2.fromOffset(4,0),
		BackgroundTransparency=1,Parent=panel.Body})
	label(progress,"",0,0,1,24,19,Theme.Gold,true).Name="Count"
	local bar=Build.new("Frame",{Position=UDim2.fromOffset(0,29),Size=UDim2.new(1,0,0,6),
		BackgroundColor3=Theme.BgDark,Parent=progress},{Build.corner()})
	Build.new("Frame",{Name="Fill",Size=UDim2.fromScale(0,1),BackgroundColor3=Theme.Gold,Parent=bar},{Build.corner()})
	local function scroll(name: string): ScrollingFrame
		return Build.new("ScrollingFrame",{Name=name,BackgroundTransparency=1,BorderSizePixel=0,
			ScrollBarThickness=4,ScrollBarImageColor3=Theme.Gold,Parent=panel.Body})
	end
	grid=scroll("Index")
	grid.Position=UDim2.fromOffset(0,44)
	detail=scroll("Page")
	local function toggle()
		if panel.IsOpen then panel:close() return end
		local welcome=player.PlayerGui:FindFirstChild("Welcome")
		if player:GetAttribute("Cinema") or player:GetAttribute("BattleTarget")
			or (welcome and welcome:IsA("ScreenGui") and welcome.Enabled) then return end
		panel:open()
	end
	local button=Hud.addMenuButton("Bestiary","Paw","B",45,toggle)
	button:SetAttribute("TooltipKey","dex.title")
	game:GetService("UserInputService").InputBegan:Connect(function(input,used)
		if not used and input.KeyCode==Enum.KeyCode.B then toggle() end
	end)
end

function Bestiary.Start()
	grid:GetPropertyChangedSignal("CanvasPosition"):Connect(refreshThumbnails)
	grid:GetPropertyChangedSignal("AbsoluteWindowSize"):Connect(refreshThumbnails)
	panel.Closed:Connect(function()
		if panel.IsOpen then return end
		detail:ClearAllChildren()
		table.clear(cards)
		grid:ClearAllChildren()
	end)
	panel.Opened:Connect(function()
		lastSnapshot=""
		draw()
	end)
	panel.Gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if panel.IsOpen then task.defer(layout) end
	end)
	State.Changed:Connect(draw)
	Locale.Changed:Connect(draw)
	-- "Nova forma registrada": só para espécie que já tinha página (a espécie nova tem aviso próprio).
	-- Espera a cena de evolução acabar para não cobrir a revelação.
	local known: { [string]: { [string]: boolean } }? = nil
	State.Changed:Connect(function()
		local data = State.data
		if not (data and data.Bestiary) then return end
		local first = known == nil
		local now: { [string]: { [string]: boolean } } = {}
		local fresh = {}
		for _, sp in species do
			local record = data.Bestiary[sp.Id]
			local had = known and known[sp.Id]
			now[sp.Id] = {}
			for _, form in (formsOf(sp, record)) do
				if form.Found then
					now[sp.Id][form.Key] = true
					if not first and had and next(had) and not had[form.Key] then
						table.insert(fresh, if form.Key=="Base" then sp.Id else sp.Id.." "..form.Name)
					end
				end
			end
		end
		known = now
		if #fresh == 0 then return end
		task.spawn(function()
			local deadline = os.clock() + 40
			while player:GetAttribute("Cinema") and os.clock() < deadline do task.wait(.5) end
			task.wait(.6)
			local Notify = require(script.Parent.NotifyController) :: any
			for _, name in fresh do
				Notify.show(t("dex.newForm",{name=name}),"success")
				task.wait(.4)
			end
		end)
	end)
	for _, key in {"Cinema","BattleTarget"} do
		player:GetAttributeChangedSignal(key):Connect(function()
			if player:GetAttribute(key) then panel:close() end
		end)
	end
end

return Bestiary
