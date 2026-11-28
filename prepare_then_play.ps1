param(
    [string]$GameDir = 'D:\Games\GTA6',
    [int]$MaxPrepareMinutes = 120
)

$ErrorActionPreference = 'Stop'

$launcherDir = Join-Path $PSScriptRoot 'OldWolf'
$exe = Join-Path $launcherDir 'victory\victory.exe'
$workDir = Join-Path $launcherDir 'victory'
$cacheDir = Join-Path $env:LOCALAPPDATA 'OldWolf\cache'
$logsDir = Join-Path $env:LOCALAPPDATA 'OldWolf\logs'
$runLog = Join-Path $logsDir 'play_direct_run.log'
$errLog = Join-Path $logsDir 'play_direct_err.log'
$statusFile = Join-Path $PSScriptRoot 'play_status.txt'
$skipFile = Join-Path $launcherDir 'rx580\amd_skip.txt'

New-Item -ItemType Directory -Path $logsDir -Force | Out-Null

function Write-Status([string]$text) {
    $line = '[{0}] {1}' -f (Get-Date -Format 'HH:mm:ss'), $text
    Set-Content -LiteralPath $statusFile -Value $line -Encoding ASCII
    Write-Host $line
}

Write-Status 'Waiting for shader preparation (translate --cache) to finish...'
$deadline = (Get-Date).AddMinutes($MaxPrepareMinutes)
$prepareTimedOut = $false
while ($true) {
    $tr = @(Get-CimInstance Win32_Process -Filter "Name='victory.exe'" | Where-Object { $_.CommandLine -like '*translate*' })
    if ($tr.Count -eq 0) { break }
    if ((Get-Date) -gt $deadline) { $prepareTimedOut = $true; break }
    Start-Sleep -Seconds 15
}

$shaderCount = @(Get-ChildItem (Join-Path $cacheDir 'shaders') -Recurse -File -ErrorAction SilentlyContinue).Count
if ($prepareTimedOut) {
    Write-Status "Prepare timeout reached ($shaderCount shaders cached). Starting anyway."
} else {
    Write-Status "Prepare finished. Shader files in cache: $shaderCount."
}

# Reproduce LaunchPlanBuilder.BuildPlayPlan (Rx580Main, basic mode, Series S, Performance/FSR ultra).
Get-ChildItem Env: | Where-Object { $_.Name -like 'VICTORY_*' } | Remove-Item -ErrorAction SilentlyContinue
$env:VICTORY_CACHE_DIR = $cacheDir
$env:VICTORY_SHADER_LOOP_LIMIT = '256'
$env:VICTORY_WAVE32_HALVES = '1'
$env:VICTORY_MESH_POOL_MB = '4'
$env:VICTORY_MESH_INDIRECT_MB = '4'
$env:VICTORY_TEXTURE_MIP_DROP = '3'
$env:VICTORY_GI_STANDIN = '1'
$env:VICTORY_GI_STANDIN_SKIP = '1'
$env:VICTORY_SKIP_MOVIES = '1'
$env:VICTORY_ROOT_VIEW_LENIENT = '1'
$env:VICTORY_INDIRECT_REST = '0'
$env:VICTORY_SHOW_AFTER = '1'
$env:VICTORY_WINDOW_MAX = '1280x720'
$env:VICTORY_SWAPCHAIN_MAX = '1280x720'
$env:VICTORY_SPARE_LISTS = '64'
$env:VICTORY_ALLOCATOR_RENEW_EVERY = '32'
$env:VICTORY_THIN = '0'
$env:VICTORY_FRAME_GEN = '0'
$env:VICTORY_OVERLAY = 'hidden'
$env:VICTORY_PATCH = '0x28d0d60=31c0c3:ffc9f7c1f7ffffff0f94c0c3'
$env:VICTORY_LIVE_FILE = Join-Path $launcherDir 'rx580\live.txt'
$env:VICTORY_FIDELITYFX_DIR = Join-Path $launcherDir 'fidelityfx'
$env:VICTORY_FSR = 'ultra-performance'
$env:VICTORY_AUDIO = 'off'
if (Test-Path $skipFile) {
    $env:VICTORY_SKIP_PIPELINES = (Get-Content -LiteralPath $skipFile -Raw).Trim()
}

$gameExe = Join-Path $GameDir 'game_scarlett_master.exe'
if (-not (Test-Path -LiteralPath $gameExe)) { throw "Game executable not found: $gameExe" }
if (-not (Test-Path -LiteralPath $exe)) { throw "Runtime not found: $exe" }

$argList = @('run', $gameExe, '--execute', '--console', 'series-s')
Write-Status ("Starting game: {0} {1}" -f $exe, ($argList -join ' '))

$p = Start-Process -FilePath $exe -ArgumentList $argList -WorkingDirectory $workDir `
    -RedirectStandardOutput $runLog -RedirectStandardError $errLog -PassThru -NoNewWindow

Write-Status "Game process started (PID $($p.Id)). Log: $runLog"
$lastFps = 'none'
$stopReason = 'game exited'
while (-not $p.HasExited) {
    $os = Get-CimInstance Win32_OperatingSystem
    $freeGb = [math]::Round($os.FreePhysicalMemory / 1MB, 2)
    $commitGb = [math]::Round(($os.TotalVirtualMemorySize - $os.FreeVirtualMemory) / 1MB, 2)
    $privGb = 0
    try { $privGb = [math]::Round($p.PrivateMemorySize64 / 1GB, 2) } catch {}
    if ($freeGb -lt 1.5 -or $privGb -gt 28 -or $commitGb -lt 2) {
        $stopReason = "RAM watchdog (private ${privGb} GB, free ${freeGb} GB, commit headroom ${commitGb} GB)"
        try { $p.Kill($true) } catch {}
        break
    }
    if (Test-Path -LiteralPath $runLog) {
        $hit = Get-Content -LiteralPath $runLog -Tail 40 -ErrorAction SilentlyContinue |
            Where-Object { $_ -match '\d+(\.\d+)?\s+fps' } | Select-Object -Last 1
        if ($hit) { $lastFps = $hit.Trim() }
    }
    Write-Status "Running. PID $($p.Id). Private ${privGb} GB. Free RAM ${freeGb} GB. Last FPS: $lastFps"
    Start-Sleep -Seconds 5
}
Write-Status "Session ended: $stopReason"
