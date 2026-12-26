param(
    [ValidateSet('start', 'stop', 'status')]
    [string]$Action = 'start'
)

$ErrorActionPreference = 'Stop'

$projectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$frontendDir = Join-Path $projectRoot 'frontend'
$logDir = Join-Path $env:LOCALAPPDATA 'CampusEvents\logs'
$outLog = Join-Path $logDir 'frontend.out.log'
$errLog = Join-Path $logDir 'frontend.err.log'
$frontendUrl = 'http://127.0.0.1:5173/'

function Test-Frontend {
    try {
        $response = Invoke-WebRequest -Uri $frontendUrl -TimeoutSec 2
        return $response.StatusCode -eq 200
    }
    catch {
        return $false
    }
}

switch ($Action) {
    'status' {
        if (Test-Frontend) {
            Write-Host "Frontend is running at $frontendUrl."
            exit 0
        }
        Write-Host 'Frontend is not running.'
        exit 1
    }

    'stop' {
        $listener = Get-NetTCPConnection -LocalPort 5173 -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($listener) {
            Stop-Process -Id $listener.OwningProcess -Force
            Write-Host "Stopped frontend process $($listener.OwningProcess)."
            exit 0
        }
        Write-Host 'Frontend is not running.'
        exit 0
    }

    'start' {
        if (Test-Frontend) {
            Write-Host "Frontend is already running at $frontendUrl."
            exit 0
        }

        $listener = Get-NetTCPConnection -LocalPort 5173 -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($listener) {
            throw "Port 5173 is already occupied by process $($listener.OwningProcess)."
        }

        New-Item -ItemType Directory -Force -Path $logDir | Out-Null
        $npm = (Get-Command npm.cmd -ErrorAction Stop).Source
        Start-Process -FilePath $npm `
            -ArgumentList @('run', 'dev', '--', '--host', '127.0.0.1', '--port', '5173') `
            -WorkingDirectory $frontendDir `
            -RedirectStandardOutput $outLog `
            -RedirectStandardError $errLog `
            -WindowStyle Hidden | Out-Null

        for ($i = 0; $i -lt 60; $i++) {
            Start-Sleep -Milliseconds 500
            if (Test-Frontend) {
                Write-Host "Frontend started at $frontendUrl."
                exit 0
            }
        }

        Write-Host 'Frontend did not become ready. Recent log:'
        if (Test-Path -LiteralPath $outLog) {
            Get-Content -LiteralPath $outLog -Tail 50
        }
        if (Test-Path -LiteralPath $errLog) {
            Get-Content -LiteralPath $errLog -Tail 30
        }
        exit 1
    }
}
