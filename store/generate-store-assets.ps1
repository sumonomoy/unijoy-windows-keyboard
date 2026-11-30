$ErrorActionPreference = "Stop"

Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Windows.Forms

$repoRoot = Split-Path -Parent $PSScriptRoot
$exePath = Join-Path $repoRoot "UnijoyKeyboard.exe"
if (-not (Test-Path $exePath)) {
    & powershell -ExecutionPolicy Bypass -File (Join-Path $repoRoot "build.ps1")
}

$msixAssetsDir = Join-Path $PSScriptRoot "msix\Assets"
$listingAssetsDir = Join-Path $PSScriptRoot "listing-assets"
New-Item -ItemType Directory -Force -Path $msixAssetsDir | Out-Null
New-Item -ItemType Directory -Force -Path $listingAssetsDir | Out-Null

# Load assembly so we can access real AvroLayout data, embedded keyboard diagrams, and forms
$asm = [System.Reflection.Assembly]::LoadFile($exePath)
$parserType = $asm.GetType("UnijoyKeyboard.AvroLayoutParser")
$layout = $parserType.GetMethod("LoadDefaultOrCustom").Invoke($null, @(""))
$normalLayoutImg = $layout.GetType().GetMethod("CreateNormalShiftImage").Invoke($layout, $null)
$altGrLayoutImg = $layout.GetType().GetMethod("CreateAltGrShiftImage").Invoke($layout, $null)

function New-RoundedRectPath([float]$x, [float]$y, [float]$w, [float]$h, [float]$r) {
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    if ($r -le 0) {
        $path.AddRectangle((New-Object System.Drawing.RectangleF($x, $y, $w, $h)))
        return $path
    }
    $d = $r * 2.0
    $path.AddArc($x, $y, $d, $d, 180, 90)
    $path.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
    $path.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90)
    $path.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
    $path.CloseFigure()
    return $path
}

function Set-HighQuality([System.Drawing.Graphics]$g) {
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
    $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::ClearTypeGridFit
}

$banglaGlyph = [string][char]0x09AC + [char]0x09BE + [char]0x0982 # "বাং"

function Save-SquareIcon([string]$outPath, [int]$size, [bool]$withSubBadge) {
    $bmp = New-Object System.Drawing.Bitmap($size, $size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
    $g.Clear([System.Drawing.Color]::Transparent)

    $pad = [Math]::Max(1.0, [float]$size * 0.06)
    $boxW = [float]$size - ($pad * 2.0)
    $radius = [float]$size * 0.22

    $rect = New-Object System.Drawing.RectangleF($pad, $pad, $boxW, $boxW)
    $bgBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
        $rect,
        [System.Drawing.Color]::FromArgb(15, 23, 42),
        [System.Drawing.Color]::FromArgb(6, 95, 70),
        45.0)

    $path = New-RoundedRectPath $pad $pad $boxW $boxW $radius
    $g.FillPath($bgBrush, $path)

    # Subtle emerald inner border
    $penWidth = [Math]::Max(1.0, [float]$size * 0.025)
    $borderPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(90, 52, 211, 153), $penWidth)
    $g.DrawPath($borderPen, $path)

    $sf = New-Object System.Drawing.StringFormat
    $sf.Alignment = [System.Drawing.StringAlignment]::Center
    $sf.LineAlignment = [System.Drawing.StringAlignment]::Center
    $sf.FormatFlags = [System.Drawing.StringFormatFlags]::NoWrap

    if ($withSubBadge -and $size -ge 256) {
        $fontSize = [float]$size * 0.36
        $font = New-Object System.Drawing.Font("Nirmala UI", $fontSize, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
        $textRect = New-Object System.Drawing.RectangleF(0, ([float]$size * 0.04), [float]$size, ([float]$size * 0.68))
        $whiteBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::White)
        $g.DrawString($banglaGlyph, $font, $whiteBrush, $textRect, $sf)

        # Bottom pill: UNIJOY • bn-BD
        $pillW = [float]$size * 0.66
        $pillH = [float]$size * 0.13
        $pillX = ([float]$size - $pillW) / 2.0
        $pillY = [float]$size * 0.73
        $pillPath = New-RoundedRectPath $pillX $pillY $pillW $pillH ($pillH / 2.0)
        $pillBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(215, 16, 185, 129))
        $g.FillPath($pillBrush, $pillPath)

        $subFont = New-Object System.Drawing.Font("Segoe UI Semibold", ([float]$size * 0.062), [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
        $pillRect = New-Object System.Drawing.RectangleF($pillX, $pillY, $pillW, $pillH)
        $darkBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(6, 40, 30))
        $g.DrawString("UNIJOY  •  bn-BD", $subFont, $darkBrush, $pillRect, $sf)

        $subFont.Dispose()
        $darkBrush.Dispose()
        $pillBrush.Dispose()
        $pillPath.Dispose()
        $font.Dispose()
        $whiteBrush.Dispose()
    } else {
        $fontSize = [float]$size * 0.44
        $font = New-Object System.Drawing.Font("Nirmala UI", $fontSize, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
        $textRect = New-Object System.Drawing.RectangleF(-([float]$size * 0.02), ([float]$size * 0.02), ([float]$size * 1.04), [float]$size)
        $whiteBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::White)
        $g.DrawString($banglaGlyph, $font, $whiteBrush, $textRect, $sf)
        $font.Dispose()
        $whiteBrush.Dispose()
    }

    $bmp.Save($outPath, [System.Drawing.Imaging.ImageFormat]::Png)

    $sf.Dispose()
    $borderPen.Dispose()
    $path.Dispose()
    $bgBrush.Dispose()
    $g.Dispose()
    $bmp.Dispose()
}

