param(
    [Parameter(Mandatory=$true)][ValidateSet('snapshot','verify')][string]$Mode,
    [string]$GameDir = 'D:\Games\GTA6',
    [string]$SnapshotPath = 'game_integrity.json'
)

$ErrorActionPreference = 'Stop'

function Get-FileFingerprint {
    param([System.IO.FileInfo]$File)
    $sampleBytes = 1048576
    $fullHash = $null
    $sampleHash = $null
    try {
        if ($File.Length -le 64MB) {
            $fullHash = (Get-FileHash -LiteralPath $File.FullName -Algorithm SHA256).Hash
        } else {
            $fs = [System.IO.File]::Open($File.FullName, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
            try {
                $buf = New-Object byte[] $sampleBytes
                $sha = [System.Security.Cryptography.SHA256]::Create()
                try {
                    $read = $fs.Read($buf, 0, $sampleBytes)
                    $sha.TransformBlock($buf, 0, $read, $buf, 0) | Out-Null
                    if ($File.Length -gt $sampleBytes) {
                        $fs.Seek(-$sampleBytes, [System.IO.SeekOrigin]::End) | Out-Null
                        $read = $fs.Read($buf, 0, $sampleBytes)
                        $sha.TransformFinalBlock($buf, 0, $read) | Out-Null
                    } else {
                        $sha.TransformFinalBlock([byte[]]::new(0), 0, 0) | Out-Null
                    }
                    $sampleHash = [System.BitConverter]::ToString($sha.Hash).Replace('-', '')
                } finally { $sha.Dispose() }
            } finally { $fs.Dispose() }
        }
    } catch {
        $fullHash = "ERROR: $($_.Exception.Message)"
    }
    return [pscustomobject]@{
        Full = $fullHash
        Sample = $sampleHash
    }
}

$entries = @()
foreach ($f in Get-ChildItem -LiteralPath $GameDir -Recurse -File -Force) {
    $rel = $f.FullName.Substring($GameDir.Length).TrimStart('\')
    $fp = Get-FileFingerprint -File $f
    $entries += [pscustomobject]@{
        Path = $rel
        Length = $f.Length
        MTimeUtc = $f.LastWriteTimeUtc.Ticks
        FullHash = $fp.Full
        SampleHash = $fp.Sample
    }
}
Write-Host "Scanned $($entries.Count) files in $GameDir"

if ($Mode -eq 'snapshot') {
    $entries | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $SnapshotPath -Encoding UTF8
    Write-Host "Baseline saved to $SnapshotPath"
} else {
    $old = Get-Content -LiteralPath $SnapshotPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $oldMap = @{}
    foreach ($e in $old) { $oldMap[$e.Path] = $e }
    $newMap = @{}
    foreach ($e in $entries) { $newMap[$e.Path] = $e }
    $diffs = @()
    foreach ($p in ($oldMap.Keys + $newMap.Keys | Sort-Object -Unique)) {
        $a = $oldMap[$p]; $b = $newMap[$p]
        if ($null -eq $a) { $diffs += "ADDED: $p ($($b.Length) bytes)"; continue }
        if ($null -eq $b) { $diffs += "REMOVED: $p"; continue }
        if ($a.Length -ne $b.Length) { $diffs += "SIZE CHANGED: $p ($($a.Length) -> $($b.Length))"; continue }
        if ($a.MTimeUtc -ne $b.MTimeUtc) { $diffs += "MTIME CHANGED: $p"; continue }
        if ($a.FullHash -ne $b.FullHash -or $a.SampleHash -ne $b.SampleHash) { $diffs += "HASH CHANGED: $p"; continue }
    }
    if ($diffs.Count -eq 0) {
        Write-Host "INTEGRITY OK: no game file changed, added or removed."
    } else {
        Write-Host "INTEGRITY DIFFERENCES ($($diffs.Count)):"
        $diffs | ForEach-Object { Write-Host $_ }
        exit 1
    }
}
