# Standard village run. compare.ps1 also hosts the benchmark variants.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Godot,
    [Parameter(Mandatory)][string]$Julia,
    [Parameter(Mandatory)][string]$Source,
    [Parameter(Mandatory)][string]$Output,
    [switch]$FullDay,
    [ValidateRange(0,2147483647)][int]$CheckLandmarksFrom
)
& (Join-Path $PSScriptRoot 'compare.ps1') @PSBoundParameters -Village
