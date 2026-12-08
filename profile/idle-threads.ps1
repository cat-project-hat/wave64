# Samples per-thread CPU of a running layer twice and reports the hottest
# threads by delta. Written for the idle-cost question: 3.14 cores burned at
# a menu for 1.4 ms of reported work, with no idea which threads.
param(
    [string]$Name = 'victory',
    [int]$WaitS = 25,
    [int]$Top = 18
)
$p = Get-Process -Name $Name -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $p) { Write-Host "no $Name process"; exit 1 }
Write-Host ("process {0}  pid {1}  threads {2}" -f $p.ProcessName, $p.Id, $p.Threads.Count)

function Snap($proc) {
    $h = @{}
    foreach ($t in $proc.Threads) {
        try { $h[$t.Id] = @($t.TotalProcessorTime.TotalMilliseconds, $t.StartAddress, $t.ThreadState, $t.WaitReason) } catch {}
    }
    $h
}
$a = Snap $p
$cpuA = $p.TotalProcessorTime.TotalMilliseconds
Start-Sleep -Seconds $WaitS
$p.Refresh()
$b = Snap $p
$cpuB = $p.TotalProcessorTime.TotalMilliseconds

$wall = $WaitS * 1000.0
$cores = ($cpuB - $cpuA) / $wall
Write-Host ""
Write-Host ("over {0} s: {1:N2} cores of CPU in all ({2:N0} ms)" -f $WaitS, $cores, ($cpuB - $cpuA))
Write-Host ""

$rows = foreach ($id in $b.Keys) {
    if (-not $a.ContainsKey($id)) { continue }
    $d = $b[$id][0] - $a[$id][0]
    if ($d -le 0) { continue }
    [pscustomobject]@{
        Tid    = $id
        Ms     = [math]::Round($d, 0)
        Cores  = [math]::Round($d / $wall, 3)
        Start  = ('0x{0:x}' -f [int64]$b[$id][1])
        State  = $b[$id][2]
        Wait   = $b[$id][3]
    }
}
$sorted = $rows | Sort-Object Ms -Descending
$sorted | Select-Object -First $Top | Format-Table -AutoSize

$busy = @($rows).Count
$sum  = ($rows | Measure-Object Ms -Sum).Sum
Write-Host ("{0} of {1} threads used any CPU; they account for {2:N0} ms" -f $busy, $p.Threads.Count, $sum)
# How concentrated is it: the share held by the hottest few.
foreach ($n in @(1, 4, 8, 16)) {
    $s = ($sorted | Select-Object -First $n | Measure-Object Ms -Sum).Sum
    if ($sum -gt 0) { Write-Host ("  top {0,2}: {1,5:N1} percent" -f $n, (100.0 * $s / $sum)) }
}
# Group by start address: threads of one pool share it.
Write-Host ""
Write-Host "by start address (a pool's threads share one):"
$rows | Group-Object Start | Sort-Object { ($_.Group | Measure-Object Ms -Sum).Sum } -Descending |
    Select-Object -First 8 @{n='Start';e={$_.Name}}, @{n='Threads';e={$_.Count}},
        @{n='Ms';e={[math]::Round((($_.Group | Measure-Object Ms -Sum).Sum), 0)}},
        @{n='Cores';e={[math]::Round((($_.Group | Measure-Object Ms -Sum).Sum) / $wall, 2)}} |
    Format-Table -AutoSize
