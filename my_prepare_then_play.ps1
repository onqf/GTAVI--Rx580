$ErrorActionPreference = 'Stop'

$launcherDir = Join-Path $PSScriptRoot 'OldWolf'
$exe = Join-Path $launcherDir 'victory\victory.exe'
$workDir = Join-Path $launcherDir 'victory'
$cacheDir = Join-Path $env:LOCALAPPDATA 'OldWolf\cache'
$logsDir = Join-Path $env:LOCALAPPDATA 'OldWolf\logs'
$log = Join-Path $logsDir 'warm_lowram_1job.log'
$statusFile = Join-Path $PSScriptRoot 'my_prepare_status.txt'
$gameDir = 'D:\Games\GTA6'

New-Item -ItemType Directory -Path $logsDir -Force | Out-Null

function Write-Status([string]$text) {
    $line = '[{0}] {1}' -f (Get-Date -Format 'HH:mm:ss'), $text
    Set-Content -LiteralPath $statusFile -Value $line -Encoding ASCII
    Write-Host $line
}

Get-ChildItem Env: | Where-Object { $_.Name -like 'VICTORY_*' } | Remove-Item -ErrorAction SilentlyContinue
$env:VICTORY_CACHE_DIR = $cacheDir
$env:VICTORY_SHADER_LOOP_LIMIT = '256'
$env:VICTORY_WAVE32_HALVES = '1'

Write-Status 'Starting MY Prepare: translate --cache --jobs 4 (relaxed RAM watchdog: free < 1.2 GB or private > 13 GB).'

$p = Start-Process -FilePath $exe -ArgumentList @('translate', '--cache', '--jobs', '4', $gameDir) `
    -WorkingDirectory $workDir -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru -NoNewWindow

Write-Status "Prepare process started (PID $($p.Id)). Log: $log"

while (-not $p.HasExited) {
    $os = Get-CimInstance Win32_OperatingSystem
    $freeGb = [math]::Round($os.FreePhysicalMemory / 1MB, 2)
    $privGb = 0
    try { $privGb = [math]::Round($p.PrivateMemorySize64 / 1GB, 2) } catch {}
    if ($freeGb -lt 1.2 -or $privGb -gt 12) {
        Write-Status "Prepare STOPPED by my watchdog (free ${freeGb} GB, private ${privGb} GB)."
        try { $p.Kill($true) } catch {}
        break
    }
    $n = @(Get-ChildItem (Join-Path $cacheDir 'shaders') -Recurse -File -ErrorAction SilentlyContinue).Count
    Write-Status "Prepare running. PID $($p.Id). Shaders: $n. Free RAM: ${freeGb} GB. Private: ${privGb} GB"
    Start-Sleep -Seconds 30
}

$n = @(Get-ChildItem (Join-Path $cacheDir 'shaders') -Recurse -File -ErrorAction SilentlyContinue).Count
Write-Status "Prepare ended. Shaders in cache: $n."
Write-Status 'Launching the game with the prepared cache...'
& (Join-Path $PSScriptRoot 'prepare_then_play.ps1')
