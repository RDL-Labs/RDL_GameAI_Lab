# Plot observed daily mean distance per active animal. PowerShell 7 / Windows.
param([string]$Directory = (Join-Path $PSScriptRoot '../../outputs/deer-migration'))
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$root = (Resolve-Path -LiteralPath $Directory).Path
$pair = Get-Content (Join-Path $root 'migration.json') -Encoding utf8 -Raw | ConvertFrom-Json
$transfer = Get-Content (Join-Path $root 'transfer.json') -Encoding utf8 -Raw | ConvertFrom-Json
$solo = Get-Content (Join-Path $root 'solo.json') -Encoding utf8 -Raw | ConvertFrom-Json
$sheet = [Drawing.Bitmap]::new(1480,1490)
$g = [Drawing.Graphics]::FromImage($sheet)
$g.SmoothingMode = 'AntiAlias'
$g.TextRenderingHint = 'AntiAliasGridFit'
$g.Clear([Drawing.ColorTranslator]::FromHtml('#FAFAF5'))
$ink = '#183740'
$green = '#007869'
$red = '#C75B2E'
function Write-MigrationLabel($label,$x,$y,$size,$color=$ink) {
    $font = [Drawing.Font]::new('Yu Gothic',$size,[Drawing.FontStyle]::Bold,[Drawing.GraphicsUnit]::Pixel)
    $brush = [Drawing.SolidBrush]::new([Drawing.ColorTranslator]::FromHtml($color))
    $g.DrawString([string]$label,$font,$brush,[single]$x,[single]$y)
    $brush.Dispose()
    $font.Dispose()
}
function Write-MigrationLine($x1,$y1,$x2,$y2,$color,$thickness=2) {
    $pen = [Drawing.Pen]::new([Drawing.ColorTranslator]::FromHtml($color),$thickness)
    $g.DrawLine($pen,[single]$x1,[single]$y1,[single]$x2,[single]$y2)
    $pen.Dispose()
}
function Get-MeanDistance($sample) {
    return ($sample.agents[0].distance_sum+$sample.agents[1].distance_sum)/($sample.agents[0].seconds+$sample.agents[1].seconds)
}
$maxDist = ($pair.recall+$pair.silent+$transfer.carrying+$transfer.silent+$solo.solo+$solo.silent | ForEach-Object { Get-MeanDistance $_ } | Measure-Object -Maximum).Maximum
$step = 25*[Math]::Ceiling($maxDist/100)
function Write-MigrationSeries($rows,$y,$color) {
    $points = for ($i=0; $i -lt 360; $i++) {
        $d = Get-MeanDistance $rows[$i]
        $x = 122+650*($i%180)/179+660*[Math]::Floor($i/180)
        [Drawing.PointF]::new($x,($y+285-285*$d/(4*$step)))
    }
    $pen = [Drawing.Pen]::new([Drawing.ColorTranslator]::FromHtml($color),4)
    $pen.LineJoin = 'Round'
    # The distance reference changes on day 181.
    $g.DrawLines($pen,[Drawing.PointF[]]$points[0..179])
    $g.DrawLines($pen,[Drawing.PointF[]]$points[180..359])
    $pen.Dispose()
}
function Write-MigrationPanel($y,$title,$withMemory,$withoutMemory) {
    Write-MigrationLabel $title 40 ($y-65) 29
    for ($i=0; $i -le 4; $i++) {
        $lineY = $y+285-285*$i/4
        Write-MigrationLine 122 $lineY 1432 $lineY '#D4DDDA'
        Write-MigrationLabel ($i*$step) 42 ($lineY-17) 22
    }
    Write-MigrationLine 777 $y 777 ($y+285) '#77928C'
    Write-MigrationSeries $withoutMemory $y $red
    Write-MigrationSeries $withMemory $y $green
    Write-MigrationLabel '春・夏　夏の餌場まで' 310 ($y+296) 24
    Write-MigrationLabel '秋・冬　冬の餌場まで' 960 ($y+296) 24
    Write-MigrationLabel '1日' 111 ($y+296) 23
    Write-MigrationLabel '181日' 750 ($y+296) 23
    Write-MigrationLabel '360日' 1362 ($y+296) 23
}
Write-MigrationLabel '誘導を外した後の母子と餌場の距離' 36 15 42
Write-MigrationLabel '１頭あたりの日平均距離（LW）　181日目に基準地点を変更' 38 82 24
Write-MigrationLine 895 97 953 97 $green 6
Write-MigrationLabel '場所MBを使う' 966 77 25 $green
Write-MigrationLine 1164 97 1222 97 $red 6
Write-MigrationLabel '呼び出しなし' 1235 77 25 $red
Write-MigrationPanel 230 '３年目　母子ともに過去の餌場を記憶' $pair.recall $pair.silent
Write-MigrationPanel 665 '４年目　子だけが記憶し、母と行動' $transfer.carrying $transfer.silent
Write-MigrationPanel 1100 '４年目　同じ子が単独で行動' $solo.solo $solo.silent
$sheet.Save((Join-Path $root 'migration.png'),[Drawing.Imaging.ImageFormat]::Png)
$g.Dispose()
$sheet.Dispose()
