# Rôle : lance un script de lot Blender en ligne de commande (sans interface) et vérifie son résultat — ARCHI §17.3.
# Exécution : poste de développement (Windows PowerShell 5.1+), depuis n'importe quel dossier. Plusieurs lancements
#   simultanés sont prévus (un processus Blender par appel).
# Usage : powershell -File tools\assets\build.ps1 <script.py> [-Expect <glb relatif au dépôt> ...]
# Échoue (code 1) si Blender sort en erreur, si la sortie contient une trace Python ou « PI_ERROR », si le script
# n'annonce aucun export (« PI_EXPORT: ») ou si un .glb annoncé (ou listé dans -Expect) n'existe pas.
# Binaire Blender : variable d'environnement BLENDER si définie, sinon l'emplacement connu de ce poste.
param(
    [Parameter(Mandatory = $true, Position = 0)][string]$Script,
    [string[]]$Expect = @()
)

$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path

function Resolve-Blender {
    $candidates = @()
    if ($env:BLENDER) { $candidates += $env:BLENDER }
    $candidates += 'C:\Program Files\Blender Foundation\Blender 5.2\blender.exe'
    foreach ($c in $candidates) {
        if (Test-Path -LiteralPath $c -PathType Leaf) { return $c }
    }
    throw "Blender introuvable (essayés : $($candidates -join ' ; ')). Définir la variable BLENDER."
}

$ScriptPath = if ([System.IO.Path]::IsPathRooted($Script)) { $Script } else { Join-Path $Root $Script }
if (-not (Test-Path -LiteralPath $ScriptPath -PathType Leaf)) {
    Write-Error "Script introuvable : $Script"
    exit 1
}
$Blender = Resolve-Blender
$LogDir = Join-Path $Root '.verify'
New-Item -ItemType Directory -Force -Path $LogDir | Out-Null
$Log = Join-Path $LogDir ("build_" + [System.IO.Path]::GetFileNameWithoutExtension($ScriptPath) + ".log")

# Lancé depuis la racine du dépôt (les chemins des scripts sont relatifs au dépôt). stdout et stderr dans le journal.
Push-Location $Root
try {
    $ErrorActionPreference = 'Continue'  # le stderr d'un programme natif n'est pas une exception
    $env:PYTHONDONTWRITEBYTECODE = '1'  # pas de __pycache__ dans tools/blender/lib
    $out = & $Blender --background --factory-startup --python-exit-code 1 --python $ScriptPath 2>&1 | ForEach-Object { "$_" }
    $code = $LASTEXITCODE
} finally {
    Pop-Location
}
$out | Set-Content -LiteralPath $Log -Encoding UTF8
$out | Where-Object { $_ -match '^PI_|Traceback|Error' } | ForEach-Object { Write-Host $_ }

$problems = @()
if ($code -ne 0) { $problems += "Blender a terminé avec le code $code" }
if ($out | Where-Object { $_ -match '^Traceback|^PI_ERROR|^Error: Python' }) { $problems += "erreur Python dans la sortie de Blender" }
$exports = @($out | Where-Object { $_ -match '^PI_EXPORT: ' } | ForEach-Object { ($_ -replace '^PI_EXPORT: ', '') -replace ' \(\d+ octets\)$', '' })
if ($exports.Count -eq 0 -and $Expect.Count -eq 0) { $problems += "le script n'a annoncé aucun export (PI_EXPORT:)" }
foreach ($rel in ($exports + $Expect)) {
    if (-not (Test-Path -LiteralPath (Join-Path $Root $rel) -PathType Leaf)) { $problems += "fichier attendu absent : $rel" }
}

if ($problems.Count -gt 0) {
    $problems | ForEach-Object { Write-Host "BUILD ECHEC : $_" }
    Write-Host "Journal complet : $Log"
    exit 1
}
Write-Host "BUILD OK : $($exports -join ', ')"
exit 0
