# Installer fixtures: every applet goes into a temporary configuration; the
# real Illium configuration is never touched.
#   powershell -NoProfile -ExecutionPolicy Bypass -File tests/install.ps1
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
. (Join-Path $root 'install.ps1') -FunctionsOnly

function Assert-Equal($actual, $expected, $what) {
    if ("$actual" -cne "$expected") { throw "${what}: expected '$expected', got '$actual'" }
}
function Assert-Throws([scriptblock]$block, $what) {
    try { & $block | Out-Null } catch { return }
    throw "${what}: expected a failure"
}
function Bar($name, $text) { Get-PatchedBar $text $name }

# Placement rules.
Assert-Equal (Bar 'todo' "right = [`"drawer`"]`ndrawer = [`"volume`", `"wifi`"] # keep ] me`n") "right = [`"drawer`"]`ndrawer = [`"todo`", `"volume`", `"wifi`"] # keep ] me`n" 'todo opens the drawer'
Assert-Equal (Bar 'todo' 'right = ["claude-usage", "battery"]') 'right = ["todo", "claude-usage", "battery"]' 'todo without a drawer'
Assert-Equal (Bar 'dictate' 'right = ["battery", "wifi"]') 'right = ["battery", "dictate", "wifi"]' 'dictate before wifi'
Assert-Equal (Bar 'dictate' 'right = []') 'right = ["dictate"]' 'empty array'
Assert-Equal (Bar 'time-tracker' 'right = ["drawer", "battery"]') 'right = ["drawer", "time-tracker", "battery"]' 'time-tracker after the chevron'
Assert-Equal (Bar 'time-tracker' 'right = ["battery"]') 'right = ["time-tracker", "battery"]' 'time-tracker first'
Assert-Equal (Bar 'solaris' 'right = ["wifi"]') 'right = ["wifi", "solaris"]' 'solaris appended'
Assert-Equal (Bar 'solaris' "right = [`"drawer`"]`r`ndrawer = [`"todo`"]") "right = [`"drawer`"]`r`ndrawer = [`"solaris`", `"todo`"]" 'solaris opens the drawer'
Assert-Equal (Bar 'claude-usage' 'right = ["wifi"]') 'right = ["wifi", "claude-usage"]' 'claude-usage appended'
Assert-Equal (Bar 'illigotchi' 'left = ["clock", "workspaces"]') 'left = ["clock", "illigotchi", "workspaces"]' 'illigotchi before workspaces'
Assert-Equal (Bar 'activity-monitor' "left = [`"memory`", `"clock`"]`nright = [`"cpu`", `"wifi`"]`n") "left = [`"activity-monitor`", `"clock`"]`nright = [`"wifi`"]`n" 'activity-monitor replaces once across sections'
Assert-Equal (Bar 'calendar-agenda' 'left = ["calendar-agenda"]') 'left = ["calendar-agenda"]' 'calendar-agenda already present'

Assert-Throws { Bar 'todo' "right = [`n`"wifi`"`n]`n" } 'multiline array'
Assert-Throws { Bar 'todo' "right = ['wifi']" } 'literal strings'
Assert-Throws { Bar 'todo' 'drawer = ["todo"]' } 'already referenced'
Assert-Throws { Bar 'dictate' 'left = ["clock"]' } 'missing section'
Assert-Throws { Bar 'activity-monitor' 'right = ["wifi"]' } 'nothing to replace'
Assert-Throws { Bar 'illigotchi' 'left = ["omagotchi"]' } 'legacy name'

