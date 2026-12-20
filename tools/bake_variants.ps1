# Bake the atlas in object space, using the color pass from variant_skins.py.
$ErrorActionPreference = "Stop"
Add-Type -ReferencedAssemblies System.Drawing -Path "$PSScriptRoot/VariantBake.cs"
$root = (Resolve-Path "$PSScriptRoot/../assets/creatures").Path
$folder = "$root/variants"
$names = "Mossy_Abyssal","Mossy_Igneous","Shroom_Abyssal","Shroom_Arcane","Bark_Igneous","Bark_Titanic","Grumble_Igneous","Grumble_Sylvan","Sylvar_Astral","Sylvar_Void"
[IO.Directory]::CreateDirectory("$folder/baked") | Out-Null
for ($i=0; $i -lt $names.Length; $i++) {
    $name = $names[$i]
    $bytes = [IO.File]::ReadAllBytes("$root/rigged/$($name.Split('_')[0]).glb")
    $len = [BitConverter]::ToInt32($bytes,12)
    $g = [Text.Encoding]::UTF8.GetString($bytes,20,$len) | ConvertFrom-Json
    $p = $g.meshes[0].primitives[0]
    $indices = $g.accessors[$p.indices]
    if ($indices.componentType -ne 5125) { throw "Expected uint32 indices" }
    $offsets = foreach ($n in $p.indices,$p.attributes.POSITION,$p.attributes.TEXCOORD_0) {
        $a = $g.accessors[$n]
        $v = $g.bufferViews[$a.bufferView]
        if ($v.byteStride) { throw "Expected packed buffers" }
        28 + $len + $v.byteOffset + $a.byteOffset
    }
    [VariantBake]::Bake($folder,$name,$i,$bytes,$indices.count,$offsets)
    Write-Output $name
}
