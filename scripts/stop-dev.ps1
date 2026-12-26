param(
    [switch]$KeepDatabase
)

$ErrorActionPreference = 'Stop'

& (Join-Path $PSScriptRoot 'frontend.ps1') stop
& (Join-Path $PSScriptRoot 'backend.ps1') stop
if (-not $KeepDatabase) {
    & (Join-Path $PSScriptRoot 'db.ps1') stop
}
