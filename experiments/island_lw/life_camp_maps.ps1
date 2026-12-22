# Windows PowerShell 7. Read-only map composition from life_camp_maps.jl.
param([Parameter(Mandatory)][string]$Directory)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Add-Type -AssemblyName System.Drawing
$folder=(Resolve-Path -LiteralPath $Directory).Path
$atlas=Get-Content -LiteralPath (Join-Path $folder 'atlas.json') -Raw -Encoding utf8 | ConvertFrom-Json
$paper='#F6F5EF'; $ink='#132F38'; $soft='#405B5F'; $edge='#BECBC9'
$hot='#B83817'; $accent='#FFB64D'; $teal='#076F76'; $pathColor='#5135A5'
$base=48; $top=152; $span=1024; $aside=1112; $inset=512
$fontName='Yu Gothic UI'

function MapColor($hex) { [Drawing.ColorTranslator]::FromHtml($hex) }
function MapLabel($str,$x,$y,$size,$color=$ink,$bold=$false,$align='Near') {
    $style=if ($bold) { 'Bold' } else { 'Regular' }
    $font=[Drawing.Font]::new($fontName,$size,[Drawing.FontStyle]$style,'Pixel')
    $brush=[Drawing.SolidBrush]::new((MapColor $color))
    $fmt=[Drawing.StringFormat]::new(); $fmt.Alignment=$align
    $g.DrawString([string]$str,$font,$brush,[Drawing.PointF]::new($x,$y),$fmt)
    $fmt.Dispose(); $brush.Dispose(); $font.Dispose()
}
function MapBox($x,$y,$w,$h,$color,$alpha=255) {
    $brush=[Drawing.SolidBrush]::new([Drawing.Color]::FromArgb($alpha,(MapColor $color)))
    $g.FillRectangle($brush,[single]$x,[single]$y,[single]$w,[single]$h)
    $brush.Dispose()
}
function MapLine($x,$y,$u,$v,$color=$edge,$weight=1,$dash='Solid',$alpha=255) {
    $pen=[Drawing.Pen]::new([Drawing.Color]::FromArgb($alpha,(MapColor $color)),[single]$weight)
    $pen.DashStyle=$dash
    $g.DrawLine($pen,[single]$x,[single]$y,[single]$u,[single]$v)
    $pen.Dispose()
}
function MapFrame($x,$y,$length,$color,$weight=2) {
    $pen=[Drawing.Pen]::new((MapColor $color),[single]$weight)
    $g.DrawRectangle($pen,[single]$x,[single]$y,[single]$length,[single]$length)
    $pen.Dispose()
}
function MapCircle($x,$y,$r,$color,$weight=0,$dash='Solid',$alpha=255) {
    $brush=[Drawing.SolidBrush]::new([Drawing.Color]::FromArgb($alpha,(MapColor $color)))
    if ($weight -gt 0) {
        $pen=[Drawing.Pen]::new($brush,[single]$weight); $pen.DashStyle=$dash
        $g.DrawEllipse($pen,[single]($x-$r),[single]($y-$r),[single](2*$r),[single](2*$r))
        $pen.Dispose()
    } else {
        $g.FillEllipse($brush,[single]($x-$r),[single]($y-$r),[single](2*$r),[single](2*$r))
    }
    $brush.Dispose()
}
function MapScale($x,$y,$px,$str) {
    MapLine $x $y ($x+$px) $y $ink 4
    foreach ($xx in $x,($x+$px)) { MapLine $xx ($y-6) $xx ($y+5) $ink 3 }
    MapLabel $str ($x+$px+14) ($y-16) 20 $ink $true
}
function MapSheet($index,$title,$sub,$subtitle) {
    $g.Clear((MapColor $paper))
    $g.TextRenderingHint='AntiAliasGridFit'
    $g.InterpolationMode='HighQualityBicubic'
    $g.PixelOffsetMode='HighQuality'
    $g.SmoothingMode='AntiAlias'
    MapBox 48 34 65 64 $ink
    MapLabel $index 80 41 32 '#FFFFFF' $true 'Center'
    MapLabel $title 133 23 48 $ink $true
    MapLabel $sub 136 91 22 $soft
    MapLabel 'LW    /    SUMMER    •    DAY 501' 1624 37 25 $teal $true 'Far'
    MapLabel '人間 4人   /   鹿なし      北が上   ↑' 1624 84 22 $soft $false 'Far'
    MapLabel $subtitle $aside 147 30 $ink $true
    MapLine $aside 737 1624 737
    MapLine $aside 1014 1624 1014
}
function MapIsle($x,$y,$px,$units,$anchor) {
    $ratio=$atlas.n/$atlas.side
    $ox=$atlas.n/2 + $anchor[0]*$ratio
    $oy=$atlas.n/2 - ($anchor[1]-$atlas.centre_z)*$ratio
    $r=$units*$ratio/2
    $g.DrawImage($island,[Drawing.Rectangle]::new($x,$y,$px,$px),
        [single]($ox-$r),[single]($oy-$r),[single](2*$r),[single](2*$r),[Drawing.GraphicsUnit]::Pixel)
}
function MapLocated($x,$y,$width) {
    MapFrame $x $y $width $ink 8
    MapFrame $x $y $width $accent 4
}
$raw=[IO.File]::ReadAllBytes((Join-Path $folder 'island.bgr'))
$n=$atlas.n
if ($raw.Length -ne 3*$n*$n -or (3*$n)%4) { throw 'Unexpected raster size' }
$fmt24=[Drawing.Imaging.PixelFormat]::Format24bppRgb
$island=[Drawing.Bitmap]::new($n,$n,$fmt24)
$lock=$island.LockBits([Drawing.Rectangle]::new(0,0,$n,$n),'WriteOnly',$fmt24)
[Runtime.InteropServices.Marshal]::Copy($raw,0,$lock.Scan0,$raw.Length)
$island.UnlockBits($lock)
$sheet=[Drawing.Bitmap]::new(1672,1272)
$g=[Drawing.Graphics]::FromImage($sheet)
$worldScale=$span/$atlas.side
$districtSide=$atlas.cell*$atlas.local_n
$hx=$base+$span/2+$atlas.anchor[0]*$worldScale
$hy=$top+$span/2-($atlas.anchor[1]-$atlas.centre_z)*$worldScale
$half=$worldScale*$districtSide/2
MapSheet '01' '季節島　全体図' '4,096 × 4,096 LW　　東部の橙枠が人間の生活地区' '東部の地形　／　4倍'
MapIsle $base $top $span $atlas.side @(0,$atlas.centre_z)
MapIsle $aside 203 $inset 512 $atlas.anchor
MapLocated ($hx-$half) ($hy-$half) (2*$half)
MapLocated ($aside+($inset-$districtSide)/2) (203+($inset-$districtSide)/2) $districtSide
MapCircle ($aside+256) 459 10 $ink
MapCircle ($aside+256) 459 6 $accent
MapLine ($hx+$half) ($hy+$half) ($hx+68) ($hy+105) $ink 7
MapLine ($hx+$half) ($hy+$half) ($hx+68) ($hy+105) $accent 3
MapBox ($hx+40) ($hy+92) 193 54 $ink
MapLabel '東部拠点   02' ($hx+53) ($hy+101) 25 $accent $true
MapBox $aside 680 188 35 $ink
MapLabel '512 × 512 LW' ($aside+20) 681 22 '#FFFFFF' $true
MapScale $base 1217 128 '512 LW  /  5.12 km'
MapLabel '1 LW = 10 m　　地図の一辺は 40.96 km' 1072 1200 21 $soft $false 'Far'
MapLabel '東部拠点の位置' $aside 758 28 $teal $true
MapLabel "X  $($atlas.anchor[0])      Z  $($atlas.anchor[1])" $aside 804 42 $ink $true
MapLabel '橙枠の一辺は 128 LW（1.28 km）。' $aside 885 24
MapLabel '地図の一辺の 1/32 に相当する。' $aside 928 24
MapLabel '地表の見方' $aside 1037 25 $ink $true
foreach ($entry in @(@(1112,1097,'#23654C','森林'),@(1283,1097,'#8FB853','草原'),@(1450,1097,'#958777','高地'),@(1112,1158,'#46ABC9','河川'),@(1283,1158,'#123144','海'),@(1450,1158,'#DDB160','乾いた草原'))) {
    MapBox $entry[0] $entry[1] 29 29 $entry[2]
    MapLabel $entry[3] ($entry[0]+42) ($entry[1]-4) 23
}
MapLabel '陰影は起伏を示す。地区の詳細は図 02 へ。' $aside 1201 20 $soft
$sheet.Save((Join-Path $folder 'island-501.png'),[Drawing.Imaging.ImageFormat]::Png)
$island.Dispose()

