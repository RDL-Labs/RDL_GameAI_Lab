# Windows. Run from any directory. Provide an unused output directory.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Godot,
    [Parameter(Mandatory)][string]$Julia,
    [Parameter(Mandatory)][string]$Source,
    [Parameter(Mandatory)][string]$Output,
    [switch]$CheckOnly,
    [switch]$HouseStores,
    [switch]$ForageRoutes,
    [switch]$AcornRho,
    [switch]$AcornFovea,
    [string]$EntryReference,
    [switch]$EntryRoute
)
$ErrorActionPreference = 'Stop'
if ($AcornRho -and $AcornFovea) { throw 'Choose either AcornRho or AcornFovea' }
if (($AcornRho -or $AcornFovea) -and ($ForageRoutes -or $HouseStores -or $CheckOnly -or $EntryReference -or $EntryRoute)) { throw 'Run acorn trials separately' }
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
    node gui-p5/village/export-eye-mesh.cjs "$dir/geometry.json" "$dir/mesh.bin" --original-crowns
    if ($LASTEXITCODE) { throw 'Camera mesh export failed' }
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
        $jlFlags = @('--startup-file=no','--threads=1,0','--gcthreads=1,0','--project=.','-O1')
        if ($AcornFovea) {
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
    if ($ForageRoutes) {
        node "$scriptPath/house_store_report.cjs" $dir --forage-routes
        if ($LASTEXITCODE) { throw 'Foraging route audit failed' }
    } elseif ($HouseStores) {
        if ($EntryRoute) {
            node "$scriptPath/house_store_report.cjs" $dir --routes
        } else {
            node "$scriptPath/house_store_report.cjs" $dir
        }
        if ($LASTEXITCODE) { throw 'House store audit failed' }
    } elseif (-not $CheckOnly -and -not $EntryReference -and -not $AcornRho -and -not $AcornFovea) {
        node "$scriptPath/godot_report.cjs" $dir
        if ($LASTEXITCODE) { throw 'Report failed' }
        node "$scriptPath/godot_eyes.cjs" $dir
        if ($LASTEXITCODE) { throw 'Figure failed' }
    }
} finally {
    Pop-Location
}
