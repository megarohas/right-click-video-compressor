# Draws the README pictures in English and in Russian:
#   docs/menu.png, docs/menu.ru.png       - the item in the Windows 11 File Explorer menu (a folder, three videos);
#   docs/console.png, docs/console.ru.png - the window of the batch file: the plan and the first files;
#   docs/social-preview.png               - the 1280x640 picture of link previews
#                                           (GitHub: Settings -> General -> Social preview).
# These are illustrations with the program's own texts, not screenshots: there are no real paths or names in
# them, and they can be redrawn after a change.
#   powershell -ExecutionPolicy Bypass -File tools\make_readme_images.ps1
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$root = Split-Path -Parent $PSScriptRoot
$docs = Join-Path $root 'docs'
[void][IO.Directory]::CreateDirectory($docs)
$S = 2   # drawn twice as big: the README shows the picture at half size, and the text stays sharp

$Text = @{
    en = @{
        Rows1 = 'Documents', 'Vacation 2026', 'Photos'
        Folder = 'Compress all videos in folder and subfolders'; Three = 'Compress 3 videos'
        Menu = 'Open', 'Open in new window', 'Properties', 'Show more options'
        Subs = 'Downscale to 1200 px wide', 'Keep original resolution'
        Console = @(
            @('Checking files: 14 of 14', 'Gray'),
            @('', 'Gray'),
            @('Folder: D:\Videos\Vacation 2026 (with subfolders)', 'Cyan'),
            @('To compress: 12 file(s), 18.6 GB, 1 h 47 min of video', 'White'),
            @('Skipped (2): already compressed by this script', 'DarkGray'),
            @('Settings: width up to 1200, CQ 26, 10-bit; the result must be at least 10 percent smaller than the source.', 'Gray'),
            @('Once the result is verified, the source is deleted permanently, not to the Recycle Bin.', 'Yellow'),
            @('Press Enter to start, close the window to cancel:', 'Gray'),
            @('[1/12] Day 1\IMG_4120.MOV  (2.1 GB, 12 min 4 s)', 'White'),
            @('   OK: 2.1 GB -> 296 MB (-86 percent), source deleted', 'Green'),
            @('   about 9 min 40 s left', 'DarkGray'),
            @('[2/12] Day 1\IMG_4133.MOV  (1.4 GB, 8 min 10 s)', 'White'),
            @('frame= 7310 fps=301 q=26.0 size=   98304KiB time=00:04:03.67 bitrate=3306.5kbits/s speed=10.1x', 'Gray'))
    }
    ru = @{
        Rows1 = 'Документы', 'Отпуск 2026', 'Фото'
        Folder = 'Сжать все видео в папке и подпапках'; Three = 'Сжать 3 видео'
        Menu = 'Открыть', 'Открыть в новом окне', 'Свойства', 'Показать дополнительные параметры'
        Subs = 'Уменьшить до 1200 по ширине', 'В исходном разрешении'
        Console = @(
            @('Смотрю файлы: 14 из 14', 'Gray'),
            @('', 'Gray'),
            @('Папка: D:\Видео\Отпуск 2026 (вместе с подпапками)', 'Cyan'),
            @('Сжать: 12 файл(ов), 18,6 ГБ, 1 ч 47 мин видео', 'White'),
            @('Пропуск (2): уже сжат этим скриптом', 'DarkGray'),
            @('Настройки: ширина до 1200, CQ 26, 10 бит; результат должен быть легче исходника хотя бы на 10 процентов.', 'Gray'),
            @('После проверки результата исходник удаляется насовсем, мимо Корзины.', 'Yellow'),
            @('Enter - начать, закрыть окно - отмена:', 'Gray'),
            @('[1/12] День 1\IMG_4120.MOV  (2,1 ГБ, 12 мин 4 с)', 'White'),
            @('   OK: 2,1 ГБ -> 296 МБ (-86 процентов), исходник удалён', 'Green'),
            @('   осталось примерно 9 мин 40 с', 'DarkGray'),
            @('[2/12] День 1\IMG_4133.MOV  (1,4 ГБ, 8 мин 10 с)', 'White'),
            @('frame= 7310 fps=301 q=26.0 size=   98304KiB time=00:04:03.67 bitrate=3306.5kbits/s speed=10.1x', 'Gray'))
    }
}

if (-not ('VcImages.Icons' -as [type])) {
    Add-Type -Namespace VcImages -Name Icons -MemberDefinition @'
[DllImport("shell32.dll", CharSet = CharSet.Unicode)]
public static extern int SHDefExtractIconW(string file, int index, uint flags, out IntPtr large, out IntPtr small, uint sizes);
[DllImport("user32.dll")] public static extern bool DestroyIcon(IntPtr h);
'@
}

