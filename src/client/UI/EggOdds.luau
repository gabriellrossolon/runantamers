--!strict
-- Janela "Chances" de um ovo (transparência do gacha): % por raridade (Config.Eggs.odds, as mesmas que o
-- servidor usa), chance de variante elemental e a lista do que pode nascer, por raridade.
-- Abre por cima de qualquer painel (bolsa, loja). Clique fora ou no X fecha.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Locale = require(Shared.Locale)
local Theme = require(script.Parent.Theme)
local Build = require(script.Parent.Build)
local Art = require(script.Parent.Art)
local EggView = require(script.Parent.EggView)
local Audio = require(script.Parent.Parent.Lib.Audio)

local EggOdds = {}

local current: ScreenGui? = nil

local function pct(v: number): string
	local text
	if v >= 10 then
		text = string.format("%d%%", math.floor(v + 0.5))
	elseif v >= 1 then
		text = (string.gsub(string.format("%.1f%%", v), "%.0%%", "%%"))
	else
		text = (string.gsub(string.format("%.2f%%", v), "0+%%$", "%%"))
	end
	-- Vírgula decimal em português (2,5%).
	return if Locale.language == "pt" then (string.gsub(text, "%.", ",")) else text
end
EggOdds.pct = pct

function EggOdds.close()
	if current then
		local gui = current
		current = nil
		Audio.play("PanelClose", { volume = 0.5 })
		local card = gui:FindFirstChild("Card") :: GuiObject?
		if card then
			TweenService:Create(Build.scaleOf(card), TweenInfo.new(0.15, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Scale = 0.85 }):Play()
		end
		task.delay(0.15, function()
			gui:Destroy()
		end)
	end
end

