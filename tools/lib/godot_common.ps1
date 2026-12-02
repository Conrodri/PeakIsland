# Rôle : fonctions communes des scripts PowerShell qui lancent Godot (tools/verify.ps1, tools/mp_test.ps1,
# tools/assets/check_glb.ps1) : localisation du binaire, lancement journalisé, lecture des erreurs d'un journal.
# Exécution : chargé par dot-sourcing (`. (Join-Path $PSScriptRoot 'lib\godot_common.ps1')` ; depuis tools/assets :
# `'..\lib\godot_common.ps1'`), jamais lancé seul. Windows PowerShell 5.1+.
# Marqueurs : ExpectBegin / ExpectEnd doivent rester identiques à TestCase.EXPECT_BEGIN / EXPECT_END
# (tests/test_case.gd) : les lignes d'erreur situées entre les deux sont attendues et ignorées.

$ExpectBegin = '>>> ERREURS ATTENDUES : début'
$ExpectEnd = '>>> ERREURS ATTENDUES : fin'
# Motifs qui font échouer une étape lorsqu'ils apparaissent dans un journal (hors blocs d'erreurs attendues).
$ErrorPatterns = @('SCRIPT ERROR', 'Parse Error', 'ERROR:')

# Binaire Godot : variable d'environnement GODOT si définie, sinon l'emplacement connu de ce poste.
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
        foreach ($p in $ErrorPatterns) {
            if ($line.Contains($p)) { $found += ("{0}:{1}: {2}" -f (Split-Path $Path -Leaf), $n, $line.Trim()); break }
        }
    }
    return $found
}

# Lance Godot en tâche de fond, sans fenêtre, avec journal --log-file et sorties dans <LogDir>\<Name>.{log,stdout.txt,stderr.txt}
# (effacés avant). GodotArgs : arguments après --headless --path <Root> --log-file <journal>. Renvoie le processus.
function Start-GodotLogged([string]$Godot, [string]$Root, [string]$LogDir, [string]$Name, [string[]]$GodotArgs) {
    $log = Join-Path $LogDir "$Name.log"
    $out = Join-Path $LogDir "$Name.stdout.txt"
    $err = Join-Path $LogDir "$Name.stderr.txt"
    foreach ($f in @($log, $out, $err)) { if (Test-Path -LiteralPath $f) { Remove-Item -LiteralPath $f -Force } }
    $all = @('--headless', '--path', "`"$Root`"", '--log-file', "`"$log`"") + $GodotArgs
    Write-Host "--- $Name : godot $($all -join ' ')"
    $proc = Start-Process -FilePath $Godot -ArgumentList $all -NoNewWindow -PassThru `
        -RedirectStandardOutput $out -RedirectStandardError $err
    $null = $proc.Handle   # nécessaire pour que ExitCode soit disponible après WaitForExit (PowerShell 5.1)
    return $proc
}