function Col([string]$Hex, [int]$Alpha = 255) { [Drawing.Color]::FromArgb($Alpha, [Drawing.ColorTranslator]::FromHtml($Hex)) }
function Brush([string]$Hex, [int]$Alpha = 255) { New-Object Drawing.SolidBrush (Col $Hex $Alpha) }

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

function New-Canvas([int]$W, [int]$H) {
    $bmp = New-Object Drawing.Bitmap ($W * $S), ($H * $S), ([Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'
    $g.InterpolationMode = 'HighQualityBicubic'
    $g.PixelOffsetMode = 'HighQuality'
    $g.TextRenderingHint = 'AntiAliasGridFit'
    $g.ScaleTransform($S, $S)
    return @{ Bmp = $bmp; G = $g }
}

# The "Videos" icon from imageres.dll - the one the menu item shows.
function Get-VideoIcon {
    $large = [IntPtr]::Zero; $small = [IntPtr]::Zero
    $hr = [VcImages.Icons]::SHDefExtractIconW("$env:SystemRoot\System32\imageres.dll", -189, 0, [ref]$large, [ref]$small,
                                             [uint32](32 -bor (16 -shl 16)))
    if ($hr -ne 0 -or $large -eq [IntPtr]::Zero) { throw 'Cannot extract the icon imageres.dll,-189' }
    try { return [Drawing.Icon]::FromHandle($large).ToBitmap() }
    finally {
        [void][VcImages.Icons]::DestroyIcon($large)
        if ($small -ne [IntPtr]::Zero) { [void][VcImages.Icons]::DestroyIcon($small) }
    }
}

$ui     = New-Object Drawing.Font 'Segoe UI', 13.5, ([Drawing.GraphicsUnit]::Pixel)
$glyphs = New-Object Drawing.Font 'Segoe Fluent Icons', 15, ([Drawing.GraphicsUnit]::Pixel)
$small  = New-Object Drawing.Font 'Segoe Fluent Icons', 10, ([Drawing.GraphicsUnit]::Pixel)
$mono   = New-Object Drawing.Font 'Cascadia Mono', 13, ([Drawing.GraphicsUnit]::Pixel)
$title  = New-Object Drawing.Font 'Segoe UI', 12, ([Drawing.GraphicsUnit]::Pixel)
$white  = Brush '#FFFFFF'
$dim    = Brush '#D0D0D0'
$fmtMid = New-Object Drawing.StringFormat
$fmtMid.LineAlignment = 'Center'
$fmtMid.FormatFlags = 'NoWrap'
$fmtCtr = New-Object Drawing.StringFormat
$fmtCtr.LineAlignment = 'Center'
$fmtCtr.Alignment = 'Center'
$videoIcon = Get-VideoIcon
$measure = [Drawing.Graphics]::FromImage((New-Object Drawing.Bitmap 1, 1))

function Text-Width([string[]]$Texts) {
    $w = 0
    foreach ($t in $Texts) { $w = [Math]::Max($w, $measure.MeasureString($t, $ui).Width) }
    return [Math]::Ceiling($w)
}

function Draw-Shadow($G, [float]$X, [float]$Y, [float]$W, [float]$H) {
    for ($i = 12; $i -ge 1; $i--) {
        $b = Brush '#000000' ([int](7 - $i * 0.45))
        $G.FillPath($b, (RoundRect ($X - $i) ($Y - $i + 6) ($W + 2 * $i) ($H + 2 * $i) (8 + $i)))
    }
}

# The icons of File Explorer rows: a folder and a video file.
function Draw-Folder($G, [float]$X, [float]$Y) {
    $back = New-Object Drawing.Drawing2D.GraphicsPath
    $back.AddLines([Drawing.PointF[]]@(
        (New-Object Drawing.PointF $X, ($Y + 1.5)), (New-Object Drawing.PointF ($X + 6.5), ($Y + 1.5)),
        (New-Object Drawing.PointF ($X + 8.5), ($Y + 3.5)), (New-Object Drawing.PointF ($X + 18), ($Y + 3.5)),
        (New-Object Drawing.PointF ($X + 18), ($Y + 15)), (New-Object Drawing.PointF $X, ($Y + 15))))
    $back.CloseFigure()
    $G.FillPath((Brush '#D9A520'), $back)
    $G.FillPath((Brush '#F4C542'), (RoundRect $X ($Y + 5) 18 10 1.5))
}
function Draw-VideoFile($G, [float]$X, [float]$Y) {
    $p = New-Object Drawing.Drawing2D.GraphicsPath
    $p.AddLines([Drawing.PointF[]]@(
        (New-Object Drawing.PointF ($X + 2), $Y), (New-Object Drawing.PointF ($X + 11), $Y),
        (New-Object Drawing.PointF ($X + 15), ($Y + 4)), (New-Object Drawing.PointF ($X + 15), ($Y + 17)),
        (New-Object Drawing.PointF ($X + 2), ($Y + 17))))
    $p.CloseFigure()
    $G.FillPath((Brush '#E8E8E8'), $p)
    $G.FillPolygon((Brush '#3B82D6'), [Drawing.PointF[]]@(
        (New-Object Drawing.PointF ($X + 6.5), ($Y + 6.5)), (New-Object Drawing.PointF ($X + 6.5), ($Y + 13.5)),
        (New-Object Drawing.PointF ($X + 12), ($Y + 10))))
}

# A File Explorer row: an icon, a name, the selection.
function Draw-Row($G, [float]$X, [float]$Y, [string]$Name, [string]$Kind, [bool]$Selected) {
    if ($Selected) {
        $G.FillPath((Brush '#3F4D5E'), (RoundRect $X $Y 230 28 4))
        $G.FillPath((Brush '#60CDFF'), (RoundRect ($X + 0.5) ($Y + 8) 3 12 1.5))
    }
    if ($Kind -eq 'folder') { Draw-Folder $G ($X + 12) ($Y + 6) } else { Draw-VideoFile $G ($X + 13) ($Y + 5.5) }
    $G.DrawString($Name, $ui, $white, (New-Object Drawing.RectangleF ($X + 40), $Y, 190, 28), $fmtMid)
}

# A Windows 11 menu: a row of buttons at the top (optional), items, separators, a highlighted item.
# An item: @{ T = text; I = a Segoe Fluent Icons code or 'video'; Sub = $true - has a submenu } or 'sep'.
function Draw-Menu($G, [float]$X, [float]$Y, [float]$W, $Items, [int]$Hover, [bool]$TopRow, [bool]$IconCol = $true) {
    $h = 8 + $(if ($TopRow) { 44 } else { 0 })
    foreach ($it in $Items) { $h += $(if ($it -eq 'sep') { 9 } else { 34 }) }
    Draw-Shadow $G $X $Y $W $h
    $G.FillPath((Brush '#2C2C2C'), (RoundRect $X $Y $W $h 8))
    $G.DrawPath((New-Object Drawing.Pen (Col '#4A4A4A'), 1), (RoundRect $X $Y $W $h 8))
    $cy = $Y + 4
    if ($TopRow) {
        $codes = 0xE8C6, 0xE8C8, 0xE8AC, 0xE72D, 0xE74D    # cut, copy, rename, share, delete
        for ($i = 0; $i -lt $codes.Count; $i++) {
            $G.DrawString([string][char]$codes[$i], $glyphs, $dim, (New-Object Drawing.RectangleF ($X + 8 + $i * 44), $cy, 44, 40), $fmtCtr)
        }
        $cy += 44
        $G.DrawLine((New-Object Drawing.Pen (Col '#454545'), 1), $X + 1, $cy - 2, $X + $W - 1, $cy - 2)
    }
    $hoverRect = $null
    for ($k = 0; $k -lt $Items.Count; $k++) {
        $it = $Items[$k]
        if ($it -eq 'sep') {
            $G.DrawLine((New-Object Drawing.Pen (Col '#454545'), 1), $X + 1, $cy + 4.5, $X + $W - 1, $cy + 4.5)
            $cy += 9; continue
        }
        if ($k -eq $Hover) {
            $G.FillPath((Brush '#3D3D3D'), (RoundRect ($X + 4) $cy ($W - 8) 34 4))
            $hoverRect = New-Object Drawing.RectangleF $X, $cy, $W, 34
        }
        if ($it.I -eq 'video') { $G.DrawImage($videoIcon, $X + 16, $cy + 9, 16, 16) }
        elseif ($it.I) { $G.DrawString([string][char]$it.I, $glyphs, $white, (New-Object Drawing.RectangleF ($X + 12), $cy, 24, 34), $fmtCtr) }
        $tx = $(if ($IconCol) { 44 } else { 16 })
        $G.DrawString($it.T, $ui, $white, (New-Object Drawing.RectangleF ($X + $tx), $cy, ($W - $tx - 32), 34), $fmtMid)
        if ($it.Sub) { $G.DrawString([string][char]0xE76C, $small, $white, (New-Object Drawing.RectangleF ($X + $W - 30), $cy, 20, 34), $fmtCtr) }
        $cy += 34
    }
    return @{ Hover = $hoverRect; Bottom = $Y + $h }
}

# Rows of File Explorer, the menu of the selection and its submenu. Returns the bottom of the menu.
function Draw-Scene($G, [float]$Top, $Rows, [string]$Title, $L, [float]$MenuW, [float]$SubW) {
    for ($i = 0; $i -lt $Rows.Count; $i++) { Draw-Row $G 24 ($Top + $i * 30) $Rows[$i][0] $Rows[$i][1] $Rows[$i][2] }
    $items = @(
        @{ T = $L.Menu[0]; I = 0xE8E5 },
        @{ T = $L.Menu[1]; I = 0xE8A7 },
        @{ T = $Title; I = 'video'; Sub = $true },
        @{ T = $L.Menu[2]; I = 0xE90F },
        'sep',
        @{ T = $L.Menu[3]; I = 0xE712 })
    $m = Draw-Menu $G 176 ($Top + 50) $MenuW $items 2 $true
    $subs = @(@{ T = $L.Subs[0] }, @{ T = $L.Subs[1] })
    $null = Draw-Menu $G (176 + $MenuW - 4) ($m.Hover.Y - 4) $SubW $subs -1 $false $false
    return $m.Bottom
}

foreach ($lang in 'en', 'ru') {
    $L = $Text[$lang]
    $suffix = if ($lang -eq 'en') { '' } else { '.ru' }

    # ------------------------------------------------------------ docs/menu*.png
    $menuW = [Math]::Max(330, (Text-Width (@($L.Folder) + $L.Menu)) + 44 + 40)
    $subW = (Text-Width $L.Subs) + 16 + 40
    $W = [int](176 + $menuW - 4 + $subW + 24)
    $H = 660
    $c = New-Canvas $W $H
    $g = $c.G
    $g.FillPath((Brush '#191919'), (RoundRect 0 0 $W $H 12))
    $rows = @(@($L.Rows1[0], 'folder', $false), @($L.Rows1[1], 'folder', $true), @($L.Rows1[2], 'folder', $false))
    $bottom = Draw-Scene $g 22 $rows $L.Folder $L $menuW $subW
    $rows = @(@('IMG_4120.MOV', 'video', $true), @('IMG_4133.MOV', 'video', $true), @('IMG_4170.MOV', 'video', $true))
    $null = Draw-Scene $g ($bottom + 30) $rows $L.Three $L $menuW $subW
    $c.Bmp.Save((Join-Path $docs "menu$suffix.png"), [Drawing.Imaging.ImageFormat]::Png)
    $g.Dispose(); $c.Bmp.Dispose()

    # ------------------------------------------------------------ docs/console*.png
    $pal = @{ Gray = '#CCCCCC'; White = '#F2F2F2'; Cyan = '#61D6D6'; Green = '#16C60C'; Yellow = '#F9F1A5'; DarkGray = '#767676' }
    $lines = $L.Console
    $textW = 0
    foreach ($l in $lines) { $textW = [Math]::Max($textW, $measure.MeasureString($l[0], $mono).Width) }
    $W = [Math]::Max(890, [int][Math]::Ceiling($textW) + 30); $lineH = 19
    $H = 36 + 16 + $lines.Count * $lineH + 14
    $c = New-Canvas $W $H
    $g = $c.G
    $g.FillPath((Brush '#0C0C0C'), (RoundRect 0 0 $W $H 8))
    $g.FillPath((Brush '#202020'), (RoundRect 0 0 $W 36 8))
    $g.FillRectangle((Brush '#202020'), 0, 20, $W, 16)
    $g.DrawString([string][char]0xE756, $glyphs, $white, (New-Object Drawing.RectangleF 10, 0, 22, 36), $fmtCtr)   # a console glyph
    $g.DrawString('convert.bat', $title, $white, (New-Object Drawing.RectangleF 38, 0, 300, 36), $fmtMid)
    $codes = 0xE921, 0xE922, 0xE8BB
    for ($i = 0; $i -lt 3; $i++) {
        $g.DrawString([string][char]$codes[$i], $small, $white, (New-Object Drawing.RectangleF ($W - 138 + $i * 46), 0, 46, 36), $fmtCtr)
    }
    $y = 36 + 10
    foreach ($l in $lines) {
        $g.DrawString($l[0], $mono, (Brush $pal[$l[1]]), 12, $y)
        $y += $lineH
    }
    $g.DrawPath((New-Object Drawing.Pen (Col '#3A3A3A'), 1), (RoundRect 0 0 $W $H 8))
    $c.Bmp.Save((Join-Path $docs "console$suffix.png"), [Drawing.Imaging.ImageFormat]::Png)
    $g.Dispose(); $c.Bmp.Dispose()
}
# ---------------------------------------------------------------- docs/social-preview.png
function Draw-Glow($G, [float]$X, [float]$Y, [float]$R, [string]$Hex, [int]$Alpha) {
    $p = New-Object Drawing.Drawing2D.GraphicsPath
    $p.AddEllipse($X - $R, $Y - $R, 2 * $R, 2 * $R)
    $b = New-Object Drawing.Drawing2D.PathGradientBrush $p
    $b.CenterColor = Col $Hex $Alpha
    $b.SurroundColors = [Drawing.Color[]]@((Col $Hex 0))
    $G.FillPath($b, $p)
}
$L = $Text.en
$W = 1280; $H = 640
$c = New-Canvas $W $H
$g = $c.G
$g.FillRectangle((New-Object Drawing.Drawing2D.LinearGradientBrush (New-Object Drawing.PointF 0, 0), (New-Object Drawing.PointF $W, $H), (Col '#1B1230'), (Col '#09090F')), 0, 0, $W, $H)
Draw-Glow $g 760 470 520 '#7C3AED' 90
Draw-Glow $g 1180 90 360 '#DB2777' 60
$logo = [Drawing.Image]::FromFile((Join-Path $root 'shellext\logo.png'))
$g.DrawImage($logo, 60, 44, 92, 92)
$logo.Dispose()
$big = New-Object Drawing.Font 'Segoe UI', 54, ([Drawing.FontStyle]::Bold), ([Drawing.GraphicsUnit]::Pixel)
$g.DrawString('Right-Click Video Compressor', $big, $white, (New-Object Drawing.RectangleF 170, 44, 1080, 92), $fmtMid)
$tag = New-Object Drawing.Font 'Segoe UI', 26, ([Drawing.GraphicsUnit]::Pixel)
$g.DrawString('Shrink whole folders of videos from the Windows 11 right-click menu.', $tag, (Brush '#D4CDEA'), 62, 152)
$chipFont = New-Object Drawing.Font 'Segoe UI Semibold', 19, ([Drawing.GraphicsUnit]::Pixel)
$x = 62
foreach ($t in 'HEVC on NVIDIA GPUs', 'All audio & subtitles kept', 'Verified before delete', 'Free & open source') {
    $cw = [Math]::Ceiling($measure.MeasureString($t, $chipFont).Width) + 30     # not $w: PowerShell names ignore case
    $g.FillPath((Brush '#FFFFFF' 22), (RoundRect $x 204 $cw 40 20))
    $g.DrawPath((New-Object Drawing.Pen (Col '#FFFFFF' 60), 1), (RoundRect $x 204 $cw 40 20))
    $g.DrawString($t, $chipFont, (Brush '#EEEAFB'), (New-Object Drawing.RectangleF $x, 204, $cw, 40), $fmtCtr)
    $x += $cw + 12
}
# the menu of a folder, a bit bigger than in the README and centred: its content spans x = 24 .. right
$menuW = [Math]::Max(330, (Text-Width (@($L.Folder) + $L.Menu)) + 44 + 40)
$subW = (Text-Width $L.Subs) + 16 + 40
$k = 1.2
$right = 176 + $menuW - 4 + $subW
$g.TranslateTransform((($W - ($right - 24) * $k) / 2 - 24 * $k), 262)
$g.ScaleTransform($k, $k)
$rows = @(@($L.Rows1[0], 'folder', $false), @($L.Rows1[1], 'folder', $true), @($L.Rows1[2], 'folder', $false))
$null = Draw-Scene $g 0 $rows $L.Folder $L $menuW $subW
$g.Dispose()
$final = New-Object Drawing.Bitmap $W, $H, ([Drawing.Imaging.PixelFormat]::Format24bppRgb)
$g = [Drawing.Graphics]::FromImage($final)
$g.InterpolationMode = 'HighQualityBicubic'
$g.PixelOffsetMode = 'HighQuality'
$g.DrawImage($c.Bmp, 0, 0, $W, $H)
$g.Dispose(); $c.Bmp.Dispose()
$final.Save((Join-Path $docs 'social-preview.png'), [Drawing.Imaging.ImageFormat]::Png)
$final.Dispose()

Write-Host "Drawn: $docs\menu.png, menu.ru.png, console.png, console.ru.png, social-preview.png"
