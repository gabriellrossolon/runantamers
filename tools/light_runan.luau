--!nocheck
-- Executar em Edit após build_runansky e a decoração do mapa.
local history = game:GetService("ChangeHistoryService")
local world = assert(workspace:FindFirstChild("World"))
history:SetWaypoint("Runan | Antes da iluminação")
local l = game:GetService("Lighting")
local rgb = Color3.fromRGB
local rays = assert(l:FindFirstChildOfClass("SunRaysEffect"))
local bloom = assert(l:FindFirstChildOfClass("BloomEffect"))
local air = assert(l:FindFirstChildOfClass("Atmosphere"))
local sky = assert(l:FindFirstChildOfClass("Sky"))
local grade = assert(l:FindFirstChild("Grade"))

-- Em qualidade baixa, preservar a distância de visão e simplificar as sombras.
l.LightingStyle = Enum.LightingStyle.Realistic
l.PrioritizeLightingQuality = false
l.GlobalShadows = true
l.ShadowSoftness = .39
l.ClockTime = 15.85
l.GeographicLatitude = 22
l.Brightness = 2.85
l.ExposureCompensation = -.09
l.Ambient = rgb(68, 72, 96)
l.OutdoorAmbient = rgb(112, 124, 152)
l.ColorShift_Top = rgb(31, 16, 4)
l.ColorShift_Bottom = rgb(4, 5, 10)
l.EnvironmentDiffuseScale = .72
l.EnvironmentSpecularScale = .85
workspace.Terrain.WaterReflectance = .58

sky.CelestialBodiesShown = true
sky.SunAngularSize = 12
air.Density = .31
air.Haze = 1.55
air.Glare = .48
air.Color = rgb(218, 232, 250)
air.Decay = rgb(162, 173, 202)
rays.Intensity = .055
rays.Spread = .52
bloom.Intensity = .29
bloom.Size = 22
bloom.Threshold = 1.75
grade.Brightness = .01
grade.TintColor = rgb(255, 251, 246)

-- Detalhes do jardim não precisam de sombra individual.
local details = {floret=true, poppy=true, Grass=true, Grove_bush=true, Grove_cap=true}
local count = 0
for _, part in world:GetDescendants() do
	if details[part.Name] and part:IsA("MeshPart") and part.Size.Magnitude <= 8 and part.CastShadow then
		part:SetAttribute("RunanGardenShadow", true)
		part.CastShadow = false
		count += 1
	end
end

history:SetWaypoint("Runan | Sol da tarde")
return {optimized = count, style = l.LightingStyle.Name, sun = tostring(l:GetSunDirection())}
