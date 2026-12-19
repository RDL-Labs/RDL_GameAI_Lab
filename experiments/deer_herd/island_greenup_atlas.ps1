# Windows PowerShell 7. Plot the actual north-up rasters and the full-grid means.
param([Parameter(Mandatory)][string]$Directory,[string]$BaselineDirectory)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$root = (Resolve-Path -LiteralPath $Directory).Path
$year = Get-Content -LiteralPath (Join-Path $root 'year.json') -Raw -Encoding utf8 | ConvertFrom-Json
$rows = @(Import-Csv -LiteralPath (Join-Path $root 'daily.csv') | Where-Object region -eq 'island')
$size = [int]$year.pixels
$stream = [IO.File]::OpenRead((Join-Path $root 'young.u8'))
if ($stream.Length -ne $size*$size*$year.trial.days -or $rows.Count -ne 360 -or $size%4) {
    $stream.Dispose()
    throw 'Expected a complete 360 day square raster'
}
function Get-MeadowColor($hexValue) { [Drawing.ColorTranslator]::FromHtml($hexValue) }
function Write-MeadowText($text,$x,$y,$em,$ink,$family='Yu Gothic',$bold=$true) {
    $style = if ($bold) { [Drawing.FontStyle]::Bold } else { [Drawing.FontStyle]::Regular }
    $font = [Drawing.Font]::new($family,$em,$style,[Drawing.GraphicsUnit]::Pixel)
    $brush = [Drawing.SolidBrush]::new((Get-MeadowColor $ink))
    $g.DrawString([string]$text,$font,$brush,[single]$x,[single]$y)
    $brush.Dispose()
    $font.Dispose()
}

