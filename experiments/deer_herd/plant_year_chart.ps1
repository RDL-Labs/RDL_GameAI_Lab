# Optional Windows chart of the same founder cohort as plant_year_summary.jl.
param([Parameter(Mandatory)][string]$Run, [Parameter(Mandatory)][string]$OutputPng)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$rows = @(Get-Content -LiteralPath (Join-Path $Run 'days.jsonl') | ForEach-Object { $_ | ConvertFrom-Json })
if ($rows.Count -ne 360 -or $rows[-1].day -ne 360) { throw 'Expected a full year from day 1' }
$ids = 17..24
$maximum = ($rows | ForEach-Object { $_.bodies[16..23] } | Measure-Object fat -Maximum).Maximum
$scale = 100 * [Math]::Ceiling($maximum / 100)
$sheet = [Drawing.Bitmap]::new(1490,1060)
$g = [Drawing.Graphics]::FromImage($sheet)
$g.Clear([Drawing.Color]::White)
$g.SmoothingMode = 'AntiAlias'
$g.TextRenderingHint = 'AntiAliasGridFit'
function Write-DeerText($label,$x,$y,$size,$ink='#213849') {
    $font = [Drawing.Font]::new('Yu Gothic',$size,[Drawing.FontStyle]::Bold,[Drawing.GraphicsUnit]::Pixel)
    $brush = [Drawing.SolidBrush]::new([Drawing.ColorTranslator]::FromHtml($ink))
    $g.DrawString([string]$label,$font,$brush,[single]$x,[single]$y)
    $brush.Dispose()
    $font.Dispose()
}
$grid = [Drawing.Pen]::new([Drawing.Color]::FromArgb(219,228,231),1)
$fat = [Drawing.Pen]::new([Drawing.Color]::FromArgb(0,117,100),3)
$fat.LineJoin = 'Round'
$snow = [Drawing.SolidBrush]::new([Drawing.Color]::FromArgb(170,213,250))
$loss = [Drawing.SolidBrush]::new([Drawing.Color]::FromArgb(193,67,31))
Write-DeerText '北部で放した鹿8頭の脂肪と積雪' 45 18 36
Write-DeerText '緑線は日末の脂肪（E）　水色は足元に雪があった時間の割合（上端が100%）　赤点は死亡日' 48 76 22
foreach ($id in $ids) {
    $i = $id - 1
    $column = [int]($id -gt 20)
    $row = ($id - 17) % 4
    $x = 100 + $column * 725
    $y = 210 + $row * 198
    $width = 612
    $height = 136
    if ($row -eq 0) {
        $bank = @('西岸から出発','東岸から出発')[$column]
        Write-DeerText $bank $x 122 25
    }
    $points = [Collections.Generic.List[Drawing.PointF]]::new()
    foreach ($d in $rows) {
        $p = $d.locations[$i]
        $body = $d.bodies[$i]
        $px = $x + $width * ($d.day-1) / 359
        $py = $y + $height * (1 - $body.fat/$scale)
        $points.Add([Drawing.PointF]::new($px,$py))
        $h = $height * $p.snow_ticks / $p.ticks
        if ($h -gt 0) { $g.FillRectangle($snow,[single]($px-0.85),[single]($y+$height-$h),[single]1.8,[single]$h) }
        if (!$body.alive) { break }
    }
    $sex = if ($row -eq 3) { '雄' } else { '雌' }
    Write-DeerText "$id 番　$sex" $x ($y-38) 22
    foreach ($v in 0,($scale/2),$scale) {
        $gy = $y + $height * (1-$v/$scale)
        $g.DrawLine($grid,$x,$gy,($x+$width),$gy)
        Write-DeerText $v ($x-47) ($gy-13) 16 '#647888'
    }
    foreach ($day in 1,90,180,270,360) {
        $gx = $x + $width * ($day-1)/359
        $g.DrawLine($grid,$gx,$y,$gx,($y+$height))
        if ($row -eq 3) { Write-DeerText "$day 日" ($gx-22) ($y+$height+10) 17 }
    }
    $g.DrawLines($fat,$points.ToArray())
    if ($body.alive) {
        Write-DeerText ('360日末  {0:N1} E' -f $body.fat) ($x+395) ($y-38) 20 '#007564'
    } else {
        $g.FillEllipse($loss,[single]($px-6),[single]($py-6),12,12)
        Write-DeerText "$($d.day) 日目に死亡" ($x+395) ($y-38) 20 '#B53716'
    }
}
Write-DeerText '季節島 4096 × 4096　｜　植物の物性による消化　｜　冬は271〜360日目　｜　日末の値は死亡日まで' 48 1010 18 '#486477'
$sheet.Save($OutputPng,[Drawing.Imaging.ImageFormat]::Png)
$grid.Dispose()
$fat.Dispose()
$snow.Dispose()
$loss.Dispose()
$g.Dispose()
$sheet.Dispose()
