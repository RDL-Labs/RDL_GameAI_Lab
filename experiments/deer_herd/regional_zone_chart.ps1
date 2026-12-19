# Day-end observations for the --zones trial. Keep the founding order, omit calves.
param([Parameter(Mandatory)][string]$Run,[Parameter(Mandatory)][string]$OutputPng)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Drawing
$rows=@(Get-Content -LiteralPath (Join-Path $Run 'days.jsonl') | ForEach-Object { $_ | ConvertFrom-Json })
if ($rows.Count -ne 390 -or $rows[-1].day -ne 390) { throw 'Expected days 1 through 390' }
$done=Get-Content -LiteralPath (Join-Path $Run 'completed.json') -Raw | ConvertFrom-Json
if ($done.layout -ne 'zones' -or $done.founders.Count -ne 24) { throw 'Expected six climate release groups' }
$names=@('北部','高山','西部','東部','南部','沿岸')
$palette=@('#3766AA','#8654A1','#158475','#D49324','#B15436','#62B9DA')
$sheet=[Drawing.Bitmap]::new(1590,1045)
$g=[Drawing.Graphics]::FromImage($sheet)
$g.Clear([Drawing.Color]::White)
$g.TextRenderingHint='AntiAliasGridFit'
function Write-ZoneText($label,$x,$y,$px,$hex='#183345') {
    $font=[Drawing.Font]::new('Yu Gothic',$px,[Drawing.FontStyle]::Bold,[Drawing.GraphicsUnit]::Pixel)
    $brush=[Drawing.SolidBrush]::new([Drawing.ColorTranslator]::FromHtml($hex))
    $g.DrawString([string]$label,$font,$brush,[single]$x,[single]$y)
    $brush.Dispose()
    $font.Dispose()
}
function Add-ZoneBand($hex,$x,$y,$w,$h) {
    $brush=[Drawing.SolidBrush]::new([Drawing.ColorTranslator]::FromHtml($hex))
    $g.FillRectangle($brush,[int]$x,[int]$y,[int]$w,[int]$h)
    $brush.Dispose()
}
$left=222
$top=222
Write-ZoneText '鹿24頭の出発地と日末の居場所' 38 18 39
Write-ZoneText '季節島  /  390日間' 1304 32 23 '#476175'
Write-ZoneText '帯の色はその日の終わりにいた気候区を示す。数字は個体番号。死亡日から先は空白。' 40 84 21 '#546979'
for ($j=0;$j -lt 6;$j++) {
    $x=43+$j*161
    Add-ZoneBand $palette[$j] $x 139 28 19
    Write-ZoneText $names[$j] ($x+36) 131 21
}
Write-ZoneText '出発区' 36 178 21
Write-ZoneText '最終状態' 1450 178 21
foreach ($day in 1,90,180,270,360,390) {
    $x=$left+3*($day-1)
    Write-ZoneText "$day 日" ($x-22) 181 18 '#476175'
    Add-ZoneBand '#CDD8DE' $x ($top-7) 1 770
}
for ($i=0;$i -lt 24;$i++) {
    $group=[math]::Floor($i/4)
    $y=$top+129*$group+28*($i%4)
    if ($i%4 -eq 0) {
        Add-ZoneBand $palette[$group] 42 ($y+2) 6 103
        Write-ZoneText $names[$group] 56 ($y+36) 24
    }
    $sex=if ($done.founders[$i].female) {'雌'} else {'雄'}
    Write-ZoneText ('{0,2}  {1}' -f ($i+1),$sex) 136 ($y-3) 18 '#476175'
    $endLabel='生存'
    $ink='#276455'
    $band=0
    $startX=$left
    foreach ($row in $rows) {
        $x=$left+3*($row.day-1)
        if (!$row.bodies[$i].alive) {
            $endLabel="$($row.day) 日死亡"
            $ink='#A24433'
            break
        }
        $zone=$row.locations[$i].zone
        if ($zone -lt 1 -or $zone -gt 6) { throw "Invalid zone $zone" }
        if ($band -ne $zone) {
            if ($band -gt 0) { Add-ZoneBand $palette[$band-1] $startX $y ($x-$startX) 22 }
            $startX=$x
            $band=$zone
        }
    }
    if ($rows[-1].bodies[$i].alive) { $x+=3 }
    if ($band -gt 0) { Add-ZoneBand $palette[$band-1] $startX $y ($x-$startX) 22 }
    Write-ZoneText $endLabel 1450 ($y-3) 18 $ink
}
Write-ZoneText '1〜90日 春　　91〜180日 夏　　181〜270日 秋　　271〜360日 冬　　361〜390日 翌春' 40 993 20 '#476175'
$sheet.Save($OutputPng,[Drawing.Imaging.ImageFormat]::Png)
$g.Dispose()
$sheet.Dispose()
