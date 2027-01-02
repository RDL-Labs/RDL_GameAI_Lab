# Windows. Run from any directory. Provide an unused output directory.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Godot,
    [Parameter(Mandatory)][string]$Julia,
    [Parameter(Mandatory)][string]$Source,
    [Parameter(Mandatory)][string]$Output,
    [switch]$Village,
    [switch]$FullDay,
    [switch]$AllowNightActivity,
    [ValidateRange(1,2147483647)][int]$Days = 1,
    [ValidateRange(0,2147483647)][int]$CheckLandmarksFrom,
    [string]$ReplayMesh,
    [ValidateRange(1,2147483647)][int]$StandardCrownsFrom,
    [switch]$Lighting,
    [switch]$NightReturn,
    [ValidateSet('off','scene','position','continuity','position_h','binding_h')][string]$NightRecall = 'off',
    [switch]$CheckOnly,
    [switch]$HouseStores,
    [switch]$ForageRoutes,
    [switch]$AcornRho,
    [switch]$AcornFovea,
    [switch]$AcornLookAround,
    [switch]$AcornReach,
    [switch]$AcornApproach,
    [switch]$AcornDetour,
    [switch]$FoodDetour,
    [switch]$FrontierGoal,
    [ValidateSet('npc_a','npc_b','npc_c','npc_d')][string]$TraceResident,
    [string]$EntryReference,
    [switch]$EntryRoute
)
$ErrorActionPreference = 'Stop'
if ($Days -gt 1 -and -not $FullDay) { throw 'Days requires FullDay' }
if ($FullDay -and -not $Village) { throw 'FullDay requires Village' }
if ($AllowNightActivity -and -not $FullDay) { throw 'AllowNightActivity requires FullDay' }
if ($PSBoundParameters.ContainsKey('CheckLandmarksFrom') -and -not $FullDay) { throw 'CheckLandmarksFrom requires FullDay' }
if ($ReplayMesh -or $StandardCrownsFrom) {
    if (-not ($ReplayMesh -and $StandardCrownsFrom -and $FullDay)) {
        throw 'Use ReplayMesh and StandardCrownsFrom together with FullDay'
    }
    $prefixMesh = (Resolve-Path -LiteralPath $ReplayMesh).Path
}
if ($NightRecall -ne 'off' -and -not $NightReturn) { throw 'NightRecall requires NightReturn' }
$nightTrace = $NightReturn -and $TraceResident -and $NightRecall -ne 'off'
if ($TraceResident -and -not ($FullDay -or $FoodDetour -or $nightTrace)) { throw 'TraceResident requires FullDay, FoodDetour or NightReturn with recall enabled' }
if ($FrontierGoal -and (-not $FoodDetour -or $TraceResident)) { throw 'FrontierGoal requires FoodDetour without TraceResident' }
$acornTrials = [int]$AcornRho.IsPresent + [int]$AcornFovea.IsPresent + [int]$AcornLookAround.IsPresent + [int]$AcornReach.IsPresent + [int]$AcornApproach.IsPresent
$acornTrials += [int]$AcornDetour.IsPresent + [int]$FoodDetour.IsPresent
$villageTrials = [int]$Village.IsPresent + [int]$Lighting.IsPresent + [int]$NightReturn.IsPresent
if ($villageTrials -and ($villageTrials -gt 1 -or $acornTrials -or $ForageRoutes -or $HouseStores -or $CheckOnly -or $EntryReference -or $EntryRoute)) { throw 'Run Village, Lighting or NightReturn separately' }
if ($acornTrials -gt 1) { throw 'Choose only one acorn trial' }
if ($acornTrials -and ($ForageRoutes -or $HouseStores -or $CheckOnly -or $EntryReference -or $EntryRoute)) { throw 'Run acorn trials separately' }
if ($ForageRoutes -and ($HouseStores -or $CheckOnly -or $EntryReference -or $EntryRoute)) { throw 'Run ForageRoutes separately' }
if ($HouseStores -and $CheckOnly) { throw 'Choose either HouseStores or CheckOnly' }
if ($EntryRoute -and -not ($HouseStores -or $EntryReference)) { throw 'EntryRoute requires HouseStores or a loaded EntryReference' }
if ($EntryReference) {
    if ($HouseStores -or $CheckOnly) { throw 'Run EntryReference separately' }
    $referencePath = (Resolve-Path -LiteralPath $EntryReference).Path
}
$godotPath = (Resolve-Path -LiteralPath $Godot).Path
$juliaPath = (Resolve-Path -LiteralPath $Julia).Path
$inputPath = (Resolve-Path -LiteralPath $Source).Path
if (Test-Path -LiteralPath $Output) { throw 'Output already exists' }
$dir = (New-Item -ItemType Directory -Path $Output).FullName
$scriptPath = 'experiments/island_lw/village_rgbd'
Push-Location (Join-Path $PSScriptRoot '../..')
try {
    node gui-p5/village/export-obstacles.cjs --layout gui-p5/village/spacious.json --out $dir
    if ($LASTEXITCODE) { throw 'Layout export failed' }
    # Use the same branch clearance as the village. Only an explicit
    # within-day replay starts both cameras on an archived mesh.
    $standardMesh = "$dir/mesh.bin"
    if ($ReplayMesh) {
        Copy-Item -LiteralPath $prefixMesh -Destination "$dir/mesh.bin"
        Copy-Item -LiteralPath "$prefixMesh.geometry" -Destination "$dir/mesh.bin.geometry"
        $standardMesh = "$dir/standard.bin"
    }
    $jlFlags = @('--startup-file=no','--threads=1,0','--gcthreads=1,0','--project=.','-O1')
    $template = if ($Village) { "$dir/village.bin" } else { $standardMesh }
    node gui-p5/village/export-eye-mesh.cjs "$dir/geometry.json" $template
    if ($LASTEXITCODE) { throw 'Camera mesh export failed' }
    if ($Village) {
        & $juliaPath @jlFlags "$scriptPath/godot_island_mesh.jl" $inputPath "$dir/geometry.json" $template $standardMesh
        if ($LASTEXITCODE) { throw 'Island obstacle export failed' }
    }
    # The Julia driver checks these optics against VillageEyes before measuring.
    $lens = '{"far":48,"eye":0.64,"down":17,"hfov":110,"near":0.025,"widths":[64,128]}'
    Set-Content -LiteralPath "$dir/lens.json" -Value $lens -Encoding Ascii
    $flags = @('--disable-render-loop','--disable-vsync','--audio-driver','Dummy',
        '--log-file',('"' + $dir + '\sensor.log"'),'--','--sensor',('"' + $dir + '"'))
    $camera = Start-Process -FilePath $godotPath -WorkingDirectory $PSScriptRoot -ArgumentList $flags -WindowStyle Hidden -PassThru
    try {
        $until = [datetime]::UtcNow.AddMinutes(1)
        while (-not (Test-Path -LiteralPath "$dir/endpoint.json")) {
            if ($camera.HasExited -or [datetime]::UtcNow -gt $until) { throw "Camera startup failed. See $dir/sensor.log" }
            Start-Sleep -Milliseconds 200
        }
        if ($nightTrace) {
            & $juliaPath @jlFlags "$scriptPath/night_position_trace.jl" $inputPath $dir $NightRecall ($TraceResident.ToLowerInvariant())
        } elseif ($NightReturn) {
            & $juliaPath @jlFlags "$scriptPath/night_return.jl" $inputPath $dir $NightRecall
        } elseif ($Lighting) {
            & $juliaPath @jlFlags "$scriptPath/light_probe.jl" $inputPath $dir
        } elseif ($FullDay) {
            $checkFrom = if ($PSBoundParameters.ContainsKey('CheckLandmarksFrom')) { $CheckLandmarksFrom } else { 'off' }
            $crownsFrom = if ($ReplayMesh) { $StandardCrownsFrom } else { 'off' }
            $dayArgs = @($inputPath,$dir,$checkFrom,$crownsFrom,$Days)
            if ($TraceResident) { $dayArgs += $TraceResident.ToLowerInvariant() }
            if ($AllowNightActivity) { $dayArgs += '--allow-night-activity' }
            if ($TraceResident) {
                & $juliaPath @jlFlags "$scriptPath/day_decision_trace.jl" @dayArgs
            } else {
                & $juliaPath @jlFlags "$scriptPath/day_recall.jl" @dayArgs
            }
        } elseif ($Village) {
            & $juliaPath @jlFlags "$scriptPath/village.jl" $inputPath $dir
        } elseif ($TraceResident) {
            & $juliaPath @jlFlags "$scriptPath/food_detour_trace.jl" $inputPath $dir --food-detour ($TraceResident.ToLowerInvariant())
        } elseif ($FrontierGoal) {
            & $juliaPath @jlFlags "$scriptPath/acorn_rho.jl" $inputPath $dir --food-detour --frontier-goal
        } elseif ($FoodDetour) {
            & $juliaPath @jlFlags "$scriptPath/acorn_rho.jl" $inputPath $dir --food-detour
        } elseif ($AcornDetour) {
            & $juliaPath @jlFlags "$scriptPath/acorn_rho.jl" $inputPath $dir --detour
        } elseif ($AcornApproach) {
            & $juliaPath @jlFlags "$scriptPath/acorn_rho.jl" $inputPath $dir --approach
        } elseif ($AcornReach) {
            & $juliaPath @jlFlags "$scriptPath/acorn_rho.jl" $inputPath $dir --reach
        } elseif ($AcornLookAround) {
            & $juliaPath @jlFlags "$scriptPath/acorn_rho.jl" $inputPath $dir --look-around
        } elseif ($AcornFovea) {
            & $juliaPath @jlFlags "$scriptPath/acorn_rho.jl" $inputPath $dir --fovea
        } elseif ($AcornRho) {
            & $juliaPath @jlFlags "$scriptPath/acorn_rho.jl" $inputPath $dir
        } elseif ($CheckOnly) {
            & $juliaPath @jlFlags "$scriptPath/godot_checks.jl" $dir
        } elseif ($ForageRoutes) {
            & $juliaPath @jlFlags "$scriptPath/house_stores.jl" $inputPath $dir --forage-routes
        } elseif ($HouseStores -and $EntryRoute) {
            & $juliaPath @jlFlags "$scriptPath/house_stores.jl" $inputPath $dir --routes
        } elseif ($HouseStores) {
            & $juliaPath @jlFlags "$scriptPath/house_stores.jl" $inputPath $dir
        } elseif ($EntryRoute) {
            & $juliaPath @jlFlags "$scriptPath/house_route.jl" $inputPath $dir $referencePath
        } elseif ($EntryReference) {
            & $juliaPath @jlFlags "$scriptPath/house_entry_audit.jl" $inputPath $dir $referencePath
        } else {
            & $juliaPath @jlFlags "$scriptPath/run_godot.jl" $inputPath $dir $dir
        }
        if ($LASTEXITCODE) { throw 'Julia trial failed' }
        if (-not $camera.WaitForExit(10000) -or $camera.ExitCode) { throw 'Sensor failed to close cleanly' }
    } finally {
        if (-not $camera.HasExited) { $camera.Kill() }
    }
    if ($nightTrace) {
        node "$scriptPath/night_position_report.cjs" $dir
        if ($LASTEXITCODE) { throw 'Night position report failed' }
        Write-Output "New moon diagnostic in $dir/position.html"
    } elseif ($NightReturn) {
        node "$scriptPath/night_return_report.cjs" $dir
        if ($LASTEXITCODE) { throw 'Night return report failed' }
        node "$scriptPath/night_return_plot.cjs" $dir
        if ($LASTEXITCODE) { throw 'Night return plot failed' }
    } elseif ($FullDay) {
        node "$scriptPath/day_recall_report.cjs" $dir
        if ($LASTEXITCODE) { throw 'Village day report failed' }
    } elseif ($ForageRoutes) {
        node "$scriptPath/house_store_report.cjs" $dir --forage-routes
        if ($LASTEXITCODE) { throw 'Foraging route audit failed' }
    } elseif ($HouseStores) {
        if ($EntryRoute) {
            node "$scriptPath/house_store_report.cjs" $dir --routes
        } else {
            node "$scriptPath/house_store_report.cjs" $dir
        }
        if ($LASTEXITCODE) { throw 'House store audit failed' }
    } elseif ($Lighting) {
        node "$scriptPath/lighting_report.cjs" $dir
        if ($LASTEXITCODE) { throw 'Lighting report failed' }
    } elseif (-not $Village -and -not $CheckOnly -and -not $EntryReference -and -not $acornTrials) {
        node "$scriptPath/godot_report.cjs" $dir
        if ($LASTEXITCODE) { throw 'Report failed' }
        node "$scriptPath/godot_eyes.cjs" $dir
        if ($LASTEXITCODE) { throw 'Figure failed' }
    }
} finally {
    Pop-Location
}