function Save-WideTile([string]$outPath, [int]$w, [int]$h) {
    $bmp = New-Object System.Drawing.Bitmap($w, $h, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    Set-HighQuality $g

    $rect = New-Object System.Drawing.Rectangle(0, 0, $w, $h)
    $bg = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
        $rect,
        [System.Drawing.Color]::FromArgb(15, 23, 42),
        [System.Drawing.Color]::FromArgb(6, 78, 59),
        30.0)
    $g.FillRectangle($bg, $rect)

    # Left badge
    $padX = [int]([Math]::Max(14, $w * 0.055))
    $badgeSize = [int]($h * 0.50)
    $badgeX = $padX
    $badgeY = [int](($h - $badgeSize) / 2)
    $badgePath = New-RoundedRectPath $badgeX $badgeY $badgeSize $badgeSize ($badgeSize * 0.22)
    $badgeBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(16, 185, 129))
    $g.FillPath($badgeBrush, $badgePath)

    $sf = New-Object System.Drawing.StringFormat
    $sf.Alignment = [System.Drawing.StringAlignment]::Center
    $sf.LineAlignment = [System.Drawing.StringAlignment]::Center
    $bnFont = New-Object System.Drawing.Font("Nirmala UI", ($badgeSize * 0.44), [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
    $darkBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(15, 23, 42))
    $g.DrawString($banglaGlyph, $bnFont, $darkBrush, (New-Object System.Drawing.RectangleF($badgeX, ($badgeY + 1), $badgeSize, $badgeSize)), $sf)

    # Right text — auto-fitted within available width so nothing ever clips
    $tx = $badgeX + $badgeSize + [int]($w * 0.045)
    $availTextW = [float]($w - $tx - $padX)

    $titleText = "Unijoy Keyboard"
    $subLine1 = "Bengali (bn-BD) Unicode"
    $subLine2 = "System Tray Utility"

    $titlePx = $h * 0.145
    $titleFont = New-Object System.Drawing.Font("Segoe UI Semibold", $titlePx, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
    while ($g.MeasureString($titleText, $titleFont).Width -gt $availTextW -and $titlePx -gt 10) {
        $titleFont.Dispose()
        $titlePx -= 0.5
        $titleFont = New-Object System.Drawing.Font("Segoe UI Semibold", $titlePx, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
    }

    $subPx = $h * 0.092
    $subFont = New-Object System.Drawing.Font("Segoe UI", $subPx, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
    while (($g.MeasureString($subLine1, $subFont).Width -gt $availTextW -or $g.MeasureString($subLine2, $subFont).Width -gt $availTextW) -and $subPx -gt 8) {
        $subFont.Dispose()
        $subPx -= 0.5
        $subFont = New-Object System.Drawing.Font("Segoe UI", $subPx, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
    }

    $whiteBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::White)
    $mutedBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(167, 243, 208))

    $titleH = $g.MeasureString($titleText, $titleFont).Height
    $subH = $g.MeasureString($subLine1, $subFont).Height
    $totalBlockH = $titleH + 3 + $subH + 1 + $subH
    $startY = ([float]$h - $totalBlockH) / 2.0

    $g.DrawString($titleText, $titleFont, $whiteBrush, [float]$tx, $startY)
    $g.DrawString($subLine1, $subFont, $mutedBrush, [float]$tx, ($startY + $titleH + 3))
    $g.DrawString($subLine2, $subFont, $mutedBrush, [float]$tx, ($startY + $titleH + 3 + $subH + 1))

    $bmp.Save($outPath, [System.Drawing.Imaging.ImageFormat]::Png)

    $mutedBrush.Dispose(); $whiteBrush.Dispose(); $subFont.Dispose(); $titleFont.Dispose()
    $darkBrush.Dispose(); $bnFont.Dispose(); $sf.Dispose(); $badgeBrush.Dispose(); $badgePath.Dispose()
    $bg.Dispose(); $g.Dispose(); $bmp.Dispose()
}

function Save-PosterArt([string]$outPath) {
    $w = 720; $h = 1080
    $bmp = New-Object System.Drawing.Bitmap($w, $h, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    Set-HighQuality $g

    $rect = New-Object System.Drawing.Rectangle(0, 0, $w, $h)
    $bg = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
        $rect,
        [System.Drawing.Color]::FromArgb(15, 23, 42),
        [System.Drawing.Color]::FromArgb(6, 78, 59),
        65.0)
    $g.FillRectangle($bg, $rect)

    # Center emblem
    $iconS = 260
    $ix = ($w - $iconS) / 2
    $iy = 150
    $p = New-RoundedRectPath $ix $iy $iconS $iconS 56
    $b = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(16, 185, 129))
    $g.FillPath($b, $p)

    $sf = New-Object System.Drawing.StringFormat
    $sf.Alignment = [System.Drawing.StringAlignment]::Center
    $sf.LineAlignment = [System.Drawing.StringAlignment]::Center

    $bnFont = New-Object System.Drawing.Font("Nirmala UI", 118, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
    $darkBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(15, 23, 42))
    $g.DrawString($banglaGlyph, $bnFont, $darkBrush, (New-Object System.Drawing.RectangleF($ix, ($iy + 6), $iconS, $iconS)), $sf)

    $white = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::White)
    $mint = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(167, 243, 208))
    $slate = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(203, 213, 225))

    $fTitle = New-Object System.Drawing.Font("Segoe UI Semibold", 52, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
    $fSub = New-Object System.Drawing.Font("Segoe UI Semibold", 26, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
    $fFeat = New-Object System.Drawing.Font("Segoe UI", 22, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)

    $g.DrawString("Unijoy Keyboard", $fTitle, $white, (New-Object System.Drawing.RectangleF(40, 460, 640, 70)), $sf)
    $g.DrawString("Bengali (bn-BD) Unicode for Windows", $fSub, $mint, (New-Object System.Drawing.RectangleF(40, 535, 640, 45)), $sf)

    $features = @(
        "Ctrl + Space Global Language Toggle",
        "Minimal EN / বাং System Tray Icon",
        "Strict Unicode & Smart Vowel Support",
        "100% Offline • Zero Telemetry"
    )
    $fy = 650
    foreach ($ft in $features) {
        $pill = New-RoundedRectPath 75 $fy 570 54 14
        $pb = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(165, 15, 23, 42))
        $pBorder = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(110, 52, 211, 153), 1.5)
        $g.FillPath($pb, $pill)
        $g.DrawPath($pBorder, $pill)
        $g.DrawString($ft, $fFeat, $white, (New-Object System.Drawing.RectangleF(75, $fy, 570, 54)), $sf)
        $pBorder.Dispose(); $pb.Dispose(); $pill.Dispose()
        $fy += 72
    }

    $bmp.Save($outPath, [System.Drawing.Imaging.ImageFormat]::Png)
    $fFeat.Dispose(); $fSub.Dispose(); $fTitle.Dispose()
    $slate.Dispose(); $mint.Dispose(); $white.Dispose(); $darkBrush.Dispose(); $bnFont.Dispose()
    $sf.Dispose(); $b.Dispose(); $p.Dispose(); $bg.Dispose(); $g.Dispose(); $bmp.Dispose()
}