$sheet = [Drawing.Bitmap]::new(1616,1280)
$g = [Drawing.Graphics]::FromImage($sheet)
$g.Clear((Get-MeadowColor '#F7F6F0'))
$g.TextRenderingHint = 'AntiAliasGridFit'
$g.InterpolationMode = 'HighQualityBicubic'
$g.PixelOffsetMode = 'HighQuality'
$surface = [Drawing.Bitmap]::new($size,$size,[Drawing.Imaging.PixelFormat]::Format8bppIndexed)
$palette = $surface.Palette
$stops = @('#806555','#888238','#5F9A46','#58B966','#85D84D','#C6EF56','#FFF8A1') | ForEach-Object {Get-MeadowColor $_}
$steps = $year.trial.levels
for ($k=0; $k -le $steps; $k++) {
    $ratio = $k*($stops.Count-1)/$steps
    $lo = [int][Math]::Min($stops.Count-2,[Math]::Floor($ratio))
    $left = $stops[$lo]
    $right = $stops[$lo+1]
    $t = $ratio-$lo
    $palette.Entries[$k] = [Drawing.Color]::FromArgb(
        $left.R+($right.R-$left.R)*$t,$left.G+($right.G-$left.G)*$t,$left.B+($right.B-$left.B)*$t)
}
$palette.Entries[$year.trial.water] = Get-MeadowColor '#517C94'
$palette.Entries[$year.trial.ocean] = Get-MeadowColor '#122E40'
$surface.Palette = $palette
$days = @(7,29,45,71,136,196,245,316)
$labels = @('南部の春','東部の春','北部の春','山地の春','夏の中頃','秋の乾燥','秋の再生','冬の中頃')
$heading = '季節島を移る若草'
$filename = 'greenup.png'
$baseline = $null
$bytes = [byte[]]::new($size*$size)
try {
    if ($BaselineDirectory) {
        $before = Get-Content -LiteralPath (Join-Path $BaselineDirectory 'year.json') -Raw | ConvertFrom-Json
        $previous = @(Import-Csv -LiteralPath (Join-Path $BaselineDirectory 'daily.csv') | Where-Object region -eq 'island')
        $baseline = [IO.File]::OpenRead((Resolve-Path (Join-Path $BaselineDirectory 'young.u8')).Path)
        if ($baseline.Length -ne $stream.Length -or $previous.Count -ne $rows.Count -or
            $before.terrain_seed -ne $year.terrain_seed -or $before.pixels -ne $size -or
            $before.trial.display_limit -ne $year.trial.display_limit -or $before.trial.levels -ne $steps) {
            throw 'Comparison needs the same terrain, raster scale and duration'
        }
        $heading = '雨雲の移動と季節島の若草'
        $filename = 'clouds.png'
        $days = @(33,180,220,316)*2
        $labels = @('従来')*4 + @('移動雲')*4
    }
    Write-MeadowText $heading 29 12 49 '#163A37'
    Write-MeadowText '陸地１区画あたりの利用可能量　／　北が上　／　採食なし' 34 84 23 '#4B625D'
    Write-MeadowText '若草量' 915 27 23 '#163A37'
    for ($k=0; $k -le $steps; $k++) {
        $ink = [Drawing.SolidBrush]::new($palette.Entries[$k])
        $g.FillRectangle($ink,1016+2*$k,32,2,20)
        $ink.Dispose()
    }
    for ($k=0; $k -le 4; $k++) {
        $num = '{0:0.#}' -f ($k*$year.trial.display_limit/4)
        if ($k -eq 4) { $num += '+' }
        Write-MeadowText $num (1008+$k*$steps/2) 60 21 '#304E4F' 'Segoe UI'
    }
    for ($j=0; $j -lt $days.Count; $j++) {
        $day = $days[$j]
        $x = 32+392*($j%4)
        $y = 142+392*[int][math]::Floor($j/4)
        $source = $stream
        $amount = $rows[$day-1].exposed
        if ($baseline -and $j -lt 4) {
            $source = $baseline
            $amount = $previous[$day-1].exposed
        }
        $source.Position = ($day-1)*$bytes.Length
        $source.ReadExactly($bytes)
        $lock = $surface.LockBits([Drawing.Rectangle]::new(0,0,$size,$size),'WriteOnly',$surface.PixelFormat)
        [Runtime.InteropServices.Marshal]::Copy($bytes,0,$lock.Scan0,$bytes.Length)
        $surface.UnlockBits($lock)
        $g.DrawImage($surface,$x,$y,376,376)
        Write-MeadowText ('DAY {0:D3}' -f $day) ($x+11) ($y+9) 19 '#A7CBD3' 'Segoe UI'
        Write-MeadowText $labels[$j] ($x+10) ($y+36) 23 '#FCF8ED'
        Write-MeadowText ('全島 {0:F3}' -f [double]$amount) ($x+232) ($y+334) 21 '#ECF3E9'
    }
    Write-MeadowText '全島平均の推移' 32 931 28 '#163A37'
    Write-MeadowText ('{0:N0} 区画　　{1} × {1} LW' -f $year.land,$year.side) 1132 936 22 '#4B625D'
    $g.SmoothingMode = 'AntiAlias'
    $grid = [Drawing.Pen]::new((Get-MeadowColor '#D1DAD2'),1.5)
    $line = [Drawing.Pen]::new((Get-MeadowColor '#13735C'),4)
    $pointBrush = [Drawing.SolidBrush]::new((Get-MeadowColor '#13735C'))
    foreach ($mark in @(0,.2,.4,.6,.8)) {
        $axis = 1210-234*$mark
        $g.DrawLine($grid,92,[single]$axis,1560,[single]$axis)
        Write-MeadowText ('{0:F1}' -f $mark) 35 ($axis-14) 20 '#4B625D' 'Segoe UI' $false
    }
    $points = [Drawing.PointF[]]@(foreach ($row in $rows) {
        [Drawing.PointF]::new((92+1468*([int]$row.day-1)/359),(1210-234*[double]$row.exposed))
    })
    foreach ($day in @(1,90,180,270,360)) {
        $x = $points[$day-1].X
        $g.DrawLine($grid,$x,1003,$x,1210)
        Write-MeadowText "$day 日" ($x-28) 1221 21 '#4B625D' 'Yu Gothic' $false
    }
    if ($baseline) {
        $oldLine = [Drawing.Pen]::new((Get-MeadowColor '#BB6133'),3)
        $oldLine.DashStyle = 'Dash'
        $oldPoints = [Drawing.PointF[]]@(foreach ($row in $previous) {
            [Drawing.PointF]::new((92+1468*([int]$row.day-1)/359),(1210-234*[double]$row.exposed))
        })
        $g.DrawLines($oldLine,$oldPoints)
        $g.DrawLine($oldLine,407,951,463,951)
        $g.DrawLine($line,608,951,664,951)
        Write-MeadowText '従来' 475 935 22 '#974921'
        Write-MeadowText '移動雲' 676 935 22 '#13735C'
        $oldLine.Dispose()
    }
    $g.DrawLines($line,$points)
    foreach ($day in @($year.peaks[0].first_day,$year.peaks[0].second_day)) {
        $p = $points[$day-1]
        $g.FillEllipse($pointBrush,($p.X-6),($p.Y-6),12,12)
        Write-MeadowText ('{0}日　{1:F3}' -f $day,[double]$rows[$day-1].exposed) ($p.X-51) ($p.Y-40) 21 '#134C3D'
    }
    $sheet.Save((Join-Path $root $filename),[Drawing.Imaging.ImageFormat]::Png)
    $grid.Dispose()
    $line.Dispose()
    $pointBrush.Dispose()
} finally {
    if ($baseline) { $baseline.Dispose() }
    $surface.Dispose()
    $g.Dispose()
    $sheet.Dispose()
    $stream.Dispose()
}
