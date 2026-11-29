# Rôle : importe un .glb dans Godot (sans affichage) et contrôle budget, dimensions et animations — ARCHI §17.3.
# Exécution : poste de développement (Windows PowerShell 5.1+), depuis n'importe quel dossier.
# Usage : powershell -File tools\assets\check_glb.ps1 <chemin .glb relatif au dépôt> [-Animated] [-Budget <triangles>] [-Require <anim1,anim2,...>]
# -Require : animations nommées (séparées par des virgules) qui doivent exister, sans contrôle de durée ; -Animated garde son sens (monstres).
# Code de sortie : 0 = conforme ; 1 = violation (budget, animation manquante, attack hors de 0,7 à 1,2 s) ; 2 = erreur d'outil.
# Budget par défaut selon le dossier assets/models/<catégorie>/ (ARCHI §17.1) : props, decor 500 ; items 300 ;
#   characters, monsters 1500 ; buildings 3000 ; autre dossier : -Budget obligatoire.
# Binaire Godot : variable d'environnement GODOT si définie, sinon l'emplacement connu de ce poste.
param(
    [Parameter(Mandatory = $true, Position = 0)][string]$Glb,
    [switch]$Animated,
    [int]$Budget = 0,
    [string]$Require = ''
)

$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path

function Resolve-Godot {
    $candidates = @()
    if ($env:GODOT) { $candidates += $env:GODOT }
    $candidates += 'C:\Users\const\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64.exe'
    $candidates += 'C:\Users\const\Downloads\Godot_v4.7.2-stable_win64.exe'
    foreach ($c in $candidates) {
        if (Test-Path -LiteralPath $c -PathType Leaf) { return $c }
    }
    throw "Binaire Godot introuvable (essayés : $($candidates -join ' ; ')). Définir la variable GODOT."
}

$abs = if ([System.IO.Path]::IsPathRooted($Glb)) { $Glb } else { Join-Path $Root $Glb }
if (-not (Test-Path -LiteralPath $abs -PathType Leaf)) { Write-Host "CHECK_GLB ERREUR : fichier absent : $Glb"; exit 2 }
$rel = ($abs.Substring($Root.Length).TrimStart('\', '/')) -replace '\\', '/'
if ($rel -notlike 'assets/models/*') { Write-Host "CHECK_GLB ERREUR : le .glb doit être sous assets/models/ ($rel)"; exit 2 }

if ($Budget -le 0) {
    $cat = ($rel -split '/')[2]
    switch ($cat) {
        { $_ -in 'props', 'decor' } { $Budget = 500 }
        'items' { $Budget = 300 }
        { $_ -in 'characters', 'monsters' } { $Budget = 1500 }
        'buildings' { $Budget = 3000 }
        default { Write-Host "CHECK_GLB ERREUR : catégorie '$cat' sans budget connu : passer -Budget"; exit 2 }
    }
}

$Godot = Resolve-Godot
$LogDir = Join-Path $Root '.verify'
New-Item -ItemType Directory -Force -Path $LogDir | Out-Null
$stem = [System.IO.Path]::GetFileNameWithoutExtension($abs)

# 1. Import (incrémental : ne retraite que ce qui a changé ; indispensable pour que le .glb soit chargeable).
& $Godot --headless --path $Root --import --log-file (Join-Path $LogDir "check_glb_import_$stem.log") | Out-Null
if ($LASTEXITCODE -ne 0) { Write-Host "CHECK_GLB ERREUR : import Godot en échec (code $LASTEXITCODE), voir .verify\check_glb_import_$stem.log"; exit 2 }

# 2. Contrôle.
$anim = if ($Animated) { '1' } else { '0' }
$ErrorActionPreference = 'Continue'  # le stderr d'un programme natif n'est pas une exception
$lines = & $Godot --headless --path $Root --log-file (Join-Path $LogDir "check_glb_$stem.log") --script res://tools/assets/check_glb.gd -- "res://$rel" $Budget $anim $Require 2>&1 | ForEach-Object { "$_" }
$code = $LASTEXITCODE
$lines | Where-Object { $_ -match 'CHECK_GLB|ERROR|SCRIPT' } | ForEach-Object { Write-Host $_ }
exit $code