function Save-HeroArt([string]$outPath) {
    $w = 1920; $h = 1080
    $bmp = New-Object System.Drawing.Bitmap($w, $h, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    Set-HighQuality $g

    $rect = New-Object System.Drawing.Rectangle(0, 0, $w, $h)
    $bg = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
        $rect,
        [System.Drawing.Color]::FromArgb(15, 23, 42),
        [System.Drawing.Color]::FromArgb(6, 78, 59),
        25.0)
    $g.FillRectangle($bg, $rect)

    # Left branding column
    $iconS = 190
    $p = New-RoundedRectPath 130 180 $iconS $iconS 42
    $b = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(16, 185, 129))
    $g.FillPath($b, $p)

    $sf = New-Object System.Drawing.StringFormat
    $sf.Alignment = [System.Drawing.StringAlignment]::Center
    $sf.LineAlignment = [System.Drawing.StringAlignment]::Center
    $bnFont = New-Object System.Drawing.Font("Nirmala UI", 86, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
    $darkBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(15, 23, 42))
    $g.DrawString($banglaGlyph, $bnFont, $darkBrush, (New-Object System.Drawing.RectangleF(130, 184, $iconS, $iconS)), $sf)

    $white = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::White)
    $mint = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(167, 243, 208))
    $slate = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(226, 232, 240))

    $fTitle = New-Object System.Drawing.Font("Segoe UI Semibold", 68, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
    $fSub = New-Object System.Drawing.Font("Segoe UI", 30, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
    $fBullet = New-Object System.Drawing.Font("Segoe UI Semibold", 24, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)

    $g.DrawString("Unijoy Keyboard (bn-BD)", $fTitle, $white, 125.0, 415.0)
    $g.DrawString("Fast, native Bengali Unicode keyboard utility for Windows 10 & 11", $fSub, $mint, 130.0, 505.0)

    $bullets = @(
        "✓  Global Ctrl + Space toggle with EN / বাং tray indicator",
        "✓  Works universally across Word, Browsers, VS Code & Chat apps",
        "✓  Built-in Layout Viewer, Smart Vowels & zero telemetry"
    )
    $by = 600.0
    foreach ($line in $bullets) {
        $g.DrawString($line, $fBullet, $slate, 135.0, $by)
        $by += 54.0
    }

    # Right preview card showing embedded Normal/Shift Unijoy layout
    if ($normalLayoutImg -ne $null) {
        $cardX = 1040; $cardY = 265; $cardW = 760; $cardH = 550
        $cardPath = New-RoundedRectPath $cardX $cardY $cardW $cardH 24
        $cardBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(248, 250, 252))
        $g.FillPath($cardBrush, $cardPath)

        $hdrPath = New-RoundedRectPath $cardX $cardY $cardW 64 24
        $hdrBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(30, 41, 59))
        $g.FillPath($hdrBrush, $hdrPath)
        $g.FillRectangle($hdrBrush, $cardX, ($cardY + 32), $cardW, 32)

        $hdrFont = New-Object System.Drawing.Font("Segoe UI Semibold", 20, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
        $g.DrawString("Unijoy Layout — Bengali (bn-BD Unicode)", $hdrFont, $white, [float]($cardX + 24), [float]($cardY + 18))

        $imgPad = 28
        $availW = $cardW - ($imgPad * 2)
        $availH = $cardH - 64 - ($imgPad * 2)
        $scale = [Math]::Min([float]$availW / $normalLayoutImg.Width, [float]$availH / $normalLayoutImg.Height)
        $dw = [int]($normalLayoutImg.Width * $scale)
        $dh = [int]($normalLayoutImg.Height * $scale)
        $dx = $cardX + [int](($cardW - $dw) / 2)
        $dy = $cardY + 64 + [int](($availH + ($imgPad * 2) - $dh) / 2)
        $g.DrawImage($normalLayoutImg, (New-Object System.Drawing.Rectangle($dx, $dy, $dw, $dh)))

        $hdrFont.Dispose(); $hdrBrush.Dispose(); $hdrPath.Dispose(); $cardBrush.Dispose(); $cardPath.Dispose()
    }

    $bmp.Save($outPath, [System.Drawing.Imaging.ImageFormat]::Png)
    $fBullet.Dispose(); $fSub.Dispose(); $fTitle.Dispose()
    $slate.Dispose(); $mint.Dispose(); $white.Dispose(); $darkBrush.Dispose(); $bnFont.Dispose()
    $sf.Dispose(); $b.Dispose(); $p.Dispose(); $bg.Dispose(); $g.Dispose(); $bmp.Dispose()
}

