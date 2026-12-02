<#
.SYNOPSIS
  Reads a streaming log written by -StreamLog and says which folders the title
  actually reads during play, and how long its requests take.

.DESCRIPTION
  The log's `R` lines are one per DirectStorage request: queue, number, file,
  offset, source bytes, destination bytes, options, and the times it was
  enqueued, submitted, started and finished, in milliseconds since the Unix
  epoch. `F` lines are file opens.

  The "file" an `R` line carries is the handle, not a path: `F <handle> <path>`
  is what names it. So the `F` lines have to be kept and joined, which is why
  this reads the whole log rather than tailing it -- a request whose handle was
  opened before the part you read cannot be attributed to a file at all.

  Two questions this answers that nothing else does:

  1. Which folders are read while playing, as against merely opened at the
     start. A run here opened all 81 of its files in the first 42 seconds and
     kept them open for twelve minutes, so the open log says nothing about
     what is hot. Only the bytes do.

  2. What a request really costs, end to end and waiting. That is the direct
     measure of whether the source keeps up with the title's schedule -- the
     thing a mechanical drive fails at and an NVMe does not.

  The split is by the top two path parts, which is the unit
  scripts\stream-on-nvme.ps1 moves.

.PARAMETER Path
  The .stream.tsv to read. The newest in profile\logs if not given.

.PARAMETER After
  Ignore requests in the first N seconds of the log, so the figures are about
  play rather than the initial load. Default 60.

.PARAMETER Top
  How many folders to list. Default 20.
#>
[CmdletBinding()]
param(
    [string]$Path,
    [int]$After = 60,
    [int]$Top = 20
)

$ErrorActionPreference = 'Stop'

if (-not $Path) {
    $logs = Join-Path (Split-Path $PSScriptRoot -Parent) 'profile\logs'
    $Path = (Get-ChildItem (Join-Path $logs '*.stream.tsv') -ErrorAction SilentlyContinue |
             Sort-Object LastWriteTime | Select-Object -Last 1).FullName
    if (-not $Path) { throw "No .stream.tsv in $logs. Run the profile with -StreamLog." }
}
if (-not (Test-Path -LiteralPath $Path)) { throw "No such file: $Path" }

Write-Host ''
Write-Host "Streaming log  $Path"

# One pass. These logs reach millions of lines, so nothing is kept per request
# beyond what the sums need.
$folders = @{}
$handles = @{}
$unknown = 0
$opens = 0
$requests = 0
$skipped = 0
$bad = 0
$firstMs = 0L
$totalBytes = 0L
$waitMs = 0.0
$holdMs = 0.0
$queueMs = 0.0
$worstQueue = 0.0
$lateQueue = 0
$runMs = 0.0
$worstWait = 0.0
$worstRun = 0.0
$lateCount = 0      # requests that waited more than a frame at 30 fps
$frameMs = 33.3

