--!strict
-- Recuperação em Edit. Usa o asset já enviado, sem alterar outros rigs.
local storage = game:GetService("ReplicatedStorage")
local folder = storage.Assets.RiggedCreatures
local name = "Sylvar_Adulto"
local id = 80319364539840
assert(not game:GetService("RunService"):IsRunning(), "Use no modo Edit")
if folder:FindFirstChild(name) then return "Sylvar Adulto já instalado" end

local pack = game:GetService("InsertService"):LoadAsset(id)
local source = pack:FindFirstChildWhichIsA("MeshPart", true)
assert(source, "MeshPart ausente")
local body = source:Clone()
pack:Destroy()

local stage = require(storage.Shared.Config).Evolution.Stages[3]
local ratio = 7.1 / stage.Scale / body.Size.Y
body.Name = "Body"
body.Size *= ratio
for _, item in body:GetDescendants() do
	if item:IsA("Bone") then item.Position *= ratio end
end
local root = body:FindFirstChild("PoseRoot")
assert(root and root:IsA("Bone"))
for _, key in {"Crown", "Tail", "FootL", "FootR", "RearL", "RearR"} do
	local bone = root:FindFirstChild(key)
	assert(bone and bone:IsA("Bone"), key)
end
body.Anchored, body.CanCollide, body.CanTouch, body.CanQuery = true, false, false, true
body.Massless = true
body.CFrame = CFrame.new(0, body.Size.Y / 2, 0)
body.PivotOffset = CFrame.new(0, -body.Size.Y / 2, 0)
local look = body:FindFirstChildOfClass("SurfaceAppearance") or Instance.new("SurfaceAppearance")
if body.TextureID ~= "" then look.ColorMap = body.TextureID end
assert(look.ColorMap ~= "", "Textura ausente")
look.AlphaMode = Enum.AlphaMode.Overlay
look.Parent = body
body.TextureID = ""

local model = Instance.new("Model")
model.Name = name
body.Parent = model
model.PrimaryPart = body
model:SetAttribute("RigAsset", id)
model:SetAttribute("RigSource", name)
assert(not folder:FindFirstChild(name), "Modelo já instalado durante o carregamento")
model.Parent = folder
game:GetService("ChangeHistoryService"):SetWaypoint("Instalar Sylvar Adulto")
return model:GetFullName()
