# Rôle : autotest de l'outillage d'assets — reconstruit les modèles d'essai et vérifie les codes de sortie de check_glb.ps1.
# Exécution : poste de développement (Windows PowerShell 5.1+).
# Usage : powershell -File tools\assets\selftest.ps1   → code 0 si tout se comporte comme prévu.
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$script:fail = 0
function Expect([string]$label, [int]$want, [int]$got) {
    if ($want -eq $got) { Write-Host "OK    $label (code $got)" } else { Write-Host "ECHEC $label : attendu $want, obtenu $got"; $script:fail++ }
}

foreach ($s in 'tools\blender\lib\proof_prop.py', 'tools\blender\lib\proof_dummy.py', 'tools\assets\fixtures\dummy_noattack.py') {
    & powershell -NoProfile -File "$here\build.ps1" $s | Out-Null
    Expect "build $s" 0 $LASTEXITCODE
}
& powershell -NoProfile -File "$here\check_glb.ps1" assets/models/_proof/proof_prop.glb -Budget 300 | Out-Null
Expect 'tonneau dans son budget' 0 $LASTEXITCODE
& powershell -NoProfile -File "$here\check_glb.ps1" assets/models/_proof/proof_prop.glb -Budget 100 | Out-Null
Expect 'tonneau hors budget refusé' 1 $LASTEXITCODE
& powershell -NoProfile -File "$here\check_glb.ps1" assets/models/_proof/proof_dummy.glb -Animated -Budget 1500 | Out-Null
Expect 'mannequin idle/run/attack' 0 $LASTEXITCODE
& powershell -NoProfile -File "$here\check_glb.ps1" assets/models/_proof/dummy_noattack.glb -Animated -Budget 1500 | Out-Null
Expect 'mannequin sans attack refusé' 1 $LASTEXITCODE
& powershell -NoProfile -File "$here\check_glb.ps1" assets/models/_proof/proof_dummy.glb -Budget 1500 -Require idle,run,attack | Out-Null
Expect 'mannequin -Require idle,run,attack' 0 $LASTEXITCODE
& powershell -NoProfile -File "$here\check_glb.ps1" assets/models/_proof/proof_dummy.glb -Budget 1500 -Require idle,walk | Out-Null
Expect 'mannequin -Require idle,walk refusé' 1 $LASTEXITCODE
& powershell -NoProfile -File "$here\check_glb.ps1" assets/models/_proof/proof_prop.glb -Animated -Budget 300 | Out-Null
Expect 'tonneau non animé refusé avec -Animated' 1 $LASTEXITCODE
& powershell -NoProfile -File "$here\check_glb.ps1" assets/models/_proof/absent.glb -Budget 300 | Out-Null
Expect 'fichier absent = erreur d''outil' 2 $LASTEXITCODE

# Un script Blender en erreur, ou sans export, doit faire échouer build.ps1.
$bad = Join-Path (Resolve-Path "$here\..\..").Path '.verify\bad_script.py'
New-Item -ItemType Directory -Force -Path (Split-Path $bad) | Out-Null
Set-Content -LiteralPath $bad -Value 'raise RuntimeError("volontaire")' -Encoding UTF8
& powershell -NoProfile -File "$here\build.ps1" $bad | Out-Null
Expect 'script Blender en erreur refusé' 1 $LASTEXITCODE
Set-Content -LiteralPath $bad -Value 'print("rien exporte")' -Encoding UTF8
& powershell -NoProfile -File "$here\build.ps1" $bad | Out-Null
Expect 'script sans export refusé' 1 $LASTEXITCODE

if ($script:fail -eq 0) { Write-Host 'SELFTEST OK'; exit 0 }
Write-Host "SELFTEST ECHEC : $($script:fail)"
exit 1