# Whole installations.
$temp = Join-Path ([IO.Path]::GetTempPath()) "illium-install-test-$([guid]::NewGuid().ToString('N'))"
$utf8 = New-Object Text.UTF8Encoding($false)
function New-Config($bar) {
    $config = Join-Path $temp ("c$([guid]::NewGuid().ToString('N'))\with space\illium")
    New-Item -ItemType Directory -Path $config -Force | Out-Null
    [IO.File]::WriteAllBytes((Join-Path $config 'bar.toml'), $bar)
    return $config
}
function Install($name, $config, $provider = '') { Install-Applet $name (Join-Path $root $name) $config $provider (Join-Path $temp 'backups') }
try {
    New-Item -ItemType Directory -Path $temp | Out-Null
    $image = New-Object byte[] 256
    $image[0] = 0x4D; $image[1] = 0x5A; $image[0x3c] = 128
    [Array]::Copy([byte[]](0x50, 0x45, 0, 0, 0x64, 0x86), 0, $image, 128, 6)
    $exe = Join-Path $temp 'provider.exe'
    [IO.File]::WriteAllBytes($exe, $image)
    $elf = Join-Path $temp 'linux'
    [IO.File]::WriteAllBytes($elf, $utf8.GetBytes('ELF, not Windows' * 8))

    # BOM, CRLF, comments and unrelated keys survive byte for byte.
    $bom = [byte[]](0xEF, 0xBB, 0xBF)
    $original = $bom + $utf8.GetBytes("# Preserve me`r`nleft = [`"workspaces`"] # ] keep`r`nright = [`"cpu`", `"memory`", `"wifi`"]`r`nclock_format = `"%A %d %b`"`r`n")
    $config = New-Config $original
    $result = Install 'illigotchi' $config $exe
    $bar = [IO.File]::ReadAllBytes((Join-Path $config 'bar.toml'))
    Assert-Equal ([Convert]::ToBase64String($bar)) ([Convert]::ToBase64String($bom + $utf8.GetBytes("# Preserve me`r`nleft = [`"illigotchi`", `"workspaces`"] # ] keep`r`nright = [`"cpu`", `"memory`", `"wifi`"]`r`nclock_format = `"%A %d %b`"`r`n"))) 'bar bytes'
    Assert-Equal ([Convert]::ToBase64String([IO.File]::ReadAllBytes((Join-Path $result.backup 'bar.toml')))) ([Convert]::ToBase64String($original)) 'bar backup'
    $program = (Join-Path $config 'applets\illigotchi\illigotchi.exe').Replace('\', '\\')
    Assert-Equal (@(Get-Content (Join-Path $result.applet 'applet.toml') | Where-Object { $_ -like 'command = *' })) "command = [`"$program`"]" 'absolute provider command'
    Assert-Equal (Test-Path (Join-Path $result.applet 'illigotchi.exe')) $true 'provider copied'
    Assert-Equal (@(Get-ChildItem (Join-Path $result.applet 'assets\sprites') -Filter *.png).Count) 83 'sprites copied'
    Assert-Equal (@(Get-ChildItem $result.applet -Filter *.png).Count -gt 0) $true 'room icons copied'
    Assert-Equal (Test-Path (Join-Path $result.applet 'provider')) $false 'no provider sources'

    $snapshot = [IO.File]::ReadAllBytes((Join-Path $config 'bar.toml'))
    Assert-Throws { Install 'illigotchi' $config $exe } 'existing installation'
    Assert-Equal ([Convert]::ToBase64String([IO.File]::ReadAllBytes((Join-Path $config 'bar.toml')))) ([Convert]::ToBase64String($snapshot)) 'bar after refusal'

    Install 'activity-monitor' $config $exe | Out-Null
    Assert-Equal (@(Get-Content (Join-Path $config 'bar.toml'))[2]) 'right = ["activity-monitor", "wifi"]' 'activity-monitor in the bar'

    # A wrong provider changes nothing.
    $config = New-Config $utf8.GetBytes("right = [`"wifi`"]`n")
    Assert-Throws { Install 'solaris' $config $elf } 'linux binary'
    Assert-Equal (Test-Path (Join-Path $config 'applets')) $false 'nothing published'
    Assert-Equal (Get-Content (Join-Path $config 'bar.toml')) 'right = ["wifi"]' 'bar untouched'
    Assert-Equal (@(Get-ChildItem (Split-Path $config) -Force).Count) 1 'no stage left behind'

    # A bar that cannot be rewritten leaves no applet behind.
    $config = New-Config $utf8.GetBytes("right = [`n`"wifi`"`n]`n")
    Assert-Throws { Install 'todo' $config } 'multiline bar'
    Assert-Equal (Test-Path (Join-Path $config 'applets')) $false 'nothing published for a complex bar'

    foreach ($name in 'todo', 'dictate', 'time-tracker', 'claude-usage') {
        $config = New-Config $utf8.GetBytes("right = [`"drawer`", `"wifi`"]`ndrawer = [`"volume`"]`n")
        $result = Install $name $config
        foreach ($file in $script:Applets[$name].Files) { Assert-Equal (Test-Path (Join-Path $result.applet $file)) $true "$name/$file" }
        Assert-Equal ((Get-Content (Join-Path $config 'bar.toml') -Raw) -match "`"$name`"") $true "$name in the bar"
    }

    # calendar-agenda updates in place, keeping the manifest and extra files.
    $config = New-Config $utf8.GetBytes("right = [`"battery`", `"wifi`"]`n")
    $first = Install 'calendar-agenda' $config
    Assert-Equal (Get-Content (Join-Path $config 'bar.toml')) 'right = ["battery", "calendar-agenda", "wifi"]' 'calendar-agenda in the bar'
    Assert-Equal (Test-Path (Join-Path $first.applet 'connectors\outlook.ps1')) $true 'connector copied'
    Assert-Equal (Install 'calendar-agenda' $config).unchanged $true 'second run changes nothing'
    Set-Content (Join-Path $first.applet 'applet.toml') 'interval = "10m"'
    Set-Content (Join-Path $first.applet 'lib.ps1') 'old'
    Set-Content (Join-Path $first.applet 'notes.txt') 'personal note'
    $update = Install 'calendar-agenda' $config
    Assert-Equal $update.unchanged $false 'update detected'
    Assert-Equal (Get-Content (Join-Path $update.backup 'calendar-agenda\lib.ps1')) 'old' 'previous version backed up'
    Assert-Equal (Get-Content (Join-Path $first.applet 'applet.toml')) 'interval = "10m"' 'manifest kept'
    Assert-Equal (Get-Content (Join-Path $first.applet 'notes.txt')) 'personal note' 'extra file kept'
    Assert-Equal (Get-FileHash (Join-Path $first.applet 'lib.ps1')).Hash (Get-FileHash (Join-Path $root 'calendar-agenda\lib.ps1')).Hash 'script updated'
    Assert-Equal (Get-Content (Join-Path $config 'bar.toml')) 'right = ["battery", "calendar-agenda", "wifi"]' 'bar unchanged by the update'
    Assert-Equal (Install 'calendar-agenda' $config).unchanged $true 'update is idempotent'

    Assert-Throws { Install 'nope' $config } 'unknown applet'
}
finally {
    if (Test-Path $temp) { Remove-Item $temp -Recurse -Force }
}
'PASS: installer'
