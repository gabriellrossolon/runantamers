local assets = game.ReplicatedStorage.Assets
assert(not assets:FindFirstChild("RiggedCreatures"))
local folder = Instance.new("Folder")
folder.Name = "RiggedCreatures"
local ids = {Shroom=83000061984070, Mossy=131281982460367, Grumble=139073347948913, Bark=133403298484171, Sylvar=86087722517932}
local report = {}
for name,id in ids do
    local source = game.InsertService:LoadAsset(id)
    local mesh = source:FindFirstChildWhichIsA("MeshPart",true)
    local rig = assets.Creatures[name]:Clone()
    local body = rig.PrimaryPart
    local size,offset = body.Size, body.PivotOffset
    local scale = size / mesh.Size
    body:ApplyMesh(mesh)
    body.Size,body.PivotOffset = size,offset
    local root = mesh.PoseRoot:Clone()
    root.Position *= scale
    for _,bone in root:GetDescendants() do
        if bone:IsA("Bone") then bone.Position *= scale end
    end
    root.Parent = body
    assert(root.Crown and root.FootL and root.FootR)
    rig:SetAttribute("RigAsset",id)
    rig.Parent = folder
    report[name] = {body.MeshId,tostring(scale),#root:GetChildren()}
    source:Destroy()
end
folder.Parent = assets
return report