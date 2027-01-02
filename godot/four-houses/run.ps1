# Standard village run. compare.ps1 also hosts the benchmark variants.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Godot,
    [Parameter(Mandatory)][string]$Julia,
    [Parameter(Mandatory)][string]$Source,
    [Parameter(Mandatory)][string]$Output
)
& (Join-Path $PSScriptRoot 'compare.ps1') @PSBoundParameters -Village
