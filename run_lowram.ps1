$ErrorActionPreference = 'Stop'

$launcherDir = Join-Path $PSScriptRoot 'OldWolf'
$exe = Join-Path $launcherDir 'victory\victory.exe'
$workDir = Join-Path $launcherDir 'victory'
$cacheDir = Join-Path $env:LOCALAPPDATA 'OldWolf\cache'
$logsDir = Join-Path $env:LOCALAPPDATA 'OldWolf\logs'
$runLog = Join-Path $logsDir 'play_lowram_run.log'
$errLog = Join-Path $logsDir 'play_lowram_err.log'
$statusFile = Join-Path $PSScriptRoot 'play_lowram_status.txt'
$liveFile = Join-Path $launcherDir 'rx580\live_lowram.txt'
$gameDir = 'D:\Games\GTA6'
$gameExe = Join-Path $gameDir 'game_scarlett_master.exe'

New-Item -ItemType Directory -Path $logsDir -Force | Out-Null
if (-not (Test-Path -LiteralPath $gameExe)) { throw "Game not found: $gameExe" }
if (-not (Test-Path -LiteralPath $liveFile)) { throw "Live profile not found: $liveFile" }

function Write-Status([string]$text) {
    $line = '[{0}] {1}' -f (Get-Date -Format 'HH:mm:ss'), $text
    Set-Content -LiteralPath $statusFile -Value $line -Encoding ASCII
    Write-Host $line
}

# Clear every inherited VICTORY_* var, then build the LOW-RAM plan.
Get-ChildItem Env: | Where-Object { $_.Name -like 'VICTORY_*' } | Remove-Item -ErrorAction SilentlyContinue
$env:VICTORY_CACHE_DIR = $cacheDir
$env:VICTORY_LIVE_FILE = $liveFile
$env:VICTORY_WINDOW_MAX = '960x540'
$env:VICTORY_SWAPCHAIN_MAX = '960x540'
$env:VICTORY_FSR = 'ultra-performance'
$env:VICTORY_FIDELITYFX_DIR = Join-Path $launcherDir 'fidelityfx'
$env:VICTORY_AUDIO = 'off'
$env:VICTORY_SHADER_LOOP_LIMIT = '256'
$env:VICTORY_WAVE32_HALVES = '1'
$env:VICTORY_MESH_POOL_MB = '2'
$env:VICTORY_MESH_INDIRECT_MB = '2'
$env:VICTORY_TEXTURE_MIP_DROP = '4'
$env:VICTORY_SPARE_LISTS = '32'
$env:VICTORY_ALLOCATOR_RENEW_EVERY = '16'
$env:VICTORY_CARD_BUFFERS_MIN_KB = '16'
$env:VICTORY_LEVELS_ON_DEMAND = '1'
$env:VICTORY_TEXTURE_NO_WAIT = '1'
$env:VICTORY_MAP_THREADS = '1'
$env:VICTORY_THIN = '1'
$env:VICTORY_GI_STANDIN = '1'
$env:VICTORY_GI_STANDIN_SKIP = '1'
$env:VICTORY_SKIP_MOVIES = '1'
$env:VICTORY_ROOT_VIEW_LENIENT = '1'
$env:VICTORY_INDIRECT_REST = '0'
$env:VICTORY_SHOW_AFTER = '1'
$env:VICTORY_FRAME_GEN = '0'
$env:VICTORY_OVERLAY = 'hidden'
$env:VICTORY_PATCH = '0x28d0d60=31c0c3:ffc9f7c1f7ffffff0f94c0c3'
$skipFile = Join-Path $launcherDir 'rx580\amd_skip.txt'
if (Test-Path $skipFile) { $env:VICTORY_SKIP_PIPELINES = (Get-Content -LiteralPath $skipFile -Raw).Trim() }

Write-Status 'Launching LOW-RAM profile (960x540, FSR ultra, tex_cap=128, mip drop 4, levels on demand, pools minimal).'

$argsList = @('run', $gameExe, '--execute', '--console', 'series-s')
$p = Start-Process -FilePath $exe -ArgumentList $argsList -WorkingDirectory $workDir `
    -RedirectStandardOutput $runLog -RedirectStandardError $errLog -PassThru -NoNewWindow
Write-Status "Game started (PID $($p.Id)). Log: $runLog"

$lastLine = ''
while (-not $p.HasExited) {
    $os = Get-CimInstance Win32_OperatingSystem
    $freeGb = [math]::Round($os.FreePhysicalMemory / 1MB, 2)
    $commitGb = [math]::Round(($os.TotalVirtualMemorySize - $os.FreeVirtualMemory) / 1MB, 2)
    if ($freeGb -lt 1.5 -or $commitGb -lt 2) {
        Write-Status "RAM watchdog (free ${freeGb} GB, commit headroom ${commitGb} GB). Stopping."
        try { $p.Kill($true) } catch {}
        break
    }
    if (Test-Path -LiteralPath $runLog) {
        $hit = Get-Content -LiteralPath $runLog -Tail 30 -ErrorAction SilentlyContinue |
            Where-Object { $_ -match 'fps|shader|pipeline|crash|error' } | Select-Object -Last 1
        if ($hit) { $lastLine = $hit.Trim() }
    }
    Write-Status "Running PID $($p.Id). Free RAM ${freeGb} GB. $lastLine"
    Start-Sleep -Seconds 5
}
Write-Status 'Session ended.'
