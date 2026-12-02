# Installs one applet of the collection into the Illium configuration, from
# Windows:
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File install.ps1 todo
#
# The bar is backed up first, the applet folder is published complete before
# the bar refers to it, and an existing installation is never overwritten
# (calendar-agenda alone updates in place and keeps its manifest).
param(
    [string]$Applet = '',
    [string]$ConfigHome = '',
    # Built provider executable, for the applets that have one.
    [string]$Provider = '',
    [string]$BackupRoot = '',
    [switch]$FunctionsOnly
)
$ErrorActionPreference = 'Stop'

function Add-Before([string[]]$modules, [string]$name, [string]$anchor) {
    $at = [Array]::IndexOf($modules, $anchor)
    if ($at -lt 0) { $at = $modules.Count }
    return , (@($modules | Select-Object -First $at) + $name + @($modules | Select-Object -Skip $at))
}
function Get-Section($sections, [string]$key) {
    if ($sections[$key] -isnot [array]) { throw "Automatic installation requires a single-line $key array of module names in bar.toml; add the applet by hand" }
    return , $sections[$key]
}
# A list read on purpose belongs behind the drawer chevron when there is one.
function Add-ToDrawer($sections, [string]$name, [scriptblock]$otherwise) {
    if ($null -ne $sections['drawer']) { return @{ drawer = @($name) + (Get-Section $sections 'drawer') } }
    return @{ right = (& $otherwise (Get-Section $sections 'right')) }
}

# Bar: receives the parsed left/center/right/drawer arrays and returns the
# arrays to rewrite.
$script:Applets = @{
    'todo' = @{
        Files = 'applet.toml', 'view.slint', 'icon.svg', 'check.svg', 'plus.svg', 'trash.svg', 'copy.svg', 'todo.ps1', 'README.md'
        Bar   = { param($s) Add-ToDrawer $s 'todo' { param($right) Add-Before $right 'todo' 'claude-usage' } }
    }
    'claude-usage' = @{
        Files = 'applet.toml', 'view.slint', 'icon.svg', 'claude-usage.ps1', 'bridge.ps1', 'README.md', 'ICON-SOURCE.md', 'ICON-LICENSE.md'
        Bar   = { param($s) Add-ToDrawer $s 'claude-usage' { param($right) , ($right + 'claude-usage') } }
    }
    'dictate' = @{
        Files = 'applet.toml', 'view.slint', 'icon.svg', 'icon-off.svg', 'dictate.ps1', 'README.md'
        Bar   = { param($s) @{ right = (Add-Before (Get-Section $s 'right') 'dictate' 'wifi') } }
    }
    'time-tracker' = @{
        Files = 'applet.toml', 'view.slint', 'icon.svg', 'icon-on.svg', 'time-tracker.ps1', 'report.html', 'README.md'
        # A switch used several times a day stays visible, right after the chevron.
        Bar   = { param($s)
            $right = Get-Section $s 'right'
            $at = [Array]::IndexOf($right, 'drawer') + 1
            @{ right = @($right | Select-Object -First $at) + 'time-tracker' + @($right | Select-Object -Skip $at) }
        }
    }
    'calendar-agenda' = @{
        Files  = 'applet.toml', 'icon.svg', 'refresh.svg', 'view.slint', 'agenda.ps1', 'lib.ps1', 'worker.ps1', 'connectors\outlook.ps1', 'README.md'
        Bar    = { param($s) @{ right = (Add-Before (Get-Section $s 'right') 'calendar-agenda' 'wifi') } }
        # applet.toml holds user settings (clock attachment, size, interval).
        Update = $true
    }
    'solaris' = @{
        Files    = 'applet.toml', 'view.slint', 'icon.svg', 'README.md'
        Bar      = { param($s) Add-ToDrawer $s 'solaris' { param($right) , ($right + 'solaris') } }
        Provider = 'provider', 'solaris-applet.exe'
    }
    'illigotchi' = @{
        Files    = 'applet.toml', 'view.slint', 'sprites.slint', 'README.md', 'LICENSE', 'SOURCES.md', '*.png', 'assets'
        Bar      = { param($s) @{ left = (Add-Before (Get-Section $s 'left') 'illigotchi' 'workspaces') } }
        Provider = 'provider', 'illigotchi.exe'
        Legacy   = 'omagotchi'
    }
    'activity-monitor' = @{
        Files    = 'applet.toml', 'view.slint', 'icon.svg', 'README.md', 'LICENSE'
        # Takes the place of the first cpu/memory module and removes the others.
        Bar      = { param($s)
            $changed = @{}
            $placed = $false
            foreach ($key in 'left', 'center', 'right') {
                if ($s[$key] -isnot [array] -or -not ($s[$key] | Where-Object { $_ -in 'cpu', 'memory' })) { continue }
                $changed[$key] = @(foreach ($module in $s[$key]) {
                        if ($module -notin 'cpu', 'memory') { $module }
                        elseif (-not $placed) { $placed = $true; 'activity-monitor' }
                    })
            }
            if (-not $placed) { throw 'No single-line cpu or memory entry to replace in bar.toml; add activity-monitor by hand' }
            $changed
        }
        Provider = 'collector', 'activity-monitor.exe'
    }
}

