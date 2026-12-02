# Claude Code statusline relay: publishes the 5-hour and weekly quota fields
# for the applet, then hands the untouched input to the statusline command it
# replaced in Claude Code's settings.json:
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File bridge.ps1 [-Delegate "<command>"]
param([string]$Delegate = '', [string]$Cache = '', [switch]$FunctionsOnly)
$ErrorActionPreference = 'Stop'

function Test-Number($value) {
    if ($value -isnot [int] -and $value -isnot [long] -and $value -isnot [double] -and $value -isnot [decimal]) { return $false }
    return -not ([double]::IsNaN($value) -or [double]::IsInfinity($value))
}

function Get-Quotas($limits, [long]$now) {
    $result = [ordered]@{}
    foreach ($key in 'five_hour', 'seven_day') {
        $item = $limits.$key
        if ($null -eq $item) { continue }
        $used = $item.used_percentage
        $resets = $item.resets_at
        if (-not (Test-Number $used) -or $used -lt 0 -or $used -gt 100) { continue }
        if (-not (Test-Number $resets) -or $resets -le $now -or $resets -gt $now + 691200) { continue }
        $result[$key] = [ordered]@{ used_percentage = $used; resets_at = [long]$resets; received_at = $now }
    }
    return $result
}

# The windows to store, or nothing when the snapshot is already up to date.
function Merge-Quotas($old, $incoming, [long]$now) {
    $previous = [ordered]@{}
    if ($null -ne $old -and $old.schema -eq 1) {
        $valid = Get-Quotas $old.windows $now
        foreach ($key in @($valid.Keys)) {
            $received = $old.windows.$key.received_at
            if (-not (Test-Number $received) -or $received -lt 0 -or $received -gt $now) { continue }
            # Stored receipt times are kept: an old reading must not look fresh.
            $valid[$key].received_at = [long]$received
            $previous[$key] = $valid[$key]
        }
    }
    $current = [ordered]@{}
    $changed = $false
    foreach ($key in 'five_hour', 'seven_day') {
        $new = $incoming[$key]
        $kept = $previous[$key]
        if ($null -eq $new) {
            if ($null -ne $kept) { $current[$key] = $kept }
            continue
        }
        # Claude Code resends the same reading on every refresh.
        $same = $null -ne $kept -and $kept.used_percentage -eq $new.used_percentage -and $kept.resets_at -eq $new.resets_at
        if ($same -and $now - $kept.received_at -lt 60) { $current[$key] = $kept }
        else { $current[$key] = $new; $changed = $true }
    }
    if ($changed) { return $current }
}

function Publish-Quotas([string]$path, $payload, [long]$now) {
    $incoming = Get-Quotas $payload.rate_limits $now
    # A new or idle session must not erase another session's valid reading.
    if ($incoming.Count -eq 0) { return $false }
    $directory = Split-Path $path
    New-Item -ItemType Directory -Path $directory -Force | Out-Null
    $mutex = New-Object Threading.Mutex($false, 'Local\IlliumClaudeUsageSnapshot')
    $owned = $false
    try {
        try { $owned = $mutex.WaitOne(2000) } catch [Threading.AbandonedMutexException] { $owned = $true }
        if (-not $owned) { return $false }
        $old = $null
        try { if ((Get-Item -LiteralPath $path).Length -le 8192) { $old = [IO.File]::ReadAllText($path) | ConvertFrom-Json } } catch { }
        $windows = Merge-Quotas $old $incoming $now
        if ($null -eq $windows) { return $false }
        $json = [ordered]@{ schema = 1; source = 'claude-code-statusline'; windows = $windows } | ConvertTo-Json -Compress -Depth 4
        $temporary = Join-Path $directory ".quota-$([guid]::NewGuid().ToString('N'))"
        try {
            [IO.File]::WriteAllText($temporary, $json, (New-Object Text.UTF8Encoding($false)))
            if (Test-Path -LiteralPath $path) { [IO.File]::Replace($temporary, $path, [NullString]::Value) }
            else { [IO.File]::Move($temporary, $path) }
        }
        finally { if (Test-Path -LiteralPath $temporary) { Remove-Item -LiteralPath $temporary -Force } }
        return $true
    }
    finally {
        if ($owned) { $mutex.ReleaseMutex() }
        $mutex.Dispose()
    }
}

if ($FunctionsOnly) { return }
# Bytes, not text: the delegate must receive exactly what Claude Code sent.
$buffer = New-Object IO.MemoryStream
[Console]::OpenStandardInput().CopyTo($buffer)
$bytes = $buffer.ToArray()
# A relay failure must never break the statusline it wraps.
try {
    if ($bytes.Length -le 1MB) {
        if (-not $Cache) { $Cache = Join-Path $env:LOCALAPPDATA 'Illium\cache\claude-usage\snapshot.json' }
        $payload = [Text.Encoding]::UTF8.GetString($bytes) | ConvertFrom-Json
        Publish-Quotas $Cache $payload ([DateTimeOffset]::UtcNow.ToUnixTimeSeconds()) | Out-Null
    }
}
catch { }
if ($Delegate) {
    $start = New-Object Diagnostics.ProcessStartInfo
    $start.FileName = $env:ComSpec
    $start.Arguments = "/d /s /c `"$Delegate`""
    $start.UseShellExecute = $false
    $start.RedirectStandardInput = $true
    $process = [Diagnostics.Process]::Start($start)
    $process.StandardInput.BaseStream.Write($bytes, 0, $bytes.Length)
    $process.StandardInput.Close()
    $process.WaitForExit()
    exit $process.ExitCode
}
