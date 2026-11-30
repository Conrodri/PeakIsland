# Rôle : validation headless complète du projet — ARCHI §18. Code de sortie 0 = tout est vert.
# Exécution : poste de développement (Windows PowerShell 5.1+), depuis n'importe quel dossier.
# Étapes : (1) import (cache des class_name), (2) tests (tests/test_runner.tscn), (3) démarrage de la scène
# principale (--quit-after 120), (4) test multijoueur à deux instances (tools/mp_test.ps1, ~20 s ; sauté avec
# -Test ou -NoMp). Chaque étape Godot écrit son journal dans .verify/ (--log-file) ; l'étape échoue si
# le code de sortie est non nul ou si son journal contient « SCRIPT ERROR », « Parse Error » ou « ERROR: »
# (hors des blocs d'erreurs attendues délimités par les tests).
# Usage : powershell -File tools\verify.ps1 [-Test <fragment de chemin de test>] [-TimeoutSec 900] [-NoMp]
# Binaire Godot : variable d'environnement GODOT si définie, sinon l'emplacement connu de ce poste.
param(
    [string]$Test = "",
    [int]$TimeoutSec = 900,
    [switch]$NoMp
)

$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$LogDir = Join-Path $Root '.verify'
New-Item -ItemType Directory -Force -Path $LogDir | Out-Null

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

$Godot = Resolve-Godot
$ExpectBegin = '>>> ERREURS ATTENDUES : début'
$ExpectEnd = '>>> ERREURS ATTENDUES : fin'
$Patterns = @('SCRIPT ERROR', 'Parse Error', 'ERROR:')

# Lignes d'erreur d'un journal, hors des blocs d'erreurs attendues.
function Get-LogErrors([string]$Path) {
    $found = @()
    if (-not (Test-Path -LiteralPath $Path)) { return $found }
    $inExpected = $false
    $n = 0
    foreach ($line in [System.IO.File]::ReadAllLines($Path, [System.Text.Encoding]::UTF8)) {
        $n++
        if ($line.Contains($ExpectBegin)) { $inExpected = $true; continue }
        if ($line.Contains($ExpectEnd)) { $inExpected = $false; continue }
        if ($inExpected) { continue }
        foreach ($p in $Patterns) {
            if ($line.Contains($p)) { $found += ("{0}:{1}: {2}" -f (Split-Path $Path -Leaf), $n, $line.Trim()); break }
        }
    }
    return $found
}

function Invoke-GodotStep([string]$Name, [string[]]$StepArgs) {
    $log = Join-Path $LogDir "$Name.log"
    $out = Join-Path $LogDir "$Name.stdout.txt"
    $err = Join-Path $LogDir "$Name.stderr.txt"
    foreach ($f in @($log, $out, $err)) { if (Test-Path -LiteralPath $f) { Remove-Item -LiteralPath $f -Force } }
    $all = @('--headless', '--path', "`"$Root`"", '--log-file', "`"$log`"") + $StepArgs
    Write-Host "--- $Name : godot $($all -join ' ')"
    $proc = Start-Process -FilePath $Godot -ArgumentList $all -NoNewWindow -PassThru `
        -RedirectStandardOutput $out -RedirectStandardError $err
    $null = $proc.Handle   # nécessaire pour que ExitCode soit disponible après WaitForExit (PowerShell 5.1)
    if (-not $proc.WaitForExit($TimeoutSec * 1000)) {
        try { $proc.Kill() } catch { Write-Host "Arrêt forcé impossible : $_" }
        Write-Host "ÉCHEC $Name : délai de $TimeoutSec s dépassé (processus arrêté)"
        return $false
    }
    $proc.WaitForExit()
    $code = $proc.ExitCode
    # Seul le journal --log-file fait foi : il garde l'ordre stdout/stderr, donc les marqueurs d'erreurs attendues.
    $errors = @(Get-LogErrors $log)
    if ($Name -eq 'tests' -and (Test-Path -LiteralPath $log)) {
        Get-Content -LiteralPath $log -Encoding UTF8 | Where-Object { $_ -match '^(===|  ok|  ÉCHEC|        - |ÉCHEC)' } | ForEach-Object { Write-Host $_ }
    }
    if (-not (Test-Path -LiteralPath $log)) {
        Write-Host "ÉCHEC $Name : journal absent ($log)"
        return $false
    }
    if ($null -eq $code) {
        Write-Host "ÉCHEC $Name : code de sortie illisible"
        return $false
    }
    if ($code -ne 0 -or $errors.Count -gt 0) {
        Write-Host "ÉCHEC $Name : code de sortie $code, $($errors.Count) ligne(s) d'erreur dans le journal"
        $errors | Select-Object -First 40 | ForEach-Object { Write-Host "  $_" }
        return $false
    }
    Write-Host "OK $Name (code 0, journal propre)"
    return $true
}

# Tout est livré : un scénario de bout en bout « EN ATTENTE » d'un système doit échouer, pas passer au vert (T17/T20).
$env:E2E_STRICT = '1'

$testArgs = @('res://tests/test_runner.tscn')
if ($Test -ne '') { $testArgs += @('--', "--test=$Test") }

$steps = @(
    @{ Name = 'import'; Args = @('--import') },
    @{ Name = 'tests'; Args = $testArgs },
    @{ Name = 'boot'; Args = @('--quit-after', '120') }
)

$ok = $true
foreach ($s in $steps) {
    if (-not (Invoke-GodotStep $s.Name $s.Args)) { $ok = $false; break }
}

# Test à deux instances (serveur + client headless) : ses propres journaux dans .verify/mp/, son propre port libre.
if ($ok -and $Test -eq '' -and -not $NoMp) {
    $mpScript = Join-Path $PSScriptRoot 'mp_test.ps1'
    Write-Host "--- mp : $mpScript"
    & powershell -NoProfile -ExecutionPolicy Bypass -File $mpScript
    if ($LASTEXITCODE -ne 0) {
        Write-Host "ÉCHEC mp : code de sortie $LASTEXITCODE (journaux dans $(Join-Path $LogDir 'mp'))"
        $ok = $false
    } else {
        Write-Host "OK mp (code 0, journaux propres)"
    }
}

if ($ok) {
    Write-Host "=== verify : TOUT EST VERT ==="
    exit 0
}
Write-Host "=== verify : ÉCHEC (journaux dans $LogDir) ==="
exit 1
