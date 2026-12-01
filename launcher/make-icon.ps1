# Draws wave64.ico from the mark, at every size Windows asks for.
#
# Generated rather than committed: the shape lives in code, in one place, so
# the icon can never drift from what the application draws. build.ps1 runs this
# when the icon is missing.
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File .\launcher\make-icon.ps1

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$here = Split-Path $MyInvocation.MyCommand.Path -Parent
$out  = Join-Path $here 'wave64.ico'
$sizes = 16, 20, 24, 32, 40, 48, 64, 128, 256

$amd     = [System.Drawing.ColorTranslator]::FromHtml('#ED1C24')
$amdDeep = [System.Drawing.ColorTranslator]::FromHtml('#7A0D12')

# One half-wave as a Bezier run, mirrored by $dir.
function Get-Half([single]$cx, [single]$cy, [single]$r, [int]$dir, [single]$reach) {
    $amp = $r * 0.62 * $dir
    $x0 = $cx - $reach; $x1 = $cx; $x2 = $cx + $reach
    @(
        [System.Drawing.PointF]::new($x0, $cy)
        [System.Drawing.PointF]::new($x0 + ($x1 - $x0) * 0.33, $cy - $amp)
        [System.Drawing.PointF]::new($x0 + ($x1 - $x0) * 0.67, $cy - $amp)
        [System.Drawing.PointF]::new($x1, $cy)
        [System.Drawing.PointF]::new($x1 + ($x2 - $x1) * 0.33, $cy + $amp)
        [System.Drawing.PointF]::new($x1 + ($x2 - $x1) * 0.67, $cy + $amp)
        [System.Drawing.PointF]::new($x2, $cy)
    )
}

$pngs = @{}
foreach ($s in $sizes) {
    $bmp = New-Object System.Drawing.Bitmap($s, $s, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.Clear([System.Drawing.Color]::Transparent)

    $cx = $s / 2.0; $cy = $s / 2.0
    # The ring thins relative to the circle as the icon grows, so the mark stays
    # legible at 16 px without looking heavy at 256.
    $r      = $s * 0.38
    $ring   = [Math]::Max(1.0, $s * 0.075)
    $stroke = [Math]::Max(1.4, $s * 0.115)
    $reach  = $r * 1.15

    $pen = New-Object System.Drawing.Pen($amd, [single]$ring)
    $g.DrawEllipse($pen, [single]($cx - $r), [single]($cy - $r), [single]($r * 2), [single]($r * 2))
    $pen.Dispose()

    $pen = New-Object System.Drawing.Pen($amd, [single]$stroke)
    $pen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $pen.EndCap   = [System.Drawing.Drawing2D.LineCap]::Round
    $g.DrawBeziers($pen, (Get-Half $cx $cy $r -1 $reach))
    $pen.Dispose()

    $pen = New-Object System.Drawing.Pen($amdDeep, [single]$stroke)
    $pen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $pen.EndCap   = [System.Drawing.Drawing2D.LineCap]::Round
    $g.DrawBeziers($pen, (Get-Half $cx $cy $r 1 $reach))
    $pen.Dispose()

    $g.Dispose()
    $ms = New-Object System.IO.MemoryStream
    $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
    $pngs[$s] = $ms.ToArray()
    $ms.Dispose()
}

# ICO container. Every entry is a PNG, which Windows Vista and later read for
# any size; the width and height bytes are 0 for 256, as the format requires.
$fs = [System.IO.File]::Create($out)
$w  = New-Object System.IO.BinaryWriter($fs)
try {
    $w.Write([uint16]0)              # reserved
    $w.Write([uint16]1)              # type: icon
    $w.Write([uint16]$sizes.Count)

    $offset = 6 + 16 * $sizes.Count
    foreach ($s in $sizes) {
        $w.Write([byte]($(if ($s -ge 256) { 0 } else { $s })))
        $w.Write([byte]($(if ($s -ge 256) { 0 } else { $s })))
        $w.Write([byte]0)            # palette size
        $w.Write([byte]0)            # reserved
        $w.Write([uint16]1)          # colour planes
        $w.Write([uint16]32)         # bits per pixel
        $w.Write([uint32]$pngs[$s].Length)
        $w.Write([uint32]$offset)
        $offset += $pngs[$s].Length
    }
    foreach ($s in $sizes) { $w.Write($pngs[$s]) }
}
finally { $w.Dispose(); $fs.Dispose() }

$kb = [math]::Round((Get-Item $out).Length / 1KB, 1)
Write-Host "Wrote $out ($kb KB, $($sizes.Count) sizes: $($sizes -join ', '))" -ForegroundColor Green
