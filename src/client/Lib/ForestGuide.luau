--!strict
-- Orientação local. Os encontros são decididos pelo servidor no ponto de origem.
local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Forest = require(Shared.Config.ForestZones)
local Levels = require(Shared.Config.Levels)
local Locale = require(Shared.Locale)
local Build = require(script.Parent.Parent.UI.Build)
local Guide = {}

local function label(parent: Instance, name: string, y: number, height: number, size: number): TextLabel
	return Build.text({
		Name=name, Position=UDim2.fromScale(0,y), Size=UDim2.fromScale(1,height),
		MaxTextSize=size, Text="", TextStrokeTransparency=.14, TextStrokeColor3=Color3.fromRGB(27,18,33),
		Parent=parent,
	})
end

function Guide.start(gui: ScreenGui)
	local player = Players.LocalPlayer
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "ForestTint"
	grade.Parent = Lighting
	local hues: {[string]: Color3} = {
		Moon=Color3.fromRGB(211,221,255), Amber=Color3.fromRGB(255,239,209),
		Hollow=Color3.fromRGB(188,200,235), Fen=Color3.fromRGB(216,246,224),
		Peaks=Color3.fromRGB(222,239,255), Bloom=Color3.fromRGB(255,236,227),
		Crown=Color3.fromRGB(239,255,211),
	}
	local title = Build.new("CanvasGroup",{
		Name="Region", AnchorPoint=Vector2.new(.5,.5), Position=UDim2.fromScale(.5,.36), Size=UDim2.fromOffset(310,65),
		BackgroundTransparency=1, GroupTransparency=1, Visible=false, Parent=gui,
	})
	local name = label(title,"Name",0,.66,35)
	local rank = label(title,"Rank",.61,.37,16)
	local last, pending = "", ""
	local since, hide = 0, 0
	local function update()
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local zone = if root and root:IsA("BasePart") then Forest.at(root.Position) or "" else ""
		local busy = player:GetAttribute("BattleTarget") or player:GetAttribute("Cinema") or player:GetAttribute("PortalTravel")
		local now = os.clock()
		if zone ~= pending then pending,since = zone,now end
		if zone ~= last and now-since>.75 and not busy then
			last = zone
			TweenService:Create(grade,TweenInfo.new(1.25),{
				TintColor=hues[zone] or Color3.new(1,1,1),
				Brightness=if zone=="Hollow" then -.095 elseif zone=="Moon" then -.048 elseif zone=="Crown" then -.036 else 0,
			}):Play()
			if zone ~= "" and gui.Enabled then
				name.Text = Locale.t("zone."..zone)
				local region = Forest.Zones[zone]
				local accent = Forest.Colors[zone] or region.Color
				name.TextColor3 = accent:Lerp(Color3.new(1,1,1),.68)
				local danger = Forest.Danger[zone]
				if zone == "Crown" then
					rank.Text = Locale.t("zone.rank.Crown")
				elseif danger then
					local lo, hi = Levels.range("Forest", zone)
					rank.Text = Locale.t("zone.rank", { a = lo, b = hi, danger = Locale.t("zone.danger."..danger) })
				else
					rank.Text = "━   ◆   ━"
				end
				-- Perigo alto puxa a cor para o vermelho (lê de longe que ali é sério).
				rank.TextColor3 = if danger and danger >= 4 then accent:Lerp(Color3.fromRGB(255,95,80),.55) elseif danger == 3 then accent:Lerp(Color3.fromRGB(255,150,90),.3) else accent
				title.Size = UDim2.fromOffset(math.clamp(gui.AbsoluteSize.X*.8,190,420),if gui.AbsoluteSize.Y<480 then 53 else 76)
				title.Visible = true
				hide = now+2.25
				TweenService:Create(title,TweenInfo.new(.3),{GroupTransparency=0}):Play()
			end
		end
		if busy or zone=="" then
			title.Visible=false
			title.GroupTransparency=1
			hide=0
		elseif hide>0 and now>=hide then
			hide=0
			TweenService:Create(title,TweenInfo.new(.55),{GroupTransparency=1}):Play()
		elseif hide==0 and title.GroupTransparency>=1 then title.Visible=false end
	end
	task.spawn(function()
		while gui.Parent do
			update()
			task.wait(.18)
		end
		grade:Destroy()
	end)
end
return Guide
