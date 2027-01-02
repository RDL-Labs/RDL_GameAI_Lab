# Standard village run. compare.ps1 also hosts the benchmark variants.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Godot,
    [Parameter(Mandatory)][string]$Julia,
    [Parameter(Mandatory)][string]$Source,
    [Parameter(Mandatory)][string]$Output,
    [switch]$FullDay,
    [switch]$AllowNightActivity,
    [ValidateRange(1,2147483647)][int]$Days = 1,
    [ValidateSet('npc_a','npc_b','npc_c','npc_d')][string]$TraceResident,
    [ValidateRange(0,2147483647)][int]$CheckLandmarksFrom,
    [string]$ReplayMesh,
    [ValidateRange(1,2147483647)][int]$StandardCrownsFrom
)
& (Join-Path $PSScriptRoot 'compare.ps1') @PSBoundParameters -Village
