# PowerShell 7 on Windows. Only layout and export. The raster data is from Julia.
param([string]$Directory = (Join-Path $PSScriptRoot '../../outputs/deer-seasons'))
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$root = (Resolve-Path -LiteralPath $Directory).Path
$atlas = Get-Content -LiteralPath (Join-Path $root 'seasons.json') -Encoding utf8 -Raw | ConvertFrom-Json
$months = @('春','夏','秋','冬')
$panel = 780
$gap = 16
$margin = 36
$width = $panel * 2 + $gap + 2 * $margin
$top = 148
$height = $top + $panel * 2 + $gap + 100

function Write-MapLabel($g,$label,$x,$y,$size,$ink,$family='Yu Gothic',$bold=$true) {
    $style = if ($bold) { [Drawing.FontStyle]::Bold } else { [Drawing.FontStyle]::Regular }
    $font = [Drawing.Font]::new($family,$size,$style,[Drawing.GraphicsUnit]::Pixel)
    $brush = [Drawing.SolidBrush]::new([Drawing.ColorTranslator]::FromHtml($ink))
    $g.DrawString([string]$label,$font,$brush,[single]$x,[single]$y)
    $brush.Dispose()
    $font.Dispose()
}
function Write-MapSwatch($g,$x,$y,$w,$h,$color) {
    $brush = [Drawing.SolidBrush]::new($color)
    $g.FillRectangle($brush,$x,$y,$w,$h)
    $brush.Dispose()
}
function Write-MapRaster($g,$layer,$key,$x,$y) {
    $n = $atlas.pixels
    $raw = [IO.File]::ReadAllBytes((Join-Path $root "$layer-$key.bgr"))
    if ($raw.Length -ne 3*$n*$n -or (3*$n)%4) { throw 'Unexpected raster size' }
    $pixels = [Drawing.Imaging.PixelFormat]::Format24bppRgb
    $image = [Drawing.Bitmap]::new($n,$n,$pixels)
    $lock = $image.LockBits([Drawing.Rectangle]::new(0,0,$n,$n),'WriteOnly',$pixels)
    [Runtime.InteropServices.Marshal]::Copy($raw,0,$lock.Scan0,$raw.Length)
    $image.UnlockBits($lock)
    $g.DrawImage($image,$x,$y,$panel,$panel)
    $image.Dispose()
}

foreach ($layer in @('terrain','grass')) {
    $food = $layer -eq 'grass'
    $sheet = [Drawing.Bitmap]::new($width,$height)
    $g = [Drawing.Graphics]::FromImage($sheet)
    $g.InterpolationMode = 'HighQualityBicubic'
    $g.PixelOffsetMode = 'HighQuality'
    $g.TextRenderingHint = 'AntiAliasGridFit'
    $g.Clear([Drawing.ColorTranslator]::FromHtml('#F5F4ED'))
    $title = if ($food) { '鹿が食べられる草の分布' } else { '北海道型の島　四季の地形と植生' }
    $note = if ($food) { '陸地の１区画（2 × 2 LW）あたりの草量　・　採食なし' } else { '北が上　・　陰影は起伏、白は雪、青は河川　・　被覆率は陸地の平均' }
    Write-MapLabel $g $title 30 15 47 '#152F39'
    Write-MapLabel $g $note 33 88 25 '#455F62'
    Write-MapLabel $g '4096 × 4096 LW' 1312 28 33 '#154E54' 'Segoe UI'
    Write-MapLabel $g '1 YEAR   /   360 DAYS' 1320 83 23 '#456368' 'Segoe UI'
    for ($i=0; $i -lt 4; $i++) {
        $sample = $atlas.snapshots[$i]
        $x = $margin + ($i%2) * ($panel+$gap)
        $y = $top + [Math]::Floor($i/2) * ($panel+$gap)
        Write-MapRaster $g $layer $sample.key $x $y
        Write-MapLabel $g $months[$i] ($x+24) ($y+15) 56 '#FFF9E9'
        Write-MapLabel $g ('DAY  {0:D3}' -f [int]$sample.day) ($x+31) ($y+96) 22 '#AFCAD0' 'Segoe UI'
        $stat = if ($food) { '平均  {0:F2}' -f $sample.mean_grass } else { '積雪被覆率  {0:F1}%' -f (100*$sample.snow) }
        Write-MapLabel $g $stat ($x+465) ($y+686) 28 '#E6F1EA'
        Write-MapSwatch $g ($x+585) ($y+747) ($panel/8) 3 ([Drawing.Color]::White)
        Write-MapLabel $g '512 LW' ($x+694) ($y+732) 18 '#DAEAE8' 'Segoe UI'
    }
    $bottom = $height-76
    if ($food) {
        Write-MapLabel $g '草量' 32 $bottom 28 '#183642'
        for ($i=0; $i -lt $atlas.colors.Count; $i++) {
            $rgb = $atlas.colors[$i]
            $color = [Drawing.Color]::FromArgb($rgb[0],$rgb[1],$rgb[2])
            $x = 135 + 172*$i
            Write-MapSwatch $g $x ($bottom+5) 94 32 $color
            $amount = if ($i -eq 6) { '6+' } else { [string]$i }
            Write-MapLabel $g $amount ($x+100) $bottom 27 '#15323B' 'Segoe UI'
        }
        Write-MapLabel $g '全季節共通' 1410 $bottom 26 '#335256'
    } else {
        $labels = @('草原','森林','紅葉','湿原','高山','雪','川')
        $inks = @('#ADC667','#23654C','#BE5E29','#499489','#91897B','#DAE6F1','#46ABC9')
        for ($i=0; $i -lt $labels.Count; $i++) {
            $x = 37+230*$i
            Write-MapSwatch $g $x ($bottom+6) 60 30 ([Drawing.ColorTranslator]::FromHtml($inks[$i]))
            Write-MapLabel $g $labels[$i] ($x+71) $bottom 27 '#183642'
        }
    }
    $sheet.Save((Join-Path $root "$layer.png"),[Drawing.Imaging.ImageFormat]::Png)
    $g.Dispose()
    $sheet.Dispose()
}