# Open with sharing: the usual thing to want is the log of the run that is
# still going, and the engine holds it open for writing. [IO.File]::ReadLines
# does not share, so it fails with "in use by another process" on exactly the
# log you most want to read.
$stream = [IO.FileStream]::new($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read,
                               [IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete)
$reader = [IO.StreamReader]::new($stream)

try {
# Read line by line rather than into an array: these logs reach millions of
# lines, and nothing below needs more than one at a time.
while ($null -ne ($line = $reader.ReadLine())) {
    $f = $line.Split("`t")
    switch ($f[0]) {
        'F' {
            # F <handle> <path>. Kept so R lines can be attributed.
            $opens++
            if ($f.Count -ge 3) { $handles[$f[1]] = $f[2] }
            continue
        }
        'R' {
            if ($f.Count -lt 12) { $bad++; continue }

            $enq = 0L; $submitted = 0L; $started = 0L; $done = 0L; $bytes = 0L
            if (-not [long]::TryParse($f[8],  [ref]$enq))     { $bad++; continue }
            if (-not [long]::TryParse($f[9],  [ref]$submitted)) { $submitted = 0 }
            if (-not [long]::TryParse($f[10], [ref]$started)) { $started = 0 }
            if (-not [long]::TryParse($f[11], [ref]$done))    { $done = 0 }
            if (-not [long]::TryParse($f[5],  [ref]$bytes))   { $bytes = 0 }

            if ($firstMs -eq 0) { $firstMs = $enq }
            if (($enq - $firstMs) -lt ($After * 1000)) { $skipped++; continue }

            $requests++
            $totalBytes += $bytes

            # Waiting is enqueued to started; running is started to finished.
            # Split the wait: enqueued->submitted is the title holding the
            # batch before it asks for it to run, which is the title's own
            # pacing and nothing to do with the disk. submitted->started is our
            # workers not getting to it, which is ours to fix.
            if ($submitted -gt $enq) { $holdMs += [double]($submitted - $enq) }
            if ($started -gt $submitted -and $submitted -gt 0) {
                $q = [double]($started - $submitted)
                $queueMs += $q
                if ($q -gt $worstQueue) { $worstQueue = $q }
                if ($q -gt $frameMs) { $lateQueue++ }
            }
            if ($started -gt $enq) {
                $w = [double]($started - $enq)
                $waitMs += $w
                if ($w -gt $worstWait) { $worstWait = $w }
                if ($w -gt $frameMs) { $lateCount++ }
            }
            if ($done -gt $started -and $started -gt 0) {
                $r = [double]($done - $started)
                $runMs += $r
                if ($r -gt $worstRun) { $worstRun = $r }
            }

            # f[3] is the handle; the F lines say which path it is.
            $path = $handles[$f[3]]
            if (-not $path) { $unknown++; $key = '(handle opened before the log)' }
            else {
                # Group by the first two parts of the path after the drive,
                # which is the unit stream-on-nvme.ps1 moves. A file sitting at
                # the root is its own group, since it would be moved alone.
                $p = $path -replace '^[A-Za-z]:', '' -replace '^[\\/.]+', ''
                $parts = @($p -split '[\\/]' | Where-Object { $_ -and $_ -ne '.' })
                $key = if ($parts.Count -ge 2) { "$($parts[0])\$($parts[1])" }
                       elseif ($parts.Count -eq 1) { $parts[0] }
                       else { '(unnamed)' }
            }

            if (-not $folders.ContainsKey($key)) {
                $folders[$key] = [pscustomobject]@{ Folder = $key; Bytes = [long]0; Requests = 0; RunMs = 0.0 }
            }
            $folders[$key].Bytes += $bytes
            $folders[$key].Requests++
            # Per-folder service time: start->done, the read itself. This is
            # what separates a folder on a fast drive from one on a slow one,
            # and the queue wait cannot, because a whole submitted batch shares
            # one timestamp and so shares one apparent wait.
            if ($done -gt $started -and $started -gt 0) { $folders[$key].RunMs += [double]($done - $started) }
            continue
        }
        default { continue }
    }
}
} finally { $reader.Dispose(); $stream.Dispose() }

if ($requests -eq 0) {
    Write-Host ''
    Write-Host "No requests after the first $After seconds. $skipped were inside it, $opens files opened."
    Write-Host 'Either the run did not reach play, or -After is longer than the run.'
    return
}

$spanS = 0.0
Write-Host ''
Write-Host ("Requests after the first $After s:   {0:N0}" -f $requests)
Write-Host ("Skipped, inside the first $After s:  {0:N0}" -f $skipped)
Write-Host ("Files opened:                        {0:N0}" -f $opens)
if ($bad) { Write-Host ("Lines not understood:                {0:N0}" -f $bad) -ForegroundColor Yellow }
if ($unknown) { Write-Host ("Requests whose handle was never opened in this log: {0:N0}" -f $unknown) -ForegroundColor Yellow }
Write-Host ''
Write-Host ("Bytes read:                {0,10:N2} GiB" -f ($totalBytes / 1GB))
Write-Host ("Mean wait, enqueued->start:{0,10:N2} ms" -f ($waitMs / $requests))
Write-Host ("  of which the title held it: {0,8:N2} ms  (enqueued->submitted; the title's own pacing)" -f ($holdMs / $requests))
Write-Host ("  of which it sat in our queue:{0,8:N2} ms  (submitted->started; ours to fix)" -f ($queueMs / $requests))
Write-Host ("Mean run, start->done:     {0,10:N2} ms  (the disk read itself)" -f ($runMs / $requests))
Write-Host ("Worst time in our queue:   {0,10:N1} ms" -f $worstQueue)
Write-Host ("Sat in our queue longer than one 30 fps frame: {0:N0}  ({1:P1})" -f $lateQueue, ($lateQueue / $requests))
Write-Host ("Worst wait:                {0,10:N1} ms" -f $worstWait)
Write-Host ("Worst run:                 {0,10:N1} ms" -f $worstRun)
Write-Host ("Waited more than one 30 fps frame ({0} ms): {1:N0}  ({2:P1} of requests)" -f `
    $frameMs, $lateCount, ($lateCount / $requests))
Write-Host ''
Write-Host 'By folder, what is actually read while playing:'
Write-Host ''
Write-Host ("  {0,-30} {1,10} {2,10} {3,7} {4,11}" -f 'folder', 'GiB read', 'requests', 'share', 'ms/request')
Write-Host ("  {0,-30} {1,10} {2,10} {3,7} {4,11}" -f ('-' * 30), ('-' * 10), ('-' * 10), ('-' * 7), ('-' * 11))
$folders.Values |
    Sort-Object Bytes -Descending |
    Select-Object -First $Top |
    ForEach-Object {
        Write-Host ("  {0,-30} {1,10:N2} {2,10:N0} {3,7:P1} {4,11:N2}" -f `
            $_.Folder, ($_.Bytes / 1GB), $_.Requests,
            $(if ($totalBytes) { $_.Bytes / $totalBytes } else { 0 }),
            $(if ($_.Requests) { $_.RunMs / $_.Requests } else { 0 }))
    }
Write-Host ''
Write-Host 'A folder with no line here was opened but not read while playing:'
Write-Host 'it does not need to be on the fast drive. Move it back with'
Write-Host '  scripts\stream-on-nvme.ps1 -GameDir <folder> -Folders <name> -Undo'
Write-Host ''
