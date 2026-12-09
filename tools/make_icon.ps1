# Draws the project icon: shellext\logo.png (512x512) - a play button inside four corners pointing inward,
# white on a violet-to-pink gradient. shellext\build.ps1 makes the package logos from it; the README shows it too.
#   powershell -ExecutionPolicy Bypass -File tools\make_icon.ps1
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$out = Join-Path (Split-Path -Parent $PSScriptRoot) 'shellext\logo.png'
$N = 512
$K = 2                                  # drawn twice as big and scaled down: smoother edges

function RoundRect([float]$X, [float]$Y, [float]$W, [float]$H, [float]$R) {
    $p = New-Object Drawing.Drawing2D.GraphicsPath
    $d = 2 * $R
    $p.AddArc($X, $Y, $d, $d, 180, 90)
    $p.AddArc($X + $W - $d, $Y, $d, $d, 270, 90)
    $p.AddArc($X + $W - $d, $Y + $H - $d, $d, $d, 0, 90)
    $p.AddArc($X, $Y + $H - $d, $d, $d, 90, 90)
    $p.CloseFigure()
    return $p
}
function Pt([float]$X, [float]$Y) { New-Object Drawing.PointF $X, $Y }

$big = New-Object Drawing.Bitmap ($N * $K), ($N * $K), ([Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [Drawing.Graphics]::FromImage($big)
$g.SmoothingMode = 'AntiAlias'
$g.PixelOffsetMode = 'HighQuality'
$g.ScaleTransform($K, $K)

# the tile
$grad = New-Object Drawing.Drawing2D.LinearGradientBrush (Pt 0 0), (Pt $N $N), ([Drawing.ColorTranslator]::FromHtml('#7C3AED')), ([Drawing.ColorTranslator]::FromHtml('#DB2777'))
$tile = RoundRect 0 0 $N $N 112
$g.FillPath($grad, $tile)
# a soft light from the top, inside the tile
$shine = New-Object Drawing.Drawing2D.LinearGradientBrush (Pt 0 -1), (Pt 0 ($N / 2)), ([Drawing.Color]::FromArgb(46, 255, 255, 255)), ([Drawing.Color]::FromArgb(0, 255, 255, 255))
$g.SetClip($tile)
$g.FillRectangle($shine, 0, 0, $N, $N / 2)
$g.ResetClip()

$white = [Drawing.Color]::White
$pen = New-Object Drawing.Pen $white, 36
$pen.StartCap = 'Round'; $pen.EndCap = 'Round'; $pen.LineJoin = 'Round'
# four corners pointing inward ("make smaller"): the bend of each one faces the middle
foreach ($c in @(@(150, 150, -1, -1), @(362, 150, 1, -1), @(150, 362, -1, 1), @(362, 362, 1, 1))) {
    $x = $c[0]; $y = $c[1]; $dx = $c[2] * 64; $dy = $c[3] * 64
    $g.DrawLines($pen, [Drawing.PointF[]]@((Pt $x ($y + $dy)), (Pt $x $y), (Pt ($x + $dx) $y)))
}
# the play button: a triangle with rounded corners
$tri = [Drawing.PointF[]]@((Pt 224 202), (Pt 224 310), (Pt 316 256))
$g.FillPolygon((New-Object Drawing.SolidBrush $white), $tri)
$round = New-Object Drawing.Pen $white, 26
$round.LineJoin = 'Round'
$g.DrawPolygon($round, $tri)
$g.Dispose()

$bmp = New-Object Drawing.Bitmap $N, $N, ([Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [Drawing.Graphics]::FromImage($bmp)
$g.InterpolationMode = 'HighQualityBicubic'
$g.PixelOffsetMode = 'HighQuality'
$g.DrawImage($big, 0, 0, $N, $N)
$g.Dispose(); $big.Dispose()
$bmp.Save($out, [Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()
Write-Host "Drawn: $out"