function EggOdds.open(typeId: string)
	local def = Config.Eggs.Types[typeId]
	if not def then
		return
	end
	if current then
		current:Destroy()
		current = nil
	end
	Audio.play("PanelOpen", { volume = 0.6, pitch = 1.15 })
	local gui = Build.new("ScreenGui", {
		Name = "EggOdds",
		ResetOnSpawn = false,
		DisplayOrder = 30,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
	})
	gui:SetAttribute("NeedsCursor", true)
	current = gui
	local dim = Build.new("TextButton", {
		Name = "Dim",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		Parent = gui,
	})
	TweenService:Create(dim, TweenInfo.new(0.2), { BackgroundTransparency = 0.45 }):Play()
	dim.Activated:Connect(EggOdds.close)

	local card = Build.new("Frame", {
		Name = "Card",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(0.92, 0, 0.86, 0),
		BackgroundTransparency = 1,
		Active = true,
		Parent = gui,
	}, { Build.new("UISizeConstraint", { MaxSize = Vector2.new(480, 560) }) })
	Art.frame("Panel", { Name = "Bg", ZIndex = 0, Parent = card }, 0.42)
	local tier = Config.Rarities[def.Tier]
	local name = Locale.t(`egg.type.{typeId}`)

	-- Cabeçalho: ovo girando + nome + tempo.
	local head = Build.new("Frame", { Name = "Head", Position = UDim2.fromOffset(18, 16), Size = UDim2.new(1, -36, 0, 96), BackgroundTransparency = 1, Parent = card })
	EggView.viewport(typeId, { Size = UDim2.fromOffset(92, 96), Parent = head }, 1.3)
	Build.text({
		Name = "Title", Position = UDim2.fromOffset(100, 6), Size = UDim2.new(1, -150, 0, 40),
		Text = Locale.t("egg.odds.title", { Name = name }), TextColor3 = Theme.Gold, MaxTextSize = 30,
		TextXAlignment = Enum.TextXAlignment.Left, Parent = head,
	})
	Build.text({
		Name = "Info", Position = UDim2.fromOffset(100, 48), Size = UDim2.new(1, -150, 0, 24), RichText = true,
		Text = `<font color="#{tier.Color:ToHex()}">{Locale.t(`egg.cat.{def.Category}`)}</font>  ·  ⏳ {require(Shared.Util.Format).span(def.Incubation)}`,
		TextColor3 = Theme.TextDim, Font = Theme.FontBody, MaxTextSize = 18, TextXAlignment = Enum.TextXAlignment.Left, Parent = head,
	})
	Build.iconButton("Close", { Name = "Close", Size = UDim2.fromOffset(44, 44), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), Parent = head, Silent = true }, EggOdds.close)

	local body = Build.new("ScrollingFrame", {
		Name = "Body",
		Position = UDim2.fromOffset(18, 118),
		Size = UDim2.new(1, -36, 1, -134),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 5,
		ScrollBarImageColor3 = Theme.Gold,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		Parent = card,
	}, { Build.list(Enum.FillDirection.Vertical, 6, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Top), Build.padding(2) })

	-- Barras por raridade (as chances que valem).
	local odds = Config.Eggs.odds(typeId)
	local order = 0
	local bars: { { Fill: Frame, Pct: number } } = {}
	for _, t in Config.Eggs.Tiers do
		local p = odds[t]
		if p then
			order += 1
			local r = Config.Rarities[t]
			local row = Build.new("Frame", { Name = t, LayoutOrder = order, Size = UDim2.new(1, -8, 0, 30), BackgroundTransparency = 1, Parent = body })
			Build.text({ Size = UDim2.new(0.32, 0, 1, 0), Text = Locale.t(`rarity.{t}`), TextColor3 = r.Color, MaxTextSize = 20, TextXAlignment = Enum.TextXAlignment.Left, Parent = row })
			local track = Build.new("Frame", {
				Position = UDim2.new(0.32, 0, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), Size = UDim2.new(0.5, 0, 0, 14),
				BackgroundColor3 = Theme.BgDark, BackgroundTransparency = 0.2, Parent = row,
			}, { Build.corner(UDim.new(1, 0)) })
			local fill = Build.new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = r.Color, Parent = track }, { Build.corner(UDim.new(1, 0)) })
			table.insert(bars, { Fill = fill, Pct = p })
			Build.text({ Position = UDim2.new(0.84, 0, 0, 0), Size = UDim2.new(0.16, 0, 1, 0), Text = pct(p), TextColor3 = Theme.Text, MaxTextSize = 20, TextXAlignment = Enum.TextXAlignment.Right, Parent = row })
		end
	end
	for i, bar in bars do
		task.delay(0.05 * i, function()
			TweenService:Create(bar.Fill, TweenInfo.new(0.5, Enum.EasingStyle.Quart), { Size = UDim2.fromScale(math.clamp(bar.Pct / 100, 0.02, 1), 1) }):Play()
		end)
	end
	local variant = Config.Eggs.variantChance(typeId)
	if variant > 0 then
		order += 1
		Build.text({
			Name = "Variant", LayoutOrder = order, Size = UDim2.new(1, -8, 0, 24),
			Text = Locale.t("egg.odds.variant", { P = pct(variant) }), TextColor3 = Color3.fromRGB(150, 230, 255),
			Font = Theme.FontBody, MaxTextSize = 17, TextXAlignment = Enum.TextXAlignment.Left, Parent = body,
		})
	end

	-- O que pode nascer, por raridade.
	order += 1
	Build.text({ Name = "CanTitle", LayoutOrder = order, Size = UDim2.new(1, -8, 0, 30), Text = Locale.t("egg.odds.can"), TextColor3 = Theme.Gold, MaxTextSize = 22, TextXAlignment = Enum.TextXAlignment.Left, Parent = body })
	local byTier: { [string]: { string } } = {}
	for _, e in Config.Eggs.pool(typeId) do
		byTier[e.Rarity] = byTier[e.Rarity] or {}
		local label = e.Species
		if e.Element then
			local c = Config.Elements.ById[e.Element].Color
			label = `{e.Species} <font color="#{c:ToHex()}">({Locale.t(`el.{e.Element}`)})</font>`
		end
		table.insert(byTier[e.Rarity], label)
	end
	for _, t in Config.Eggs.Tiers do
		local list = byTier[t]
		if list and odds[t] then
			order += 1
			local r = Config.Rarities[t]
			local each = odds[t] / #list
			Build.text({
				Name = "Pool" .. t, LayoutOrder = order, Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
				RichText = true, TextWrapped = true, TextScaled = false, TextSize = 17,
				Text = `<font color="#{r.Color:ToHex()}">●</font> {table.concat(list, ", ")}  <font color="#9aa0c8">({Locale.t("egg.odds.each", { P = pct(each) })})</font>`,
				TextColor3 = Theme.Text, Font = Theme.FontBody, TextXAlignment = Enum.TextXAlignment.Left, Parent = body,
			})
		end
	end
	order += 1
	Build.text({
		Name = "Note", LayoutOrder = order, Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true, TextScaled = false, TextSize = 15, Text = Locale.t("egg.odds.note"),
		TextColor3 = Theme.TextDim, Font = Theme.FontBody, TextXAlignment = Enum.TextXAlignment.Left, Parent = body,
	})

	local scale = Build.scaleOf(card)
	scale.Scale = 0.8
	TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = 1 }):Play()
end

return EggOdds
