--!nocheck
-- Em Edit. Os seis lados originais mantêm o horizonte, com nuvens móveis e silhuetas em 3D.
local lighting = game.Lighting
local terrain = workspace.Terrain
local lib = game.ServerStorage.ArtLibrary.RunanGrove
local assets = game.ReplicatedStorage.Assets
local old = lighting:FindFirstChildOfClass("Sky")
assert(old and lib.island and lib.balloon)
local history = game:GetService("ChangeHistoryService")
history:SetWaypoint("Runan | Antes do céu")
local sky = old
if not old:GetAttribute("RunanSky") then
	sky = old:Clone()
	sky:SetAttribute("RunanSky",true)
	old.Parent = lib
	sky.Parent = lighting
end
sky.SkyboxOrientation = Vector3.new(-4,36,0)
sky.CelestialBodiesShown = true
sky.SunAngularSize = 14
sky.MoonAngularSize = 16
sky.StarCount = 4200
local clouds = terrain:FindFirstChildOfClass("Clouds") or Instance.new("Clouds")
clouds.Name = "Windward"
clouds.Enabled = true
clouds.Color = Color3.fromRGB(255,246,232)
clouds.Cover = .64
clouds.Density = .29
clouds.Parent = terrain
workspace.GlobalWind = Vector3.new(9,0,-4)
local atmosphere = lighting:FindFirstChildOfClass("Atmosphere")
if atmosphere then
	atmosphere.Color = Color3.fromRGB(205,228,249)
	atmosphere.Decay = Color3.fromRGB(142,168,201)
	atmosphere.Density = .29
	atmosphere.Haze = 1.38
	atmosphere.Glare = .34
end
local folder = assets:FindFirstChild("RunanSky") or Instance.new("Folder")
folder.Name = "RunanSky"
folder.Parent = assets
for _,key in {"island","balloon"} do
	if folder:FindFirstChild(key) then continue end
	local p = lib[key].PrimaryPart:Clone()
	p.Name = key
	p.CanTouch,p.CanCollide,p.CanQuery,p.CastShadow = false,false,false,false
	p.Anchored = true
	p.Parent = folder
end
history:SetWaypoint("Runan | Céu das ilhas")
return "Sky ready"