$script:Line = '(?m)^(\ufeff?[ \t]*{0}[ \t]*=[ \t]*)(\[[^\]\r\n]*\])'
$script:Names = '^\[\s*(?:"[A-Za-z0-9_.-]+"\s*(?:,\s*"[A-Za-z0-9_.-]+"\s*)*,?\s*)?\]$'

# Each bar section as an array of names, $null when absent, or 'complex'
# when it is not a single line of plain names and cannot be rewritten safely.
function Read-BarSections([string]$text) {
    $sections = @{}
    foreach ($key in 'left', 'center', 'right', 'drawer') {
        $declared = [regex]::Matches($text, "(?m)^\ufeff?[ \t]*$key[ \t]*=").Count
        $found = [regex]::Matches($text, ($script:Line -f $key))
        if ($declared -eq 0) { $sections[$key] = $null }
        elseif ($declared -eq 1 -and $found.Count -eq 1 -and $found[0].Groups[2].Value -match $script:Names) {
            $sections[$key] = @([regex]::Matches($found[0].Groups[2].Value, '"([^"]+)"') | ForEach-Object { $_.Groups[1].Value })
        }
        else { $sections[$key] = 'complex' }
    }
    return $sections
}

function Get-PatchedBar([string]$text, [string]$name) {
    $spec = $script:Applets[$name]
    $quoted = "[`"']" + [regex]::Escape($name) + "[`"']"
    if ($text -match $quoted) {
        if ($spec.Update) { return $text }
        throw "$name is already referenced by bar.toml"
    }
    if ($spec.Legacy -and $text -match ("[`"']" + $spec.Legacy + "[`"']")) { throw "The old $($spec.Legacy) name is in bar.toml; migrate it first (see the applet README)" }
    $changes = & $spec.Bar (Read-BarSections $text)
    foreach ($key in $changes.Keys) {
        $array = '[' + ((@($changes[$key]) | ForEach-Object { '"' + $_ + '"' }) -join ', ') + ']'
        $text = [regex]::Replace($text, ($script:Line -f $key), { param($m) $m.Groups[1].Value + $array })
    }
    return $text
}

function Read-Executable([string]$path) {
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Provider not found: $path. Build it first (see the applet README) or pass -Provider" }
    if ((Get-Item -LiteralPath $path).Length -gt 32MB) { throw 'Provider exceeds 32 MiB' }
    $image = [IO.File]::ReadAllBytes($path)
    if ($image.Length -lt 64 -or $image[0] -ne 0x4D -or $image[1] -ne 0x5A) { throw 'Provider is not a Windows executable' }
    $at = [BitConverter]::ToInt32($image, 0x3c)
    if ($at -lt 0 -or $at + 6 -gt $image.Length -or [BitConverter]::ToString($image, $at, 6) -ne '50-45-00-00-64-86') { throw 'Expected an x86-64 Windows PE executable' }
    return , $image
}

function Write-Atomic([string]$path, [byte[]]$bytes) {
    $temporary = "$path.install-$([guid]::NewGuid().ToString('N'))"
    try {
        [IO.File]::WriteAllBytes($temporary, $bytes)
        [IO.File]::Replace($temporary, $path, [NullString]::Value)
    }
    finally { if (Test-Path -LiteralPath $temporary) { Remove-Item -LiteralPath $temporary -Force } }
}

function Same-Bytes([byte[]]$a, [byte[]]$b) { return [Convert]::ToBase64String($a) -ceq [Convert]::ToBase64String($b) }

