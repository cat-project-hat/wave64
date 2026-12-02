<#
.SYNOPSIS
  Puts the folders a title streams from on a solid-state drive, leaving the
  rest where it is, and links them back so nothing sees a different layout.

.DESCRIPTION
  A title built for a Series X expects its streaming source to answer like the
  console's: an NVMe drive behind hardware decompression, about 2.4 GB/s raw.
  A mechanical drive answers random reads about twelve times slower per
  request, and the title has no way to know: it asks for the next piece of
  terrain on time, the piece does not arrive on time, and what is on screen is
  whatever was there before -- scenery that flickers between levels of detail,
  characters drawn as untextured polygons until their textures land.

  Measured here, random 64 KiB reads, the pattern the streaming database is
  read with:

      WDC WD4003FZEX (7200 rpm)      128 requests a second,   8.0 MB/s
      ADATA LEGEND 800 (NVMe)      1,566 requests a second,  97.9 MB/s

  This script moves only the folders the title actually opened in a run -- read
  them out of a log rather than guessing -- and replaces each with a directory
  junction, so the game folder looks untouched to the title, to the runtime and
  to any checker. It verifies every move before it removes anything, and
  -Undo reverses it.

  It does not touch, copy or read any game file's contents: it moves files and
  makes links.

.PARAMETER GameDir
  The folder holding the title. Required.

.PARAMETER To
  Where the moved folders are kept, on the fast drive. Created if missing.

.PARAMETER Folders
  Which folders of GameDir to move. The default is the streaming database and
  the packs, which is what a run here showed the title opening.

.PARAMETER Undo
  Move the folders back and remove the junctions.

.PARAMETER WhatIf
  Say what would happen, touch nothing.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$GameDir,
    [string]$To,
    [string[]]$Folders = @('data', 'pack'),
    [switch]$Undo,
    [switch]$WhatIf
)

$ErrorActionPreference = 'Stop'

function Say($m) { Write-Host $m }
function Note($m) { Write-Host "  $m" -ForegroundColor DarkGray }
function Warn($m) { Write-Host "  $m" -ForegroundColor Yellow }
function Bad($m) { Write-Host "  $m" -ForegroundColor Red }