$g.Dispose(); $sheet.Dispose()
$sheet=[Drawing.Bitmap]::new(1672,1352)
$g=[Drawing.Graphics]::FromImage($sheet)
# North is +z. Map the same continuous positions at both scales.
$cx=$base+$span/2; $cy=$top+$span/2; $px=$span/$districtSide
$ix=$aside+$inset/2; $iy=203+$inset/2; $zoom=$inset/16
function MapTrail($xOrigin,$yOrigin,$unit,$thick,$alpha) {
    $thinPen=[Drawing.Pen]::new([Drawing.Color]::FromArgb($alpha,(MapColor $pathColor)),[single]$thick)
    $torchPen=[Drawing.Pen]::new([Drawing.Color]::FromArgb(($alpha+30),(MapColor '#D65316')),[single]($thick+0.4))
    $start=$atlas.path[0]
    foreach ($end in $atlas.path) {
        $pen=if ($end[3]) { $torchPen } else { $thinPen }
        $g.DrawLine($pen,[single]($xOrigin+$unit*($start[0]-$atlas.home[0])),
            [single]($yOrigin-$unit*($start[1]-$atlas.home[1])),
            [single]($xOrigin+$unit*($end[0]-$atlas.home[0])),
            [single]($yOrigin-$unit*($end[1]-$atlas.home[1])))
        $start=$end
    }
    $thinPen.Dispose(); $torchPen.Dispose()
}
MapSheet '02' '東部拠点　切り取り図' '128 × 128 LW　　図 01 の橙枠と同じ地区。拠点中心を原点に表示' 'B の歩行経路　／　4倍'
$palette=@{grassland='#E7E5B7';forest='#558367';bank='#A0CBC0';water='#4097B4';rockland='#998B77'}
$tile=$px*$atlas.cell
$g.SmoothingMode='None'
for ($j=0; $j -lt $atlas.local_n; $j++) {
    for ($i=0; $i -lt $atlas.local_n; $i++) {
        $code=$atlas.surface[$j*$atlas.local_n+$i]
        MapBox ($base+$tile*$i) ($top+$span-$tile*($j+1)) $tile $tile $palette[$code]
    }
}
$g.SmoothingMode='AntiAlias'
foreach ($q in -48,-32,-16,0,16,32,48) {
    $xx=$cx+$px*$q; $yy=$cy-$px*$q
    MapLine $xx $top $xx ($top+$span) $ink 1 'Solid' 58
    MapLine $base $yy ($base+$span) $yy $ink 1 'Solid' 58
    MapLabel $q $xx 1178 18 $soft $false 'Center'
    MapLabel $q 40 ($yy-13) 18 $soft $false 'Far'
}
MapFrame $base $top $span '#657E70' 1.5
foreach ($o in $atlas.obstacles) {
    $xx=$cx+$px*($o.x-$atlas.home[0]); $yy=$cy-$px*($o.z-$atlas.home[1])
    MapCircle $xx $yy ($px*$o.radius) '#12382F'
}
foreach ($f in $atlas.sites) {
    $xx=$cx+$px*($f[0]-$atlas.home[0]); $yy=$cy-$px*($f[1]-$atlas.home[1])
    if ($f[2]) {
        MapCircle $xx $yy 7 '#FFFFFF'
        MapCircle $xx $yy 5 '#974320' 2.5
    } else { MapCircle $xx $yy 2.6 '#F7DF98' }
}
$point=$atlas.path | Where-Object { $_[2] -lt $atlas.nearest_sec } | Select-Object -Last 1
$bx=$cx+($point[0]-$atlas.home[0])*$px; $by=$cy-($point[1]-$atlas.home[1])*$px
$fx=$cx+($atlas.position[0]-$atlas.home[0])*$px; $fy=$cy-($atlas.position[1]-$atlas.home[1])*$px
if ([Math]::Abs([Math]::Sqrt(($bx-$fx)*($bx-$fx)+($by-$fy)*($by-$fy))/$px-$atlas.closest) -gt 0.00001) { throw 'Position mismatch' }
MapCircle $bx $by ($px*$atlas.shape) $ink 2 'Dash' 172
MapCircle $bx $by ($px*$atlas.food) '#FCFEFB' 0 'Solid' 88
MapCircle $bx $by ($px*$atlas.food) $teal 4
MapLine $bx $by $fx $fy '#FFFEF3' 7
MapLine $bx $by $fx $fy $hot 3 'Dash'
MapTrail $cx $cy $px 1 100
MapCircle $cx $cy ($px*$atlas.clearing) $ink 2 'Dot'
MapFrame ($cx-8*$px) ($cy-8*$px) (16*$px) $pathColor 3
MapCircle $bx $by 11 '#FFFFFF'
MapCircle $bx $by 8 $pathColor
MapCircle $fx $fy 16 '#FFFFFF'
MapCircle $fx $fy 12 $hot
MapCircle $fx $fy 4 '#FEDE73'
MapLine ($fx+14) $fy 602 $fy $hot 3
MapBox 602 ($fy-42) 353 86 $ink
MapLabel '採れる果実　1個' 620 ($fy-38) 27 '#FFCE7F' $true
MapLabel ('{0:N0}秒に D が採取' -f $atlas.pickup) 620 ($fy+4) 22 '#FFFFFF'
MapBox 559 389 277 54 $paper
MapLabel ('最短距離  {0:F2} LW' -f $atlas.closest) 574 398 24 $hot $true
MapLine ($bx+$px*$atlas.food) $by 708 $by $teal 2
MapBox 708 ($by-24) 293 48 $paper
MapLabel "食料の視認上限  $($atlas.food) LW" 722 ($by-19) 22 $teal $true
MapLine ($cx+64) ($cy+61) 707 796 $pathColor 2
MapBox 707 772 235 50 $paper
MapLabel '拠点と B の経路' 723 779 23 $pathColor $true
MapBox 578 971 315 48 $paper
MapLabel "形の認識上限  $($atlas.shape) LW" 593 976 23 $ink $true
MapLine 48 1272 1624 1272
MapBox 48 1296 25 25 $palette.forest; MapLabel '森林' 85 1291 22
MapBox 170 1296 25 25 $palette.grassland; MapLabel '草原' 207 1291 22
MapBox 290 1296 25 25 $palette.water; MapLabel '川' 326 1291 22
MapBox 393 1296 25 25 $palette.bank; MapLabel '川岸' 430 1291 22
MapCircle 547 1308 7 '#12382F'; MapLabel '木' 566 1291 22
MapCircle 659 1308 8 '#974320' 3; MapLabel '実のない果樹地点' 680 1291 22
MapCircle 932 1308 7 '#D4AE57'; MapLabel 'ドングリ地点（空）' 953 1291 22
MapScale $base 1232 128 '16 LW  /  160 m'
MapLabel '紫の点は B の最接近位置。円は向きや遮蔽を考慮する前の上限。' 1072 1215 21 $soft $false 'Far'

