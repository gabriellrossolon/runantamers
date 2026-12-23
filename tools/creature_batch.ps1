# Decima os GLBs crus do Meshy (assets/creatures/<bicho>_e<N>.glb) para assets/creatures/roblox/<Nome>.glb.
# e1 = <Espécie> (Filhote), e2 = <Espécie>_Jovem, e3 = <Espécie>_Adulto (Config/Evolution).
# uso: powershell -File tools/creature_batch.ps1 [nome ...]   (sem argumentos: todos da tabela)
param([string[]]$Only)
$ErrorActionPreference = "Stop"
# powershell -File entrega "a,b,c" como um texto só
$Only = @($Only | ForEach-Object { $_ -split "," } | Where-Object { $_ })
$root = Split-Path $PSScriptRoot
$src = Join-Path $root "assets/creatures"
$dst = Join-Path $src "roblox"

# arquivo cru -> nome no jogo, alvo de triângulos (Roblox: até 20k por MeshPart; filhote leve, adulto/chefe mais detalhe)
$jobs = [ordered]@{
  "bark_e2"="Bark_Jovem,7000"; "bark_e3"="Bark_Adulto,9000"
  "mossy_e2"="Mossy_Jovem,7000"; "mossy_e3"="Mossy_Adulto,9000"
  "grumble_e2"="Grumble_Jovem,7000"; "grumble_e3"="Grumble_Adulto,9000"
  "shroom_e2"="Shroom_Jovem,7000"; "shroom_e3"="Shroom_Adulto,9000"
  "sylvar_e2"="Sylvar_Jovem,7000"
  "void_e2"="Void_Jovem,7000"; "void_e3"="Void_Adulto,9000"
  "thorg"="Thorg,10000"
  "chime_e1"="Chime,6000"; "chime_e2"="Chime_Jovem,7000"; "chime_e3"="Chime_Adulto,9000"
  "dewy_e1"="Dewy,6000"; "dewy_e2"="Dewy_Jovem,7000"; "dewy_e3"="Dewy_Adulto,9000"
  "eclipse_e1"="Eclipse,6000"; "eclipse_e2"="Eclipse_Jovem,7000"; "eclipse_e3"="Eclipse_Adulto,9000"
  "loom_e1"="Loom,6000"; "loom_e2"="Loom_Jovem,7000"; "loom_e3"="Loom_Adulto,9000"
  "wick_e1"="Wick,6000"; "wick_e2"="Wick_Jovem,7000"; "wick_e3"="Wick_Adulto,9000"
}
foreach ($k in $jobs.Keys) {
  if ($Only -and -not ($Only -contains $k)) { continue }
  $name, $tris = $jobs[$k].Split(",")
  python (Join-Path $PSScriptRoot "meshy_decimate.py") (Join-Path $src "$k.glb") (Join-Path $dst "$name.glb") $tris
  if ($LASTEXITCODE -ne 0) { throw "falhou: $k" }
}
