# Configure Windows Page File for GTA VI (32 GB RAM system)
# Run as Administrator once before playing, then reboot.
#
# Why: the layer committed 40,750 MB at peak in run scarlett-20261201-154646,
# while this PC's commit limit (RAM + page file) was 39,784 MB. Free commit
# fell to 2,653 MB, which is under scarlett's SCARLETT_COMMIT_FLOOR_MB (4,096),
# so `scarlett_gpu::compilemem` refused every driver compile: 1,402 pipelines
# came back 0x8007000E and their draws were dropped. 48 GB fixed on the NVMe
# puts the limit at ~80 GB. Fixed size avoids resize-induced stalls.
#
# The page file MUST be on C: (NVMe). The game is on D: (HDD SATA): a page
# file there costs 10-15 ms per page fault instead of under 0.1 ms.
#
# 2026-12-01: rewritten. The previous version disabled automatic management
# and deleted every existing page file BEFORE creating the new one, and the
# `([WMIClass]'Win32_PageFileSetting').CreateInstance()` call it used returns
# "Echec generique" on Windows 11 build 26300 - which left this machine with
# no page file configured at all. This version writes the new setting first,
# verifies it, and only then removes the others.

#Requires -RunAsAdministrator
$ErrorActionPreference = 'Stop'

$GB     = 48
$SizeMB = $GB * 1024
$Drive  = 'C:'
$Path   = "$Drive\pagefile.sys"
$MMKey  = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management'

$free = [math]::Round((Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$Drive'").FreeSpace / 1GB, 1)
Write-Host "Target drive: $Drive  (free: $free GB)" -ForegroundColor Cyan
if ($free -lt ($GB + 10)) {
    throw "Only $free GB free on $Drive; $GB GB fixed page file needs at least $($GB + 10) GB. Free space first."
}

$os   = Get-CimInstance Win32_OperatingSystem
Write-Host ("Commit limit now: {0} MB (RAM {1} MB + page file {2} MB)" -f
    [int]($os.TotalVirtualMemorySize / 1024), [int]($os.TotalVisibleMemorySize / 1024),
    [int](($os.TotalVirtualMemorySize - $os.TotalVisibleMemorySize) / 1024))

# -- 1. Automatic management off (required before any explicit setting) -----
$cs = Get-CimInstance Win32_ComputerSystem
if ($cs.AutomaticManagedPagefile) {
    Set-CimInstance -InputObject $cs -Property @{ AutomaticManagedPagefile = $false }
    Write-Host "Automatic page file management: off" -ForegroundColor Green
}

# -- 2. Write the new setting FIRST ----------------------------------------
# Session Manager reads `PagingFiles` at boot; WMI's Win32_PageFileSetting is
# a view over it. Writing the registry value is the path that works on every
# build, so it is the primary one here and New-CimInstance is only a bonus.
$made = $false
try {
    New-CimInstance -ClassName Win32_PageFileSetting -Property @{
        Name        = $Path
        InitialSize = [uint32]$SizeMB
        MaximumSize = [uint32]$SizeMB
    } -ErrorAction Stop | Out-Null
    $made = $true
    Write-Host "Created via WMI." -ForegroundColor Green
} catch {
    Write-Host "WMI create unavailable on this build ($($_.Exception.Message.Trim())); using Session Manager." -ForegroundColor DarkGray
}

if (-not $made) {
    Set-ItemProperty -Path $MMKey -Name 'PagingFiles' -Type MultiString `
        -Value @("$Path $SizeMB $SizeMB")
    Write-Host "Session Manager PagingFiles set." -ForegroundColor Green
}

# -- 3. Verify before touching anything else -------------------------------
$paging = (Get-ItemProperty -Path $MMKey -Name PagingFiles).PagingFiles
$ours   = $paging | Where-Object { $_ -like "$Path*" }
if (-not $ours) {
    throw "The new page file was not registered (PagingFiles = '$($paging -join '; ')'). Nothing was removed; the current page file is untouched."
}

# -- 4. Now drop any page file on another drive ----------------------------
$others = $paging | Where-Object { $_ -notlike "$Path*" }
if ($others) {
    Write-Host "Removing page files on other drives: $($others -join '; ')" -ForegroundColor Yellow
    Set-ItemProperty -Path $MMKey -Name 'PagingFiles' -Type MultiString -Value @($ours)
}

# -- 5. Report --------------------------------------------------------------
Write-Host ""
Write-Host ("Page file set: $Path  {0} GB fixed" -f $GB) -ForegroundColor Green
Get-CimInstance Win32_PageFileSetting | Select-Object Name, InitialSize, MaximumSize | Format-Table -AutoSize
Write-Host "REBOOT required for the new page file to take effect." -ForegroundColor Yellow
Write-Host ""
Write-Host "After reboot, verify with:"
Write-Host "  Get-CimInstance Win32_OperatingSystem | Select @{n='CommitLimitMB';e={[int](`$_.TotalVirtualMemorySize/1024)}}"
Write-Host "Expect about 80000 MB. Then run launch_rx6900xt_amd.ps1."
