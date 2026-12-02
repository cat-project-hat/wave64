<#
.SYNOPSIS
  Sorts captured frames into the ones worth looking at, so a flicker or a
  missing texture is found without opening two hundred images by hand.

.DESCRIPTION
  -Capture saves a PNG every few seconds. Most are the same scene and say
  nothing. Two things do:

  1. How much detail a frame holds. A scene whose textures have not arrived is
     flat colour over large areas, and a PNG of it compresses far smaller than
     the same scene textured. File size per pixel is a crude but honest proxy,
     and it needs no image decoding: a menu or a loading screen lands near the
     bottom, a textured world near the top.

  2. How much a frame differs from the one before it. Scenery that flickers
     between levels of detail makes consecutive captures jump in size while the
     camera barely moves. A run of frames whose sizes swing back and forth is
     where to look.

  This does not decide whether a frame is right. It says which frames to open.

.PARAMETER Path
  The captures folder. profile\logs\captures if not given.

.PARAMETER Since
  Only frames written in the last N minutes, so an earlier run's captures do
  not mix in. Default 60. Pass 0 for all of them.

.PARAMETER Top
  How many of the most-detailed and most-jumpy frames to name. Default 6.
#>
[CmdletBinding()]
param(
    [string]$Path,
    [int]$Since = 60,
    [int]$Top = 6
)

$ErrorActionPreference = 'Stop'

if (-not $Path) { $Path = Join-Path (Split-Path $PSScriptRoot -Parent) 'profile\logs\captures' }
if (-not (Test-Path -LiteralPath $Path)) { throw "No such folder: $Path" }

$files = Get-ChildItem -LiteralPath $Path -File -Filter *.png | Sort-Object LastWriteTime
if ($Since -gt 0) {
    $cut = (Get-Date).AddMinutes(-$Since)
    $files = @($files | Where-Object { $_.LastWriteTime -ge $cut })
}
if (-not $files) { throw "No PNGs in $Path from the last $Since minutes." }

Write-Host ''
Write-Host ("Captures  {0}" -f $Path)
Write-Host ("Frames    {0:N0}, from {1} to {2}" -f $files.Count,
    $files[0].LastWriteTime.ToString('HH:mm:ss'), $files[-1].LastWriteTime.ToString('HH:mm:ss'))

$kb = $files | ForEach-Object { $_.Length / 1KB }
$mean = ($kb | Measure-Object -Average).Average
$min = ($kb | Measure-Object -Minimum).Minimum
$max = ($kb | Measure-Object -Maximum).Maximum
Write-Host ("Size      {0:N0} KB smallest, {1:N0} KB mean, {2:N0} KB largest" -f $min, $mean, $max)
Write-Host ''

# A frame near the floor is almost certainly a menu or a loading screen: flat
# colour compresses to nothing. Say how many there are rather than listing them.
$floor = $min * 1.25
$flat = @($files | Where-Object { ($_.Length / 1KB) -le $floor })
Write-Host ("{0:N0} frames are within 25% of the smallest. Those are flat screens --" -f $flat.Count)
Write-Host  "a menu, a loading screen, or a scene with nothing drawn yet."
Write-Host ''

Write-Host "Most detail -- open these first to judge whether the world is textured:"
$files | Sort-Object Length -Descending | Select-Object -First $Top | ForEach-Object {
    Write-Host ("  {0,-22} {1,7:N0} KB  {2}" -f $_.Name, ($_.Length / 1KB), $_.LastWriteTime.ToString('HH:mm:ss'))
}
Write-Host ''

# Consecutive jumps. Scenery swapping detail between captures shows up as a
# large change in size with no change in scene.
if ($files.Count -ge 3) {
    $jumps = for ($i = 1; $i -lt $files.Count; $i++) {
        $a = $files[$i - 1].Length / 1KB
        $b = $files[$i].Length / 1KB
        if ($a -gt 0) {
            [pscustomobject]@{
                Name   = $files[$i].Name
                Prev   = $files[$i - 1].Name
                Change = [math]::Abs($b - $a) / $a
                From   = $a
                To     = $b
            }
        }
    }
    Write-Host "Biggest change from one capture to the next -- a pair that swings here,"
    Write-Host "with the camera barely moved, is what scenery changing detail looks like:"
    $jumps | Sort-Object Change -Descending | Select-Object -First $Top | ForEach-Object {
        Write-Host ("  {0,-22} {1,7:P0}  {2:N0} -> {3:N0} KB  (after {4})" -f `
            $_.Name, $_.Change, $_.From, $_.To, $_.Prev)
    }
    Write-Host ''
}

Write-Host 'Size is a proxy, not a verdict. It says which frames to open, not'
Write-Host 'whether one is right. Open the named ones and look.'
Write-Host ''