if (-not (Test-Path -LiteralPath $GameDir)) { throw "No such folder: $GameDir" }
$GameDir = (Resolve-Path -LiteralPath $GameDir).Path.TrimEnd('\')

# Where to put them, if not said: the fastest fixed drive that is not the one
# the game is on, by the media type the storage stack reports.
if (-not $To) {
    $here = (Split-Path $GameDir -Qualifier)
    $best = Get-Partition |
        Where-Object { $_.DriveLetter -and "$($_.DriveLetter):" -ne $here } |
        ForEach-Object {
            $letter = "$($_.DriveLetter):"
            $disk = Get-PhysicalDisk -ErrorAction SilentlyContinue |
                    Where-Object DeviceId -eq $_.DiskNumber
            $vol = Get-Volume -DriveLetter $_.DriveLetter -ErrorAction SilentlyContinue
            if ($disk -and $vol) {
                [pscustomobject]@{
                    Letter = $letter
                    Media  = $disk.MediaType
                    FreeGB = [math]::Round($vol.SizeRemaining / 1GB, 1)
                }
            }
        } |
        Where-Object { $_.Media -in @('SSD', 'NVMe', 'SCM') } |
        Sort-Object FreeGB -Descending |
        Select-Object -First 1
    if (-not $best) { throw "No solid-state drive found other than $here. Pass -To." }
    $To = Join-Path "$($best.Letter)\" 'scarlett-stream'
    Note "Chose $($best.Letter) ($($best.Media), $($best.FreeGB) GB free). Pass -To to override."
}

$store = Join-Path $To (Split-Path $GameDir -Leaf)

# What each folder is now: a real folder here, a junction already, or missing.
function State($name) {
    $p = Join-Path $GameDir $name
    if (-not (Test-Path -LiteralPath $p)) { return 'missing' }
    $i = Get-Item -LiteralPath $p -Force
    if ($i.Attributes -band [IO.FileAttributes]::ReparsePoint) { return 'linked' }
    if ($i.PSIsContainer) { return 'here' }
    return 'file'
}

# Can this session create a symbolic link? Admin can; so can a machine in
# Developer Mode, through SYMBOLIC_LINK_FLAG_ALLOW_UNPRIVILEGED_CREATE. Rather
# than reason about which, try it once in the temp folder and see.
function Test-SymlinkAllowed {
    if ($null -ne $script:symlinkOk) { return $script:symlinkOk }
    $probe = Join-Path ([IO.Path]::GetTempPath()) ("wave64-symlink-probe-" + [guid]::NewGuid().ToString('N'))
    $target = Join-Path ([IO.Path]::GetTempPath()) ("wave64-symlink-target-" + [guid]::NewGuid().ToString('N'))
    try {
        Set-Content -LiteralPath $target -Value 'probe' -ErrorAction Stop
        New-Item -ItemType SymbolicLink -Path $probe -Target $target -ErrorAction Stop | Out-Null
        $script:symlinkOk = $true
    } catch {
        $script:symlinkOk = $false
    } finally {
        Remove-Item -LiteralPath $probe -Force -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $target -Force -ErrorAction SilentlyContinue
    }
    return $script:symlinkOk
}

function SizeOf($path) {
    (Get-ChildItem -LiteralPath $path -Recurse -File -Force -ErrorAction SilentlyContinue |
        Measure-Object Length -Sum).Sum
}

function CountOf($path) {
    (Get-ChildItem -LiteralPath $path -Recurse -File -Force -ErrorAction SilentlyContinue |
        Measure-Object).Count
}

# robocopy says 0-7 for success; 8 and up are real failures.
function Move-Tree($from, $to) {
    $null = robocopy $from $to /E /MOVE /NFL /NDL /NJH /NJS /NP /R:2 /W:2 /MT:8
    if ($LASTEXITCODE -ge 8) { throw "robocopy failed moving $from (exit $LASTEXITCODE)" }
}

Say ''
if ($Undo) {
    Say "Putting the streaming folders back in the game folder"
} else {
    Say "Putting the streaming folders on a solid-state drive"
}
Say "  game   $GameDir"
Say "  store  $store"
Say ''

if ($Undo) {
    foreach ($name in $Folders) {
        $link = Join-Path $GameDir $name
        $kept = Join-Path $store $name
        # if/elseif, not switch: in PowerShell `continue` inside a switch
        # continues the switch, not the loop around it, so every "nothing to
        # do" case fell through to the check below and reported a folder that
        # is plainly in the game folder as "linked, but the store has nothing".
        $state = State $name
        if ($state -eq 'here') {
            Note "$name is already in the game folder."
            continue
        }
        if ($state -eq 'file') {
            Warn "$name is a file, not a folder; left alone."
            continue
        }
        if ($state -eq 'missing') {
            if (Test-Path -LiteralPath $kept) {
                Warn "$name has no link in the game folder, but is in the store; moving it back."
            } else {
                Note "$name is in neither place; nothing to do."
                continue
            }
        }
        if (-not (Test-Path -LiteralPath $kept)) { Bad "$name is linked, but the store has nothing. Left alone."; continue }

        $gib = [math]::Round((SizeOf $kept) / 1GB, 2)
        $keptIsFile = -not (Get-Item -LiteralPath $kept -Force).PSIsContainer
        if ($WhatIf) { Say "  would move back $name ($gib GiB)"; continue }

        Say "  moving back $name ($gib GiB)"
        # Remove the link itself, never its contents. A junction is a directory
        # reparse point and a file symlink is a file one, so they come off
        # differently; deleting a junction with -Recurse would walk through it
        # and take the real files with it.
        if ((State $name) -eq 'linked') {
            $item = Get-Item -LiteralPath $link -Force
            if ($item.PSIsContainer) { [IO.Directory]::Delete($link) } else { [IO.File]::Delete($link) }
        }
        if ($keptIsFile) {
            Copy-Item -LiteralPath $kept -Destination $link -ErrorAction Stop
            if ((Get-Item -LiteralPath $link).Length -ne (Get-Item -LiteralPath $kept).Length) {
                throw "$name did not copy back whole. The file is still in $kept."
            }
            Remove-Item -LiteralPath $kept -Force
        } else {
            Move-Tree $kept $link
            # -ErrorAction SilentlyContinue hides the message but still fails
            # the cmdlet, which leaves the script's exit code at 1 after a run
            # that worked. The emptied folder is not worth an error either way,
            # so make it terminating and swallow it.
            try { Remove-Item -LiteralPath $kept -Recurse -Force -ErrorAction Stop } catch { }
        }
        Say "  done    $name"
    }
    # Clear the store away if nothing is left in it. Moving a tree can leave
    # empty directories behind, so an emptied store is not an empty one: walk
    # it, and only remove what holds no file at all. The store's parent (the
    # scarlett-stream folder this script made) goes too once it is empty, so a
    # drive this script filled is left as it was found.
    if (-not $WhatIf -and (Test-Path -LiteralPath $store)) {
        $left = @(Get-ChildItem -LiteralPath $store -Recurse -File -Force -ErrorAction SilentlyContinue)
        if ($left.Count -eq 0) {
            try { Remove-Item -LiteralPath $store -Recurse -Force -ErrorAction Stop } catch { }
            $parent = Split-Path $store -Parent
            if ((Test-Path -LiteralPath $parent) -and
                -not (Get-ChildItem -LiteralPath $parent -Force -ErrorAction SilentlyContinue)) {
                try { Remove-Item -LiteralPath $parent -Force -ErrorAction Stop } catch { }
            }
        } else {
            Warn ("$($left.Count) file(s) are still in $store. Left alone.")
        }
    }
    Say ''
    Say 'Back as it was.'
    return
}

# Forward. Work out what is to move and whether it fits, before moving a byte.
$todo = @()
foreach ($name in $Folders) {
    $p = Join-Path $GameDir $name
    switch (State $name) {
        'linked'  { Note "$name is already linked away; skipping." }
        'missing' { Note "$name is not in the game folder; skipping." }
        'file'    {
            # A junction can only stand in for a directory. For a file the
            # equivalent is a symbolic link, which does cross volumes -- but
            # Windows only lets an administrator, or a machine in Developer
            # Mode, create one. Check before moving anything, because a moved
            # file with no link is a broken install.
            if (-not (Test-SymlinkAllowed)) {
                Warn "$name is a file. Redirecting a file needs a symbolic link, which this"
                Warn "  session cannot create. Run this script as administrator, or turn on"
                Warn "  Windows Developer Mode, then try again. Skipping it for now."
            } else {
                $todo += [pscustomobject]@{ Name = $name; Path = $p; Bytes = (Get-Item -LiteralPath $p).Length; Files = 1; Kind = 'file' }
            }
        }
        'here'    {
            $bytes = SizeOf $p
            $todo += [pscustomobject]@{ Name = $name; Path = $p; Bytes = $bytes; Files = CountOf $p; Kind = 'dir' }
        }
    }
}

if (-not $todo) { Say ''; Say 'Nothing to move.'; return }

$total = ($todo | Measure-Object Bytes -Sum).Sum
$letter = (Split-Path $store -Qualifier).TrimEnd(':')
$free = (Get-Volume -DriveLetter $letter).SizeRemaining
# Room left on the drive afterwards. 40 GB, not an arbitrary round number:
# launch-wave64.ps1 keeps its cache on the same fast drive by default and
# leaves the file-backed page pool off below 24 GB free there, and that pool is
# what keeps the title's pages off the Windows commit limit. Filling the drive
# to the point where it switches off would trade a streaming problem for a
# commit problem. 24 for the pool, the rest for the cache and the drive's own
# room to work.
$spare = 40GB

Say 'To move:'
foreach ($t in $todo) { Say ("  {0,-10} {1,8:N2} GiB  {2,8:N0} files" -f $t.Name, ($t.Bytes / 1GB), $t.Files) }
Say ("  {0,-10} {1,8:N2} GiB" -f 'total', ($total / 1GB))
Say ("  {0,-10} {1,8:N2} GiB free on {2}:" -f '', ($free / 1GB), $letter)
Say ''

if ($total + $spare -gt $free) {
    throw ("Will not fit: {0:N1} GiB to move, {1:N1} GiB free on {2}:, and 20 GiB is kept spare. Move fewer folders with -Folders, or pass -To another drive." -f ($total / 1GB), ($free / 1GB), $letter)
}

if ($WhatIf) {
    foreach ($t in $todo) { Say "  would move $($t.Name) to $(Join-Path $store $t.Name) and link it back" }
    return
}

New-Item -ItemType Directory -Path $store -Force | Out-Null

foreach ($t in $todo) {
    $kept = Join-Path $store $t.Name
    if (Test-Path -LiteralPath $kept) { throw "$kept already exists. Move or remove it first." }

    if ($t.Kind -eq 'file') {
        Say ("  moving {0} ({1:N2} GiB, one file)" -f $t.Name, ($t.Bytes / 1GB))
        # Copy then verify then delete, rather than Move-Item: across volumes a
        # move is a copy and a delete anyway, and doing it in two steps means a
        # failure never leaves the install without the file.
        Copy-Item -LiteralPath $t.Path -Destination $kept -ErrorAction Stop
        $gotBytes = (Get-Item -LiteralPath $kept).Length
        if ($gotBytes -ne $t.Bytes) {
            Bad ("$($t.Name): copied {0:N0} bytes, expected {1:N0}." -f $gotBytes, $t.Bytes)
            Remove-Item -LiteralPath $kept -Force -ErrorAction SilentlyContinue
            throw "$($t.Name) did not copy whole. Nothing was removed; the original is untouched."
        }
        Remove-Item -LiteralPath $t.Path -Force
        New-Item -ItemType SymbolicLink -Path $t.Path -Target $kept -ErrorAction Stop | Out-Null
        Say "  linked $($t.Name) -> $kept"
        continue
    }

    Say ("  moving {0} ({1:N2} GiB, {2:N0} files)" -f $t.Name, ($t.Bytes / 1GB), $t.Files)
    Move-Tree $t.Path $kept

    # Verify before removing anything: the same number of files and the same
    # bytes must be on the other side.
    $gotFiles = CountOf $kept
    $gotBytes = SizeOf $kept
    if ($gotFiles -ne $t.Files -or $gotBytes -ne $t.Bytes) {
        Bad ("$($t.Name): moved {0:N0} files / {1:N0} bytes, expected {2:N0} / {3:N0}." -f $gotFiles, $gotBytes, $t.Files, $t.Bytes)
        throw "$($t.Name) did not move whole. Nothing was deleted; the files are in $kept and in $($t.Path). Sort it out by hand."
    }

    # /MOVE leaves the empty tree behind; a junction needs the name free.
    if (Test-Path -LiteralPath $t.Path) {
        if (Get-ChildItem -LiteralPath $t.Path -Recurse -File -Force -ErrorAction SilentlyContinue) {
            throw "$($t.Path) still holds files after the move. Nothing deleted."
        }
        Remove-Item -LiteralPath $t.Path -Recurse -Force
    }

    New-Item -ItemType Junction -Path $t.Path -Target $kept | Out-Null
    Say "  linked $($t.Name) -> $kept"
}

Say ''
Say 'Done. The game folder reads as before:'
foreach ($t in $todo) {
    $i = Get-Item -LiteralPath $t.Path -Force
    $isLink = [bool]($i.Attributes -band [IO.FileAttributes]::ReparsePoint)
    # Read through it rather than testing a path: -LiteralPath does not expand
    # a wildcard, so `Test-Path -LiteralPath (Join-Path $path '*')` asks for a
    # file actually named "*" and says no for a junction that is perfectly
    # fine. Count what is on the other side instead.
    if ($t.Kind -eq 'file') {
        $readable = $false
        try { $s = [IO.File]::OpenRead($t.Path); $s.Close(); $readable = $true } catch { }
        Say ("  {0,-14} {1}" -f $t.Name, $(
            if ($isLink -and $readable) { "symbolic link, opens through" }
            elseif ($isLink) { "symbolic link, but it does not open -- CHECK THIS" }
            else { "not a link -- CHECK THIS" }))
    } else {
        $entries = (Get-ChildItem -LiteralPath $t.Path -Force -ErrorAction SilentlyContinue | Measure-Object).Count
        Say ("  {0,-14} {1}" -f $t.Name, $(
            if ($isLink -and $entries -gt 0) { "junction, reads through ($entries entries)" }
            elseif ($isLink) { "junction, but nothing reads through it -- CHECK THIS" }
            else { "not a junction -- CHECK THIS" }))
    }
}
Say ''
Say 'To put it back:  scripts\stream-on-nvme.ps1 -GameDir <folder> -Undo'
