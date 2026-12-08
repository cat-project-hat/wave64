# Brings the layer's window to the front and presses a key, which the engine
# maps to the gamepad's A button (FALLBACK_BUTTONS in
# victory-hle/src/modules/gameinput.rs: (0x0D, A) for Enter, (0x20, A) too).
#
# Two details the first attempt got wrong, both from the engine's own log line
# "keyboard mapping of the stand-in pad layout=Scancode":
#  * the engine reads the keyboard with GetAsyncKeyState and only "while our
#    process has focus", so this needs a real SendInput on a focused window --
#    PostMessage is not seen;
#  * it maps by SCAN CODE, so the event must carry one. keybd_event with
#    scan = 0 sends nothing it can match. MapVirtualKeyW gives the right one.
#
# -List prints every top-level window of the process, because the process's
# MainWindowHandle is the overlay ('NeptuneOverlay'), not necessarily the one
# that takes input.
param(
    [string]$Name = 'victory',
    [int]$Times = 6,
    [int]$GapMs = 1200,
    [string]$Key = 'Enter',
    [switch]$List,
    [string]$Hwnd = ''
)
Add-Type -Namespace W -Name N -MemberDefinition @'
[DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
[DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int n);
[DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
[DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, IntPtr extra);
[DllImport("user32.dll")] public static extern uint MapVirtualKeyW(uint code, uint type);
[DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc cb, IntPtr p);
[DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
[DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowTextW(IntPtr h, System.Text.StringBuilder s, int n);
[DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetClassNameW(IntPtr h, System.Text.StringBuilder s, int n);
[DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
public delegate bool EnumProc(IntPtr h, IntPtr p);
'@
$MAPVK_VK_TO_VSC = 0
$KEYEVENTF_SCANCODE = 0x8
$KEYEVENTF_KEYUP = 0x2

$proc = Get-Process -Name $Name -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $proc) { Write-Host "no $Name process"; exit 1 }

if ($List) {
    $found = @()
    $cb = [W.N+EnumProc] {
        param($h, $p)
        $pid2 = 0
        [void][W.N]::GetWindowThreadProcessId($h, [ref]$pid2)
        if ($pid2 -eq $proc.Id) {
            $t = New-Object System.Text.StringBuilder 256
            [void][W.N]::GetWindowTextW($h, $t, 256)
            $c = New-Object System.Text.StringBuilder 256
            [void][W.N]::GetClassNameW($h, $c, 256)
            $script:found += [pscustomobject]@{
                Hwnd    = ('0x{0:x}' -f [int64]$h)
                Visible = [W.N]::IsWindowVisible($h)
                Class   = $c.ToString()
                Title   = $t.ToString()
            }
        }
        return $true
    }
    [void][W.N]::EnumWindows($cb, [IntPtr]::Zero)
    $script:found | Format-Table -AutoSize
    exit 0
}

$vk = switch ($Key) { 'Enter' { 0x0D } 'Space' { 0x20 } 'Esc' { 0x1B } 'X' { 0x58 } default { 0x0D } }
$scan = [W.N]::MapVirtualKeyW([uint32]$vk, [uint32]$MAPVK_VK_TO_VSC)
if ($scan -eq 0) { Write-Host "no scan code for $Key"; exit 3 }

$target = if ($Hwnd) { [IntPtr][Convert]::ToInt64($Hwnd, 16) } else { $proc.MainWindowHandle }
if ($target -eq [IntPtr]::Zero) { Write-Host "$Name has no window yet"; exit 2 }
Write-Host ("window 0x{0:x}  key {1} (vk 0x{2:x}, scan 0x{3:x})" -f [int64]$target, $Key, $vk, $scan)
[void][W.N]::ShowWindow($target, 9)
[void][W.N]::SetForegroundWindow($target)
Start-Sleep -Milliseconds 700
$front = [W.N]::GetForegroundWindow()
$fpid = 0
[void][W.N]::GetWindowThreadProcessId($front, [ref]$fpid)
Write-Host ("foreground 0x{0:x} belongs to pid {1} (ours is {2})" -f [int64]$front, $fpid, $proc.Id)
if ($fpid -ne $proc.Id) { Write-Host "NOT our process: the engine will not read the keyboard" }

for ($i = 1; $i -le $Times; $i++) {
    # Both a virtual-key event and a scan-code one, since the engine's layout
    # is Scancode but GetAsyncKeyState answers for virtual keys.
    [W.N]::keybd_event([byte]$vk, [byte]$scan, 0, [IntPtr]::Zero)
    Start-Sleep -Milliseconds 120
    [W.N]::keybd_event([byte]$vk, [byte]$scan, $KEYEVENTF_KEYUP, [IntPtr]::Zero)
    Start-Sleep -Milliseconds $GapMs
}
Write-Host ("sent {0} x{1}" -f $Key, $Times)