# 1. Generate MSIX Package Assets
Write-Host "Generating MSIX Assets..."
Save-SquareIcon (Join-Path $msixAssetsDir "StoreLogo.png") 50 $false
Save-SquareIcon (Join-Path $msixAssetsDir "Square44x44Logo.png") 44 $false
Save-SquareIcon (Join-Path $msixAssetsDir "Square150x150Logo.png") 150 $false
Save-WideTile   (Join-Path $msixAssetsDir "Wide310x150Logo.png") 310 150

# 2. Generate Partner Center Store Listing Logos & Art
Write-Host "Generating Partner Center Store Listing Logos..."
Save-SquareIcon (Join-Path $listingAssetsDir "StoreIcon-48x48.png") 48 $false
Save-SquareIcon (Join-Path $listingAssetsDir "AppTile-300x300.png") 300 $true
Save-SquareIcon (Join-Path $listingAssetsDir "BoxArt-1080x1080.png") 1080 $true
Save-PosterArt  (Join-Path $listingAssetsDir "PosterArt-720x1080.png")
Save-HeroArt    (Join-Path $listingAssetsDir "HeroArt-1920x1080.png")

# Helper to draw realistic Windows 11 desktop backdrop + taskbar for 1920x1080 screenshots
function New-DesktopCanvas([string]$bannerTitle, [string]$bannerSubtitle, [bool]$isBengaliActive) {
    $w = 1920; $h = 1080
    $bmp = New-Object System.Drawing.Bitmap($w, $h, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    Set-HighQuality $g

    # Soft modern Windows 11 desktop gradient
    $deskRect = New-Object System.Drawing.Rectangle(0, 0, $w, $h)
    $deskBg = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
        $deskRect,
        [System.Drawing.Color]::FromArgb(226, 232, 240),
        [System.Drawing.Color]::FromArgb(209, 250, 229),
        35.0)
    $g.FillRectangle($deskBg, $deskRect)

    # Top caption bar
    $capPath = New-RoundedRectPath 48 28 1824 84 18
    $capBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(240, 15, 23, 42))
    $g.FillPath($capBrush, $capPath)

    $fCapTitle = New-Object System.Drawing.Font("Segoe UI Semibold", 26, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
    $fCapSub = New-Object System.Drawing.Font("Segoe UI", 18, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
    $white = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::White)
    $mint = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(167, 243, 208))

    $g.DrawString($bannerTitle, $fCapTitle, $white, 76.0, 38.0)
    $g.DrawString($bannerSubtitle, $fCapSub, $mint, 78.0, 74.0)

    # Bottom Windows 11 dark taskbar (height 52)
    $tbY = $h - 52
    $tbBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(245, 15, 23, 42))
    $g.FillRectangle($tbBrush, 0, $tbY, $w, 52)

    # System tray area on bottom-right with EN / বাং indicator
    $trayBadgeX = 1695; $trayBadgeY = $tbY + 8; $trayBadgeW = 46; $trayBadgeH = 36
    $trayBadgePath = New-RoundedRectPath $trayBadgeX $trayBadgeY $trayBadgeW $trayBadgeH 8
    $trayBadgeColor = if ($isBengaliActive) { [System.Drawing.Color]::FromArgb(16, 185, 129) } else { [System.Drawing.Color]::FromArgb(51, 65, 85) }
    $trayBadgeBrush = New-Object System.Drawing.SolidBrush($trayBadgeColor)
    $g.FillPath($trayBadgeBrush, $trayBadgePath)

    $sf = New-Object System.Drawing.StringFormat
    $sf.Alignment = [System.Drawing.StringAlignment]::Center
    $sf.LineAlignment = [System.Drawing.StringAlignment]::Center
    $trayFont = New-Object System.Drawing.Font("Nirmala UI", 18, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
    $trayTextBrush = if ($isBengaliActive) { New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(15, 23, 42)) } else { New-Object System.Drawing.SolidBrush([System.Drawing.Color]::White) }
    $trayLabel = if ($isBengaliActive) { $banglaGlyph } else { "EN" }
    $g.DrawString($trayLabel, $trayFont, $trayTextBrush, (New-Object System.Drawing.RectangleF($trayBadgeX, $trayBadgeY, $trayBadgeW, $trayBadgeH)), $sf)

    $clockFont = New-Object System.Drawing.Font("Segoe UI", 13, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
    $g.DrawString("10:30 AM`n12/1/2026", $clockFont, $white, 1765.0, [float]($tbY + 8))

    $clockFont.Dispose(); $trayTextBrush.Dispose(); $trayFont.Dispose(); $sf.Dispose()
    $trayBadgeBrush.Dispose(); $trayBadgePath.Dispose(); $tbBrush.Dispose()
    $mint.Dispose(); $white.Dispose(); $fCapSub.Dispose(); $fCapTitle.Dispose()
    $capBrush.Dispose(); $capPath.Dispose(); $deskBg.Dispose()

    return @{ Bitmap = $bmp; Graphics = $g }
}

