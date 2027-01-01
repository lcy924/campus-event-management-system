param(
    [ValidateSet('start', 'stop', 'status')]
    [string]$Action = 'start'
)

$ErrorActionPreference = 'Stop'

$projectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
. (Join-Path $PSScriptRoot 'env.ps1')
Import-ProjectEnv -Path (Join-Path $projectRoot '.env')

$backendDir = Join-Path $projectRoot 'backend'
$logDir = Join-Path $env:LOCALAPPDATA 'CampusEvents\logs'
$outLog = Join-Path $logDir 'backend.out.log'
$errLog = Join-Path $logDir 'backend.err.log'
$healthUrl = 'http://127.0.0.1:8080/api/health'
$jarPath = Join-Path $backendDir 'target\campus-events-backend-1.0.0.jar'

function Test-Backend {
    try {
        $response = Invoke-RestMethod -Uri $healthUrl -TimeoutSec 2
        return $response.code -eq 0 -and $response.data.status -eq 'UP'
    }
    catch {
        return $false
    }
}

switch ($Action) {
    'status' {
        if (Test-Backend) {
            Write-Host 'Backend is running at http://127.0.0.1:8080.'
            exit 0
        }
        Write-Host 'Backend is not running.'
        exit 1
    }

    'stop' {
        $listener = Get-NetTCPConnection -LocalPort 8080 -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($listener) {
            Stop-Process -Id $listener.OwningProcess -Force
            Write-Host "Stopped backend process $($listener.OwningProcess)."
            exit 0
        }
        Write-Host 'Backend is not running.'
        exit 0
    }

    'start' {
        if (Test-Backend) {
            Write-Host 'Backend is already running at http://127.0.0.1:8080.'
            exit 0
        }

        $listener = Get-NetTCPConnection -LocalPort 8080 -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($listener) {
            throw "Port 8080 is already occupied by process $($listener.OwningProcess)."
        }

        $null = Get-RequiredProjectSetting -Name 'DB_USERNAME'
        $null = Get-RequiredProjectSetting -Name 'DB_PASSWORD'
        $jwtSecret = Get-RequiredProjectSetting -Name 'APP_JWT_SECRET'
        if ([System.Text.Encoding]::UTF8.GetByteCount($jwtSecret) -lt 32) {
            throw 'APP_JWT_SECRET must contain at least 32 bytes.'
        }

        New-Item -ItemType Directory -Force -Path $logDir | Out-Null
        $mvn = (Get-Command mvn.cmd -ErrorAction Stop).Source
        Write-Host 'Building backend...'
        Push-Location -LiteralPath $backendDir
        try {
            & $mvn '-q' '-DskipTests' 'package'
        }
        finally {
            Pop-Location
        }
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $jarPath)) {
            throw 'Backend build failed.'
        }

        $java = if ($env:JAVA_HOME -and (Test-Path -LiteralPath (Join-Path $env:JAVA_HOME 'bin\java.exe'))) {
            Join-Path $env:JAVA_HOME 'bin\java.exe'
        }
        else {
            (Get-Command java.exe -ErrorAction Stop).Source
        }
        Start-Process -FilePath $java `
            -ArgumentList @('-jar', $jarPath, '--spring.profiles.active=dev') `
            -WorkingDirectory $backendDir `
            -RedirectStandardOutput $outLog `
            -RedirectStandardError $errLog `
            -WindowStyle Hidden | Out-Null

        for ($i = 0; $i -lt 90; $i++) {
            Start-Sleep -Milliseconds 500
            if (Test-Backend) {
                Write-Host 'Backend started at http://127.0.0.1:8080.'
                exit 0
            }
        }

        Write-Host 'Backend did not become ready. Recent log:'
        if (Test-Path -LiteralPath $outLog) {
            Get-Content -LiteralPath $outLog -Tail 60
        }
        if (Test-Path -LiteralPath $errLog) {
            Get-Content -LiteralPath $errLog -Tail 30
        }
        exit 1
    }
}
