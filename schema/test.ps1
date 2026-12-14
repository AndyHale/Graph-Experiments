param(
    [ValidateSet('core-only','core-plus-mainframe')]
    [string]$Model
)

& (Join-Path $PSScriptRoot 'test-catalogue.ps1') @PSBoundParameters
