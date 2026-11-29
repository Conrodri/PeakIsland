# Rôle : T18 — test multijoueur à deux instances sur ce poste : un serveur hôte headless et un client headless piloté
# par script (tests/mp/mp_autotest.tscn, --autotest). Le serveur conduit le scénario et vérifie chaque contrôle
# (voir tests/mp/mp_server.gd). Code de sortie 0 = les deux processus sortent en 0, le serveur annonce PASS, le
# client DONE, et aucun des deux journaux ne contient « SCRIPT ERROR », « Parse Error » ou « ERROR: » (hors blocs
# d'erreurs attendues).
# Exécution : poste de développement (Windows PowerShell 5.1+), depuis n'importe quel dossier.
# Port ENet : -Port 0 (défaut) = le serveur prend un port UDP libre attribué par le système et l'écrit dans un fichier
# de disponibilité ; plusieurs worktrees peuvent donc tester en même temps. Profils et sauvegardes : propres à chaque
# processus (--profile=<nom unique>, Save.save_dir = user://mp_saves_<pid>), effacés à la fin.
# Journaux : .verify/mp/server.log et .verify/mp/client.log (--log-file).
# Usage : powershell -File tools\mp_test.ps1 [-Port 0] [-TimeoutSec 150]
# Binaire Godot : variable d'environnement GODOT si définie, sinon l'emplacement connu de ce poste.
param(
    [int]$Port = 0,
    [int]$TimeoutSec = 150
)

$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$LogDir = Join-Path (Join-Path $Root '.verify') 'mp'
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
$Scene = 'res://tests/mp/mp_autotest.tscn'
$RunId = '{0}_{1}' -f $PID, (Get-Random -Maximum 1000000)

# Lignes d'erreur d'un journal, hors des blocs d'erreurs attendues (même règle que verify.ps1).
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

