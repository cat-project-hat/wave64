# Launches a run, presses Enter on the render window until the world loads,
# then watches it. For measurements that need the world: at a menu the guards
# cost 0.00 ms and 13 draws a frame, so there is nothing to measure.
#
# "The world" is read from the render window's own title, which the engine
# keeps as a live readout ("AnyXboxX | 21 fps 46.2 ms/frame 1856 draws/frame").
# Above -WorldDraws draws a frame counts as the world.
#
# -LaunchArgs is passed to launch-wave64.ps1 unchanged.
param(
    [int]$BootS = 100,
    # Longest wait for the window: a run after a driver update compiles first.
    [int]$WindowS = 1500,
    [int]$PressRounds = 12,
    [int]$WorldDraws = 300,
    [int]$WatchS = 240,
    # The engine's process: victory, larp...
    [string]$Process = 'victory',
    # Arguments for launch-wave64.ps1, as one array: -LaunchArgs @('-Relay','1').
    # (A bare -- does not stop PowerShell binding the rest to this script.)
    [string[]]$LaunchArgs = @()
)
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
Add-Type -Namespace D -Name N -MemberDefinition @'
[DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowTextW(IntPtr h, System.Text.StringBuilder s, int n);
[DllImport("user32.dll")] public static extern bool IsWindow(IntPtr h);
'@
function Get-Readout([IntPtr]$h) {
    if (-not [D.N]::IsWindow($h)) { return $null }
    $sb = New-Object System.Text.StringBuilder 256
    [void][D.N]::GetWindowTextW($h, $sb, 256)
    $t = $sb.ToString()
    if ($t -match '([0-9.]+) fps ([0-9.]+) ms/frame ([0-9]+) draws/frame') {
        return [pscustomobject]@{ Fps = [double]$Matches[1]; Ms = [double]$Matches[2]; Draws = [int]$Matches[3] }
    }
    return [pscustomobject]@{ Fps = 0; Ms = 0; Draws = -1 }
}
function Find-RenderWindow {
    $out = & (Join-Path $here 'press-a.ps1') -List -Name $Process 2>$null | Out-String
    if ($out -match '(0x[0-9a-f]+)\s+True\s+sgaWindowClass') { return [IntPtr][Convert]::ToInt64($Matches[1].Substring(2), 16) }
    return [IntPtr]::Zero
}

$launch = Join-Path $here 'launch-wave64.ps1'
$p = Start-Process powershell.exe -ArgumentList (@('-NoProfile', '-File', "`"$launch`"") + $LaunchArgs) -WindowStyle Minimized -PassThru
Write-Host ("launched pid {0}: {1}" -f $p.Id, ($LaunchArgs -join ' '))
$t0 = Get-Date
$h = [IntPtr]::Zero
while (((Get-Date) - $t0).TotalSeconds -lt $WindowS) {
    Start-Sleep -Seconds 5
    if ($p.HasExited) { Write-Host "the launch script ended with code $($p.ExitCode) before any window"; exit 1 }
    $h = Find-RenderWindow
    if ($h -ne [IntPtr]::Zero -and ((Get-Date) - $t0).TotalSeconds -ge $BootS) { break }
}
if ($h -eq [IntPtr]::Zero) { Write-Host "no render window after $([int]((Get-Date)-$t0).TotalSeconds) s"; exit 1 }
Write-Host ("render window 0x{0:x} at {1} s" -f [int64]$h, [int]((Get-Date) - $t0).TotalSeconds)

$inWorld = $false
for ($r = 1; $r -le $PressRounds -and -not $inWorld; $r++) {
    & (Join-Path $here 'press-a.ps1') -Name $Process -Hwnd ('{0:x}' -f [int64]$h) -Key Enter -Times 2 -GapMs 1500 | Out-Null
    for ($k = 0; $k -lt 4; $k++) {
        Start-Sleep -Seconds 3
        $ro = Get-Readout $h
        if (-not $ro) { Write-Host "window gone while pressing (round $r)"; break }
        if ($ro.Draws -ge $WorldDraws) { $inWorld = $true; break }
    }
    if ($ro) { Write-Host ("round {0}: {1} fps, {2} draws/frame" -f $r, $ro.Fps, $ro.Draws) }
    if (-not $ro) { break }
}
if (-not $inWorld) { Write-Host "RESULT never reached the world"; }
else {
    $tw = Get-Date
    Write-Host ("WORLD at {0} s" -f [int]($tw - $t0).TotalSeconds)
    $samples = @()
    while (((Get-Date) - $tw).TotalSeconds -lt $WatchS) {
        Start-Sleep -Seconds 5
        $ro = Get-Readout $h
        if (-not $ro) { Write-Host ("window gone {0} s into the world" -f [int]((Get-Date) - $tw).TotalSeconds); break }
        $samples += $ro
    }
    if ($samples.Count) {
        $f = $samples | ForEach-Object Fps | Sort-Object
        $d = $samples | ForEach-Object Draws | Sort-Object
        Write-Host ("RESULT world for {0} s: {1} samples, fps median {2} min {3} max {4}, draws median {5} max {6}" -f `
            [int]((Get-Date) - $tw).TotalSeconds, $samples.Count, $f[[int]($f.Count/2)], $f[0], $f[-1], $d[[int]($d.Count/2)], $d[-1])
    }
}
$log = Get-ChildItem (Join-Path $here 'logs') -Filter '*.err.log' | Sort-Object LastWriteTime -Descending | Select-Object -First 1
$text = Get-Content -LiteralPath $log.FullName -Raw
$removed = ([regex]::Matches($text, 'device removed')).Count
$guards = [regex]::Matches($text, 'guards per frame: ([0-9]+)') | ForEach-Object { [int]$_.Groups[1].Value }
$switch = ([regex]::Matches($text, 'guard-rest switch')).Count
Write-Host ("log {0}" -f $log.Name)
Write-Host ("device removed lines {0}; guard-rest switches {1}; guards/frame {2}" -f $removed, $switch, $(if ($guards) { "max $(($guards | Measure-Object -Maximum).Maximum)" } else { 'none' }))
Get-Process $Process -ErrorAction SilentlyContinue | ForEach-Object { try { $_.Kill() } catch {} }
