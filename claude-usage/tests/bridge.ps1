# Relay fixtures: snapshots go to a temporary folder; no Claude Code session,
# credentials or network access.
#   powershell -NoProfile -ExecutionPolicy Bypass -File claude-usage/tests/bridge.ps1
$ErrorActionPreference = 'Stop'
$bridge = Join-Path $PSScriptRoot '..\bridge.ps1'
. $bridge -FunctionsOnly
function Assert($condition, [string]$message) { if (-not $condition) { throw $message } }
function Payload($five, $week) { [pscustomobject]@{ rate_limits = [pscustomobject]@{ five_hour = $five; seven_day = $week } } }
function Window($used, $resets) { [pscustomobject]@{ used_percentage = $used; resets_at = $resets } }
$now = 1800000000

$quotas = Get-Quotas (Payload (Window 34 ($now + 9000)) (Window 68.5 ($now + 300000))).rate_limits $now
Assert ($quotas.Count -eq 2 -and $quotas.five_hour.used_percentage -eq 34 -and $quotas.seven_day.used_percentage -eq 68.5) 'Both windows'
Assert ($quotas.five_hour.received_at -eq $now) 'Receipt time'
foreach ($bad in @($true, '34', -1, 101, [double]::NaN, $null)) {
    Assert ((Get-Quotas (Payload (Window $bad ($now + 9000)) $null).rate_limits $now).Count -eq 0) "Invalid percentage: $bad"
}
foreach ($bad in @($now, ($now - 1), ($now + 691201), 'soon', $null)) {
    Assert ((Get-Quotas (Payload (Window 34 $bad) $null).rate_limits $now).Count -eq 0) "Invalid reset: $bad"
}
Assert ((Get-Quotas $null $now).Count -eq 0) 'No rate limits'
Assert ((Get-Quotas 'text' $now).Count -eq 0) 'Rate limits of another type'

$temp = Join-Path ([IO.Path]::GetTempPath()) "illium-claude-usage-test-$([guid]::NewGuid().ToString('N'))"
$cache = Join-Path $temp 'with space\snapshot.json'
function Stored { [IO.File]::ReadAllText($cache) | ConvertFrom-Json }
try {
    $five = Window 34 ($now + 9000)
    $week = Window 68 ($now + 300000)
    Assert (Publish-Quotas $cache (Payload $five $week) $now) 'First reading is written'
    $snapshot = Stored
    Assert ($snapshot.schema -eq 1 -and $snapshot.source -eq 'claude-code-statusline') 'Snapshot header'
    Assert ($snapshot.windows.five_hour.used_percentage -eq 34 -and $snapshot.windows.seven_day.resets_at -eq $now + 300000) 'Snapshot windows'
    Assert ([IO.File]::ReadAllBytes($cache)[0] -eq 0x7B) 'No byte order mark'

    Assert (-not (Publish-Quotas $cache (Payload $five $week) ($now + 30))) 'Same reading within a minute is not rewritten'
    Assert (Publish-Quotas $cache (Payload $five $week) ($now + 60)) 'Same reading is confirmed after a minute'
    Assert ((Stored).windows.five_hour.received_at -eq $now + 60) 'Confirmed receipt time'

    Assert (Publish-Quotas $cache (Payload (Window 35 ($now + 9000)) $null) ($now + 70)) 'A changed reading is written at once'
    $snapshot = Stored
    Assert ($snapshot.windows.five_hour.used_percentage -eq 35 -and $snapshot.windows.five_hour.received_at -eq $now + 70) 'Changed window'
    Assert ($snapshot.windows.seven_day.received_at -eq $now + 60) 'The other window keeps its receipt time'

    Assert (-not (Publish-Quotas $cache (Payload $null $null) ($now + 80))) 'A session without limits writes nothing'
    Assert (-not (Publish-Quotas $cache ([pscustomobject]@{}) ($now + 80))) 'A payload without rate limits writes nothing'
    Assert ((Stored).windows.five_hour.used_percentage -eq 35) 'Previous reading survives'

    Assert (Publish-Quotas $cache (Payload $null (Window 70 ($now + 300000))) ($now + 9100)) 'Weekly alone'
    Assert ($null -eq (Stored).windows.five_hour) 'An expired window is dropped'

    [IO.File]::WriteAllText($cache, 'not json')
    Assert (Publish-Quotas $cache (Payload $five $week) $now) 'A damaged snapshot is replaced'
    Assert ((Stored).windows.five_hour.used_percentage -eq 34) 'Replaced snapshot'
    Assert (@(Get-ChildItem -LiteralPath (Split-Path $cache) -Force).Count -eq 1) 'No temporary file left'

    # Whole script: the delegate receives the input and owns stdout and the exit code.
    Remove-Item -LiteralPath $cache
    $resets = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() + 9000
    $json = '{"cwd":"C:\\dev","rate_limits":{"five_hour":{"used_percentage":12,"resets_at":' + $resets + '}}}'
    $output = $json | powershell -NoProfile -ExecutionPolicy Bypass -File $bridge -Cache $cache -Delegate 'findstr /c:rate_limits & exit 7'
    Assert ($LASTEXITCODE -eq 7) 'Delegate exit status'
    Assert ("$output" -eq $json) 'Delegate output'
    Assert ((Stored).windows.five_hour.used_percentage -eq 12) 'Script publishes the snapshot'
    $output = 'not json' | powershell -NoProfile -ExecutionPolicy Bypass -File $bridge -Cache $cache -Delegate 'findstr not'
    Assert ($LASTEXITCODE -eq 0 -and "$output" -eq 'not json') 'A bad payload still reaches the delegate'
    $output = $json | powershell -NoProfile -ExecutionPolicy Bypass -File $bridge -Cache $cache
    Assert ($LASTEXITCODE -eq 0 -and -not $output) 'No delegate, no output'
}
finally { if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Recurse -Force } }
Write-Output 'Claude relay fixtures passed (no credentials or network access).'