function Install-Applet([string]$name, [string]$source, [string]$config, [string]$provider, [string]$backupRoot) {
    $spec = $script:Applets[$name]
    if (-not $spec) { throw "Unknown applet '$name'. Available: $(($script:Applets.Keys | Sort-Object) -join ', ')" }
    $config = [IO.Path]::GetFullPath($config)
    $bar = Join-Path $config 'bar.toml'
    $target = Join-Path $config "applets\$name"
    if (-not (Test-Path -LiteralPath $bar -PathType Leaf)) { throw "bar.toml not found in $config; start Illium once or pass -ConfigHome" }
    $existed = Test-Path -LiteralPath $target
    if ($existed -and -not $spec.Update) { throw 'An applet installation already exists; refusing to overwrite it' }
    if ($spec.Legacy -and (Test-Path -LiteralPath (Join-Path $config "applets\$($spec.Legacy)"))) { throw "An old $($spec.Legacy) installation exists; migrate it with Illium stopped (see the applet README)" }

    $utf8 = New-Object Text.UTF8Encoding($false)
    $original = [IO.File]::ReadAllBytes($bar)
    $planned = $utf8.GetBytes((Get-PatchedBar $utf8.GetString($original) $name))
    $image = $null
    if ($spec.Provider) {
        if (-not $provider) {
            $provider = 'target\x86_64-pc-windows-msvc\release', 'target\release' |
                ForEach-Object { Join-Path $source (Join-Path $spec.Provider[0] (Join-Path $_ $spec.Provider[1])) } |
                Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
            if (-not $provider) { throw "Build the provider first (see $name\README.md) or pass -Provider" }
        }
        $image = Read-Executable $provider
    }

    # Staged beside, not inside, the configuration directory Illium watches.
    $stage = Join-Path (Split-Path $config -Parent) ".$name-install-$([guid]::NewGuid().ToString('N'))"
    $previous = "$stage-previous"
    $published = $false; $written = $false; $moved = $false
    try {
        if ($existed) { Copy-Item -LiteralPath $target -Destination $stage -Recurse }
        else { New-Item -ItemType Directory -Path $stage | Out-Null }
        $kept = Join-Path $target 'applet.toml'
        foreach ($entry in $spec.Files) {
            if ($existed -and $entry -eq 'applet.toml' -and (Test-Path -LiteralPath $kept)) { continue }
            $destination = Join-Path $stage (Split-Path $entry)
            New-Item -ItemType Directory -Path $destination -Force | Out-Null
            Copy-Item -Path (Join-Path $source $entry) -Destination $destination -Recurse -Force
        }
        if ($image) {
            $program = (Join-Path $target $spec.Provider[1]).Replace('\', '\\')
            $manifest = Join-Path $stage 'applet.toml'
            $text = [IO.File]::ReadAllText($manifest)
            if ([regex]::Matches($text, '(?m)^command = .*$').Count -ne 1) { throw 'Invalid provider manifest' }
            $text = [regex]::Replace($text, '(?m)^command = [^\r\n]*', { param($m) "command = [`"$program`"]" })
            [IO.File]::WriteAllText($manifest, $text, $utf8)
            [IO.File]::WriteAllBytes((Join-Path $stage $spec.Provider[1]), $image)
        }
        if ($existed -and (Same-Bytes $original $planned)) {
            $differs = Get-ChildItem -LiteralPath $stage -Recurse -File | Where-Object {
                $installed = Join-Path $target $_.FullName.Substring($stage.Length + 1)
                -not (Test-Path -LiteralPath $installed) -or -not (Same-Bytes ([IO.File]::ReadAllBytes($_.FullName)) ([IO.File]::ReadAllBytes($installed)))
            }
            if (-not $differs) { return @{ applet = $target; unchanged = $true } }
        }

        $backup = Join-Path $backupRoot "$name-$(Get-Date -Format 'yyyyMMdd-HHmmss')-$([guid]::NewGuid().ToString('N').Substring(0, 8))"
        New-Item -ItemType Directory -Path $backup -Force | Out-Null
        [IO.File]::WriteAllBytes((Join-Path $backup 'bar.toml'), $original)
        if ($existed) { Copy-Item -LiteralPath $target -Destination (Join-Path $backup $name) -Recurse }

        if (-not (Same-Bytes ([IO.File]::ReadAllBytes($bar)) $original) -or (Test-Path -LiteralPath $target) -ne $existed) {
            throw 'Configuration changed during installation; review it and retry'
        }
        New-Item -ItemType Directory -Path (Split-Path $target) -Force | Out-Null
        if ($existed) { [IO.Directory]::Move($target, $previous); $moved = $true }
        [IO.Directory]::Move($stage, $target)
        $published = $true
        if (-not (Same-Bytes $original $planned)) {
            Write-Atomic $bar $planned
            $written = $true
        }
        if ($moved) { Remove-Item -LiteralPath $previous -Recurse -Force; $moved = $false }
        return @{ applet = $target; backup = $backup; unchanged = $false }
    }
    catch {
        if ($written -and (Same-Bytes ([IO.File]::ReadAllBytes($bar)) $planned)) { Write-Atomic $bar $original }
        if ($published) { Remove-Item -LiteralPath $target -Recurse -Force }
        if ($moved) { [IO.Directory]::Move($previous, $target) }
        throw
    }
    finally {
        if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
    }
}

if ($FunctionsOnly) { return }
if (-not $Applet) {
    "Usage: install.ps1 <applet> [-ConfigHome <dir>] [-Provider <exe>]"
    "Applets: $(($script:Applets.Keys | Sort-Object) -join ', ')"
    exit 2
}
if (-not $ConfigHome) { $ConfigHome = if ($env:ILLIUM_CONFIG_HOME) { $env:ILLIUM_CONFIG_HOME } else { Join-Path $env:USERPROFILE '.config\illium' } }
if (-not $BackupRoot) { $BackupRoot = Join-Path $env:LOCALAPPDATA 'Illium\applet-collection\backups' }
try {
    Install-Applet $Applet (Join-Path $PSScriptRoot $Applet) $ConfigHome $Provider $BackupRoot | ConvertTo-Json
}
catch {
    [Console]::Error.WriteLine($_.Exception.Message)
    exit 1
}