function Start-Godot([string]$Name, [string[]]$UserArgs) {
    $log = Join-Path $LogDir "$Name.log"
    $out = Join-Path $LogDir "$Name.stdout.txt"
    $err = Join-Path $LogDir "$Name.stderr.txt"
    foreach ($f in @($log, $out, $err)) { if (Test-Path -LiteralPath $f) { Remove-Item -LiteralPath $f -Force } }
    $all = @('--headless', '--path', "`"$Root`"", '--log-file', "`"$log`"", $Scene, '--') + $UserArgs
    Write-Host "--- $Name : godot $($all -join ' ')"
    $proc = Start-Process -FilePath $Godot -ArgumentList $all -NoNewWindow -PassThru `
        -RedirectStandardOutput $out -RedirectStandardError $err
    $null = $proc.Handle   # nécessaire pour que ExitCode soit disponible après WaitForExit (PowerShell 5.1)
    return $proc
}

function Stop-IfRunning($proc, [string]$Name) {
    if ($null -ne $proc -and -not $proc.HasExited) {
        try { $proc.Kill() } catch { Write-Host "Arrêt forcé de $Name impossible : $_" }
        Write-Host "$Name arrêté (délai dépassé)"
    }
}

# Le cache d'import (.godot/) n'existe pas dans un worktree neuf.
if (-not (Test-Path -LiteralPath (Join-Path $Root '.godot'))) {
    Write-Host "--- import (cache .godot absent)"
    $imp = Start-Process -FilePath $Godot -ArgumentList @('--headless', '--path', "`"$Root`"", '--import') -NoNewWindow -PassThru -Wait
    if ($imp.ExitCode -ne 0) { Write-Host "ÉCHEC import (code $($imp.ExitCode))"; exit 1 }
}

$started = Get-Date
$readyFile = Join-Path $LogDir "server.ready.$RunId.txt"
if (Test-Path -LiteralPath $readyFile) { Remove-Item -LiteralPath $readyFile -Force }

$server = Start-Godot 'server' @('--autotest', '--role=server', "--mp-port=$Port", "--ready-file=`"$readyFile`"",
    "--profile=mpsrv_$RunId", "--timeout=$TimeoutSec")

# Attente du port d'écoute (le serveur charge le monde puis écrit le fichier).
$listenPort = 0
$deadline = (Get-Date).AddSeconds(60)
while ((Get-Date) -lt $deadline -and -not $server.HasExited) {
    if (Test-Path -LiteralPath $readyFile) {
        $txt = (Get-Content -LiteralPath $readyFile -Raw -ErrorAction SilentlyContinue)
        if ($txt -and $txt.Trim() -match '^\d+$') { $listenPort = [int]$txt.Trim(); break }
    }
    Start-Sleep -Milliseconds 200
}
if ($listenPort -le 0) {
    Stop-IfRunning $server 'server'
    Write-Host "ÉCHEC : le serveur n'a pas annoncé de port d'écoute (journal : $(Join-Path $LogDir 'server.log'))"
    exit 1
}
Write-Host "--- serveur à l'écoute sur le port $listenPort"

$client = Start-Godot 'client' @('--autotest', '--role=client', "--mp-port=$listenPort", "--profile=mpcli_$RunId",
    "--timeout=$TimeoutSec")

$waitMs = ($TimeoutSec + 30) * 1000
$serverDone = $server.WaitForExit($waitMs)
$clientDone = $client.WaitForExit(15000)
Stop-IfRunning $server 'server'
Stop-IfRunning $client 'client'
if ($serverDone) { $server.WaitForExit() }
if ($clientDone) { $client.WaitForExit() }
if (Test-Path -LiteralPath $readyFile) { Remove-Item -LiteralPath $readyFile -Force }

$ok = $true
$serverLog = Join-Path $LogDir 'server.log'
$clientLog = Join-Path $LogDir 'client.log'
foreach ($pair in @(@('server', $server, $serverDone, $serverLog, 'MP_SERVER'), @('client', $client, $clientDone, $clientLog, 'MP_CLIENT'))) {
    $name, $proc, $done, $log, $tag = $pair
    if (Test-Path -LiteralPath $log) {
        Get-Content -LiteralPath $log -Encoding UTF8 | Where-Object { $_ -match "^$tag (CHECK|INFO|RÉSUMÉ|PASS|FAIL|DONE|TIMEOUT|LISTENING)" } | ForEach-Object { Write-Host $_ }
    } else {
        Write-Host "ÉCHEC $name : journal absent ($log)"
        $ok = $false
        continue
    }
    if (-not $done) { Write-Host "ÉCHEC $name : délai dépassé"; $ok = $false; continue }
    $code = $proc.ExitCode
    $errors = @(Get-LogErrors $log)
    if ($code -ne 0 -or $errors.Count -gt 0) {
        Write-Host "ÉCHEC $name : code de sortie $code, $($errors.Count) ligne(s) d'erreur dans le journal"
        $errors | Select-Object -First 40 | ForEach-Object { Write-Host "  $_" }
        $ok = $false
    } else {
        Write-Host "OK $name (code 0, journal propre)"
    }
}
$text = [System.IO.File]::ReadAllText($serverLog, [System.Text.Encoding]::UTF8)
if (-not $text.Contains('MP_SERVER PASS')) { Write-Host "ÉCHEC : le serveur n'annonce pas PASS"; $ok = $false }
if ((Test-Path -LiteralPath $clientLog) -and -not ([System.IO.File]::ReadAllText($clientLog, [System.Text.Encoding]::UTF8)).Contains('MP_CLIENT DONE')) {
    Write-Host "ÉCHEC : le client n'annonce pas DONE"; $ok = $false
}

$elapsed = [int]((Get-Date) - $started).TotalSeconds
if ($ok) {
    Write-Host "=== mp_test : TOUT EST VERT ($elapsed s, port $listenPort) ==="
    exit 0
}
Write-Host "=== mp_test : ÉCHEC ($elapsed s ; journaux dans $LogDir) ==="
exit 1