function Draw-WindowShadow([System.Drawing.Graphics]$g, [int]$x, [int]$y, [int]$w, [int]$h) {
    for ($i = 18; $i -ge 2; $i -= 4) {
        $sb = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(14, 15, 23, 42))
        $sp = New-RoundedRectPath ($x - $i) ($y - $i + 8) ($w + ($i * 2)) ($h + ($i * 2)) 14
        $g.FillPath($sb, $sp)
        $sp.Dispose(); $sb.Dispose()
    }
}

function Capture-FormBitmap([System.Windows.Forms.Form]$form) {
    $form.StartPosition = [System.Windows.Forms.FormStartPosition]::Manual
    $form.Location = New-Object System.Drawing.Point(-30000, -30000)
    $form.ShowInTaskbar = $false
    $form.Show()
    $form.Refresh()
    [System.Windows.Forms.Application]::DoEvents()
    $bmp = New-Object System.Drawing.Bitmap($form.Width, $form.Height, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $form.DrawToBitmap($bmp, (New-Object System.Drawing.Rectangle(0, 0, $form.Width, $form.Height)))
    $form.Hide()
    return $bmp
}

Write-Host "Generating 4 Store Listing 1920x1080 Screenshots..."

$iconGenType = $asm.GetType("UnijoyKeyboard.TrayIconGenerator")
$appIcon = $iconGenType.GetMethod("CreateModeIcon").Invoke($null, @($true))
$cfgType = $asm.GetType("UnijoyKeyboard.AppConfig")
$cfgInstance = [Activator]::CreateInstance($cfgType)
$engineType = $asm.GetType("UnijoyKeyboard.KeyboardHookEngine")
$engineInstance = [Activator]::CreateInstance($engineType, @($cfgInstance, $layout))
$engineType.GetProperty("IsBengaliMode").SetValue($engineInstance, $true, $null)

# --- Screenshot 1: System-Wide Typing + System Tray Menu ---
$c1 = New-DesktopCanvas "Universal Bengali (bn-BD) Typing Across Windows" "Toggle between English (EN) and Bengali (বাং) anywhere with Ctrl + Space or one click in the System Tray" $true
$g1 = $c1.Graphics

# Left: Simulated clean Notepad / Editor window showing Bengali Unicode text
$edX = 90; $edY = 165; $edW = 1140; $edH = 780
Draw-WindowShadow $g1 $edX $edY $edW $edH
$edPath = New-RoundedRectPath $edX $edY $edW $edH 12
$whiteBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::White)
$g1.FillPath($whiteBrush, $edPath)

$titleBarBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(241, 245, 249))
$g1.FillRectangle($titleBarBrush, $edX, $edY, $edW, 46)
$fWinTitle = New-Object System.Drawing.Font("Segoe UI Semibold", 15, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
$darkSlate = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(30, 41, 59))
$g1.DrawString("Document.txt — Notepad (Typing in বাং Unijoy Mode)", $fWinTitle, $darkSlate, [float]($edX + 20), [float]($edY + 12))

$fBnSample = New-Object System.Drawing.Font("Nirmala UI", 30, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
$fEnHint = New-Object System.Drawing.Font("Segoe UI", 19, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
$emeraldBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(4, 120, 87))
$mutedSlate = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(71, 85, 105))

$sampleBn = "আমার সোনার বাংলা, আমি তোমায় ভালোবাসি।`r`n`r`nইউনিজয় (Unijoy bn-BD) কিবোর্ড দিয়ে খুব সহজেই যেকোনো`r`nউইন্ডোজ অ্যাপ্লিকেশনে নির্ভুল বাংলা ইউনিকোড টাইপ করুন।"
$g1.DrawString($sampleBn, $fBnSample, $darkSlate, (New-Object System.Drawing.RectangleF(($edX + 42), ($edY + 86), ($edW - 84), 280)))

# Keystroke examples card inside editor
$exCardPath = New-RoundedRectPath ($edX + 42) ($edY + 410) ($edW - 84) 310 12
$exCardBg = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(248, 250, 252))
$exCardBorder = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(203, 213, 225), 1.5)
$g1.FillPath($exCardBg, $exCardPath)
$g1.DrawPath($exCardBorder, $exCardPath)