MapBox $aside 203 $inset $inset $palette.grassland
foreach ($q in -6,-4,-2,0,2,4,6) {
    $xx=$ix+$q*$zoom; $yy=$iy+$q*$zoom
    MapLine $xx 203 $xx 715 $ink 1 'Solid' 34
    MapLine $aside $yy 1624 $yy $ink 1 'Solid' 34
}
MapTrail $ix $iy $zoom 1.35 75
MapCircle $ix $iy ($atlas.clearing*$zoom) $ink 2.5 'Dash'
foreach ($h in $atlas.houses) {
    $xx=$ix+$zoom*($h.x-$atlas.home[0]); $yy=$iy-$zoom*($h.z-$atlas.home[1])
    MapCircle $xx $yy ($h.radius*$zoom) $ink
    MapLabel $h.owner.Substring(4).ToUpper() $xx ($yy-17) 23 '#FFFFFF' $true 'Center'
}
foreach ($l in $atlas.lights) {
    $xx=$ix+$zoom*($l.x-$atlas.home[0]); $yy=$iy-$zoom*($l.z-$atlas.home[1])
    $r=if ($l.intensity -gt 1) { 13 } else { 7 }
    MapCircle $xx $yy ($r+3) '#FFFFFF'
    MapCircle $xx $yy $r $hot
    if ($r -gt 7) { MapCircle $xx $yy 5 $accent }
}
$tower=$atlas.obstacles[0]
MapBox ($ix+($tower.x-$atlas.home[0])*$zoom-9) ($iy-($tower.z-$atlas.home[1])*$zoom-9) 18 18 $ink
MapCircle ($ix+$zoom*($point[0]-$atlas.home[0])) ($iy-$zoom*($point[1]-$atlas.home[1])) 10 '#FFFFFF'
MapCircle ($ix+$zoom*($point[0]-$atlas.home[0])) ($iy-$zoom*($point[1]-$atlas.home[1])) 7 $pathColor
MapBox $aside 203 215 40 $ink; MapLabel '破線は半径 6 LW' 1125 207 21 '#FFFFFF' $true
MapScale 1442 684 64 '2 LW'
MapFrame $aside 203 $inset $soft 1
MapLabel '紫は歩行、橙は薄暗い光への歩行。' $aside 750 23 $ink $true
MapLabel '中央は焚火、赤い小点は松明7本。' $aside 794 23
MapLabel '■ は塔、A〜D は個人宅。' $aside 832 23
MapLabel (('{0:N0}' -f ($atlas.path.Count-1))+' 回') $aside 890 33 $pathColor $true
MapLabel ('{0:F2} LW' -f $atlas.radius) 1390 890 33 $pathColor $true
MapLabel 'B の歩行回数' $aside 944 22 $soft
MapLabel '拠点からの最大距離' 1390 944 22 $soft
MapLabel ('果実への最接近   /   {0:N0} 秒' -f $atlas.nearest_sec) $aside 1038 26 $ink $true
MapLabel ('{0:F2} LW' -f $atlas.closest) $aside 1087 42 $hot $true
MapLabel '視認上限の約 4 倍' 1350 1106 23 $hot $true
MapLabel '果実の残存中、B は一度も' $aside 1160 23
MapLabel '食料を視認できる距離に入っていない。' $aside 1201 23
MapLabel ('空の果樹地点までの最短距離は {0:F2} LW' -f $atlas.min_site_gap) 1624 1291 21 $soft $false 'Far'
$sheet.Save((Join-Path $folder 'district-501.png'),[Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $sheet.Dispose()
