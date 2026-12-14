param(
    [string]$Spec,
    [ValidateSet('core-only','core-plus-mainframe')]
    [string]$Model,
    [string]$MainframeSpec,
    [switch]$Load
)

& (Join-Path $PSScriptRoot 'catalogue.ps1') @PSBoundParameters
