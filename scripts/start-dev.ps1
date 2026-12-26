$ErrorActionPreference = 'Stop'

& (Join-Path $PSScriptRoot 'db.ps1') start
& (Join-Path $PSScriptRoot 'backend.ps1') start
& (Join-Path $PSScriptRoot 'frontend.ps1') start

Write-Host ''
Write-Host 'CampusFlow is ready:'
Write-Host '  Web:      http://127.0.0.1:5173'
Write-Host '  API:      http://127.0.0.1:8080/api'
Write-Host '  Database: 127.0.0.1:3307/campus_events'