$fExHdr = New-Object System.Drawing.Font("Segoe UI Semibold", 20, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
$g1.DrawString("Quick Unijoy Typing Examples (Strict Unicode Order):", $fExHdr, $emeraldBrush, [float]($edX + 68), [float]($edY + 432))

$examples = @(
    "•  Consonant + Kar:     J (ক)  +  F (া)   →   কা",
    "•  Conjunct (যুক্তবর্ণ):     J (ক)  +  G (্)  +  J (ক)   →   ক্ক",
    "•  Smart Full Vowel:    G (্)  +  F (া)   →   আ     |     G (্)  +  D (ি)   →   ই",
    "•  Ref & Phala:         Shift+A (র্)   |   Z (্র)   |   Shift+Z (্য)",
    "•  Switch Language:     Ctrl + Space  (persists globally across all apps)"
)
$ey = [float]($edY + 480)
$fExRow = New-Object System.Drawing.Font("Nirmala UI", 19, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
foreach ($row in $examples) {
    $g1.DrawString($row, $fExRow, $darkSlate, [float]($edX + 68), $ey)
    $ey += 42.0
}

# Right: Rendered System Tray Context Menu popup above the বাং tray icon
$menuX = 1330; $menuY = 585; $menuW = 480; $menuH = 415
Draw-WindowShadow $g1 $menuX $menuY $menuW $menuH
$menuPath = New-RoundedRectPath $menuX $menuY $menuW $menuH 10
$g1.FillPath($whiteBrush, $menuPath)
$g1.DrawPath($exCardBorder, $menuPath)

$menuItems = @(
    @{ Text = "Active: বাং (Unijoy) — [Ctrl + Space]"; Bold = $true; Checked = $false; Sep = $false },
    @{ Text = ""; Bold = $false; Checked = $false; Sep = $true },
    @{ Text = "বাং — বাংলা (Unijoy)"; Bold = $false; Checked = $true; Sep = $false },
    @{ Text = "EN — English (System Default)"; Bold = $false; Checked = $false; Sep = $false },
    @{ Text = ""; Bold = $false; Checked = $false; Sep = $true },
    @{ Text = "View Keyboard Layout..."; Bold = $false; Checked = $false; Sep = $false },
    @{ Text = "Load Custom .avrolayout File..."; Bold = $false; Checked = $false; Sep = $false },
    @{ Text = ""; Bold = $false; Checked = $false; Sep = $true },
    @{ Text = "Smart Vowel Forming (্ + কার = স্বরবর্ণ)"; Bold = $false; Checked = $true; Sep = $false },
    @{ Text = "Startup Apps Settings..."; Bold = $false; Checked = $false; Sep = $false },
    @{ Text = "Settings..."; Bold = $false; Checked = $false; Sep = $false },
    @{ Text = ""; Bold = $false; Checked = $false; Sep = $true },
    @{ Text = "Exit"; Bold = $false; Checked = $false; Sep = $false }
)

$my = [float]($menuY + 14)
$fMenuBold = New-Object System.Drawing.Font("Segoe UI Semibold", 16, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
$fMenuReg = New-Object System.Drawing.Font("Nirmala UI", 16, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
$sepPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(226, 232, 240), 1.0)

foreach ($mi in $menuItems) {
    if ($mi.Sep) {
        $g1.DrawLine($sepPen, ($menuX + 16), ($my + 6), ($menuX + $menuW - 16), ($my + 6))
        $my += 14.0
    } else {
        if ($mi.Checked) {
            $chkBg = New-RoundedRectPath ($menuX + 14) ($my + 2) 26 26 6
            $chkBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(209, 250, 229))
            $g1.FillPath($chkBrush, $chkBg)
            $g1.DrawString("✓", $fMenuBold, $emeraldBrush, [float]($menuX + 19), [float]($my + 2))
            $chkBrush.Dispose(); $chkBg.Dispose()
        }
        $useFont = if ($mi.Bold) { $fMenuBold } else { $fMenuReg }
        $useBrush = if ($mi.Bold) { $emeraldBrush } else { $darkSlate }
        $g1.DrawString($mi.Text, $useFont, $useBrush, [float]($menuX + 50), $my)
        $my += 34.0
    }
}

$c1.Bitmap.Save((Join-Path $listingAssetsDir "Screenshot-1-Tray-And-Typing.png"), [System.Drawing.Imaging.ImageFormat]::Png)
$sepPen.Dispose(); $fMenuReg.Dispose(); $fMenuBold.Dispose(); $menuPath.Dispose()
$fExRow.Dispose(); $fExHdr.Dispose(); $exCardBorder.Dispose(); $exCardBg.Dispose(); $exCardPath.Dispose()
$mutedSlate.Dispose(); $emeraldBrush.Dispose(); $fEnHint.Dispose(); $fBnSample.Dispose()
$darkSlate.Dispose(); $fWinTitle.Dispose(); $titleBarBrush.Dispose(); $whiteBrush.Dispose(); $edPath.Dispose()
$c1.Graphics.Dispose(); $c1.Bitmap.Dispose()

# --- Screenshot 2: Real LayoutViewerForm (Normal & Shift Layout Tab) ---
$layoutFormType = $asm.GetType("UnijoyKeyboard.LayoutViewerForm")
$lf1 = [Activator]::CreateInstance($layoutFormType, @($layout, $appIcon))
$lf1.Size = New-Object System.Drawing.Size(1360, 790)
$lf1Bmp = Capture-FormBitmap $lf1
$lf1.Close(); $lf1.Dispose()

$c2 = New-DesktopCanvas "Built-in Visual Unijoy Keyboard Layout Viewer" "View full Normal, Shift, and AltGr (Right Alt / Ctrl+Alt) Bengali key diagrams anytime from the System Tray" $true
$fx2 = [int]((1920 - $lf1Bmp.Width) / 2); $fy2 = 155
Draw-WindowShadow $c2.Graphics $fx2 $fy2 $lf1Bmp.Width $lf1Bmp.Height
$c2.Graphics.DrawImage($lf1Bmp, $fx2, $fy2, $lf1Bmp.Width, $lf1Bmp.Height)
$c2.Bitmap.Save((Join-Path $listingAssetsDir "Screenshot-2-Visual-Layout-Viewer.png"), [System.Drawing.Imaging.ImageFormat]::Png)
$lf1Bmp.Dispose(); $c2.Graphics.Dispose(); $c2.Bitmap.Dispose()

# --- Screenshot 3: Real LayoutViewerForm (Searchable Key Mapping Reference Tab) ---
$lf2 = [Activator]::CreateInstance($layoutFormType, @($layout, $appIcon))
$lf2.Size = New-Object System.Drawing.Size(1360, 790)
foreach ($ctrl in $lf2.Controls) {
    if ($ctrl -is [System.Windows.Forms.TabControl]) {
        $ctrl.SelectedIndex = 2
    }
}
$lf2Bmp = Capture-FormBitmap $lf2
$lf2.Close(); $lf2.Dispose()

$c3 = New-DesktopCanvas "Interactive Searchable Key-Mapping Reference Table" "Instantly filter all 62 physical keys by English key name or Bengali character across Normal, Shift, and AltGr layers" $true
$fx3 = [int]((1920 - $lf2Bmp.Width) / 2); $fy3 = 155
Draw-WindowShadow $c3.Graphics $fx3 $fy3 $lf2Bmp.Width $lf2Bmp.Height
$c3.Graphics.DrawImage($lf2Bmp, $fx3, $fy3, $lf2Bmp.Width, $lf2Bmp.Height)
$c3.Bitmap.Save((Join-Path $listingAssetsDir "Screenshot-3-Key-Mapping-Reference.png"), [System.Drawing.Imaging.ImageFormat]::Png)
$lf2Bmp.Dispose(); $c3.Graphics.Dispose(); $c3.Bitmap.Dispose()

# --- Screenshot 4: Real SettingsForm + AltGr Diagram Side-by-Side ---
$settingsFormType = $asm.GetType("UnijoyKeyboard.SettingsForm")
$sfForm = [Activator]::CreateInstance($settingsFormType, @($cfgInstance, $engineInstance, $appIcon))
$sfBmp = Capture-FormBitmap $sfForm
$sfForm.Close(); $sfForm.Dispose()

$lf3 = [Activator]::CreateInstance($layoutFormType, @($layout, $appIcon))
$lf3.Size = New-Object System.Drawing.Size(1080, 660)
foreach ($ctrl in $lf3.Controls) {
    if ($ctrl -is [System.Windows.Forms.TabControl]) {
        $ctrl.SelectedIndex = 1
    }
}
$lf3Bmp = Capture-FormBitmap $lf3
$lf3.Close(); $lf3.Dispose()

$c4 = New-DesktopCanvas "Customizable Typing Preferences & Live Test Area" "Configure Smart Independent Vowels, Bengali Numpad digits (০–৯), default mode, and AltGr behavior" $true
$sx4 = 80; $sy4 = 240
Draw-WindowShadow $c4.Graphics $sx4 $sy4 $sfBmp.Width $sfBmp.Height
$c4.Graphics.DrawImage($sfBmp, $sx4, $sy4, $sfBmp.Width, $sfBmp.Height)

$lx4 = 755; $ly4 = 205
Draw-WindowShadow $c4.Graphics $lx4 $ly4 $lf3Bmp.Width $lf3Bmp.Height
$c4.Graphics.DrawImage($lf3Bmp, $lx4, $ly4, $lf3Bmp.Width, $lf3Bmp.Height)

$c4.Bitmap.Save((Join-Path $listingAssetsDir "Screenshot-4-Settings-And-AltGr.png"), [System.Drawing.Imaging.ImageFormat]::Png)
$lf3Bmp.Dispose(); $sfBmp.Dispose(); $c4.Graphics.Dispose(); $c4.Bitmap.Dispose()

if ($normalLayoutImg -ne $null) { $normalLayoutImg.Dispose() }
if ($altGrLayoutImg -ne $null) { $altGrLayoutImg.Dispose() }
$engineInstance.Dispose()
$appIcon.Dispose()

Write-Host "`nAll assets generated successfully:"
Get-ChildItem -Path $msixAssetsDir, $listingAssetsDir -Filter "*.png" | Select-Object Name, Length, FullName | Format-Table -AutoSize
