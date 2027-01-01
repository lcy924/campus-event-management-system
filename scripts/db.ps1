param(
    [ValidateSet('start', 'stop', 'status')]
    [string]$Action = 'start'
)

$ErrorActionPreference = 'Stop'

$projectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
. (Join-Path $PSScriptRoot 'env.ps1')
Import-ProjectEnv -Path (Join-Path $projectRoot '.env')

$mysqlBase = 'C:\Program Files\MySQL\MySQL Server 5.7'
$mysqld = Join-Path $mysqlBase 'bin\mysqld.exe'
$mysql = Join-Path $mysqlBase 'bin\mysql.exe'
$mysqladmin = Join-Path $mysqlBase 'bin\mysqladmin.exe'
$port = [int](Get-ProjectSetting -Name 'MYSQL_PORT' -DefaultValue '3307')
$rootPassword = Get-RequiredProjectSetting -Name 'MYSQL_ROOT_PASSWORD'
$appUsername = Get-ProjectSetting -Name 'DB_USERNAME' -DefaultValue 'campus_app'
$appPassword = Get-RequiredProjectSetting -Name 'DB_PASSWORD'
$runtimeDir = Join-Path $env:LOCALAPPDATA 'CampusEvents'
$dataDir = Join-Path $runtimeDir 'mysql-data'
$logFile = Join-Path $runtimeDir 'mysql-error.log'
$pidFile = Join-Path $runtimeDir 'mysql.pid'
$initScript = Join-Path $projectRoot 'database\init.sql'
$day3MigrationScript = Join-Path $projectRoot 'database\day3-checkin.sql'
$day5MigrationScript = Join-Path $projectRoot 'database\day5-quality.sql'

if (-not (Test-Path -LiteralPath $mysqld)) {
    throw "MySQL 5.7 was not found at $mysqld"
}
if ($appUsername -notmatch '^[A-Za-z0-9_]+$') {
    throw "DB_USERNAME may contain only letters, numbers, and underscores."
}

function Set-MySqlPassword([string]$Password) {
    if ([string]::IsNullOrEmpty($Password)) {
        Remove-Item Env:MYSQL_PWD -ErrorAction SilentlyContinue
    }
    else {
        $env:MYSQL_PWD = $Password
    }
}

function Test-MySqlReady([string]$Password, [int]$Attempts = 1) {
    $mysqlArgs = @("--host=127.0.0.1", "--port=$port", '--user=root', '--protocol=TCP', '--connect-timeout=2', '--batch', '--skip-column-names')
    for ($i = 0; $i -lt $Attempts; $i++) {
        Set-MySqlPassword $Password
        & $mysql @mysqlArgs --execute='SELECT 1' 2>$null | Out-Null
        if ($LASTEXITCODE -eq 0) {
            return $true
        }
        if ($i -lt $Attempts - 1) {
            Start-Sleep -Milliseconds 500
        }
    }
    return $false
}

function Invoke-InitSql {
    Set-MySqlPassword $rootPassword
    Get-Content -LiteralPath $initScript -Raw -Encoding UTF8 |
        & $mysql "--host=127.0.0.1" "--port=$port" '--user=root' '--protocol=TCP' '--default-character-set=utf8mb4'
    if ($LASTEXITCODE -ne 0) {
        throw 'Database initialization script failed.'
    }
    Get-Content -LiteralPath $day3MigrationScript -Raw -Encoding UTF8 |
        & $mysql "--host=127.0.0.1" "--port=$port" '--user=root' '--protocol=TCP' '--default-character-set=utf8mb4'
    if ($LASTEXITCODE -ne 0) {
        throw 'Day 3 check-in migration failed.'
    }
    Get-Content -LiteralPath $day5MigrationScript -Raw -Encoding UTF8 |
        & $mysql "--host=127.0.0.1" "--port=$port" '--user=root' '--protocol=TCP' '--default-character-set=utf8mb4'
    if ($LASTEXITCODE -ne 0) {
        throw 'Day 5 quality index migration failed.'
    }
    Set-AppDatabaseAccount
}

function ConvertTo-MySqlHexLiteral([string]$Value) {
    $hex = -join ([System.Text.Encoding]::UTF8.GetBytes($Value) | ForEach-Object { $_.ToString('X2') })
    return "0x$hex"
}

function Invoke-RootSql([string]$Sql) {
    Set-MySqlPassword $rootPassword
    $Sql | & $mysql "--host=127.0.0.1" "--port=$port" '--user=root' '--protocol=TCP' '--default-character-set=utf8mb4'
    if ($LASTEXITCODE -ne 0) {
        throw 'Root SQL statement failed.'
    }
}

function Set-RootPassword([string]$NewPassword) {
    $passwordHex = ConvertTo-MySqlHexLiteral $NewPassword
    $sql = @"
SET @new_password = CONVERT($passwordHex USING utf8mb4);
SET @sql = CONCAT("ALTER USER 'root'@'localhost' IDENTIFIED BY ", QUOTE(@new_password));
PREPARE stmt FROM @sql;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;
"@
    Invoke-RootSql $sql
}

function Set-AppDatabaseAccount {
    $usernameHex = ConvertTo-MySqlHexLiteral $appUsername
    $passwordHex = ConvertTo-MySqlHexLiteral $appPassword
    $sql = @"
USE campus_events;
SET @app_username = CONVERT($usernameHex USING utf8mb4);
SET @app_password = CONVERT($passwordHex USING utf8mb4);
SET @sql = CONCAT('CREATE USER IF NOT EXISTS ''', @app_username, '''@''%'' IDENTIFIED BY ', QUOTE(@app_password));
PREPARE stmt FROM @sql;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;
SET @sql = CONCAT('ALTER USER ''', @app_username, '''@''%'' IDENTIFIED BY ', QUOTE(@app_password));
PREPARE stmt FROM @sql;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;
SET @sql = CONCAT('GRANT SELECT, INSERT, UPDATE, DELETE ON campus_events.* TO ''', @app_username, '''@''%''');
PREPARE stmt FROM @sql;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;
FLUSH PRIVILEGES;
"@
    Invoke-RootSql $sql
}

switch ($Action) {
    'status' {
        if (Test-MySqlReady $rootPassword) {
            Set-MySqlPassword $rootPassword
            $version = & $mysql "--host=127.0.0.1" "--port=$port" '--user=root' '--protocol=TCP' '--batch' '--skip-column-names' '--execute=SELECT VERSION()'
            Write-Host "MySQL is running on 127.0.0.1:$port (version $version)."
            exit 0
        }

        Write-Host "MySQL is not running on 127.0.0.1:$port."
        exit 1
    }

    'stop' {
        if (-not (Test-MySqlReady $rootPassword)) {
            Write-Host "MySQL is not running on 127.0.0.1:$port."
            exit 0
        }

        Set-MySqlPassword $rootPassword
        & $mysqladmin "--host=127.0.0.1" "--port=$port" '--user=root' '--protocol=TCP' shutdown
        if ($LASTEXITCODE -ne 0) {
            throw 'Failed to stop the project MySQL instance.'
        }
        Write-Host 'Project MySQL instance stopped.'
        exit 0
    }

    'start' {
        if (Test-MySqlReady $rootPassword) {
            Invoke-InitSql
            Write-Host "MySQL is already running on 127.0.0.1:$port."
            exit 0
        }

        New-Item -ItemType Directory -Force -Path $runtimeDir | Out-Null
        $fresh = -not (Test-Path -LiteralPath (Join-Path $dataDir 'mysql'))

        # Recover cleanly if a previous run initialized the data directory but
        # stopped before securing the temporary empty root password.
        if (-not $fresh -and (Test-MySqlReady '')) {
            $newRootPassword = $rootPassword
            $rootPassword = ''
            Set-RootPassword $newRootPassword
            $rootPassword = $newRootPassword
            Invoke-InitSql
            Write-Host "MySQL initialized and running on 127.0.0.1:$port."
            exit 0
        }

        if ($fresh) {
            New-Item -ItemType Directory -Force -Path $dataDir | Out-Null
            & $mysqld --initialize-insecure "--basedir=$mysqlBase" "--datadir=$dataDir" --console
            if ($LASTEXITCODE -ne 0) {
                throw 'MySQL data directory initialization failed.'
            }
        }

        $arguments = @(
            "`"--basedir=$mysqlBase`"",
            "`"--datadir=$dataDir`"",
            "--port=$port",
            '--bind-address=127.0.0.1',
            '--character-set-server=utf8mb4',
            '--collation-server=utf8mb4_unicode_ci',
            "`"--log-error=$logFile`"",
            "`"--pid-file=$pidFile`""
        )
        Start-Process -FilePath $mysqld -ArgumentList $arguments -WindowStyle Hidden | Out-Null

        if ($fresh) {
            if (-not (Test-MySqlReady '' 60)) {
                throw "MySQL did not become ready. See $logFile"
            }
            $newRootPassword = $rootPassword
            $rootPassword = ''
            Set-RootPassword $newRootPassword
            $rootPassword = $newRootPassword
        }
        elseif (-not (Test-MySqlReady $rootPassword 60)) {
            throw "MySQL did not become ready. See $logFile"
        }

        Invoke-InitSql
        Set-MySqlPassword $rootPassword
        $version = & $mysql "--host=127.0.0.1" "--port=$port" '--user=root' '--protocol=TCP' '--batch' '--skip-column-names' '--execute=SELECT VERSION()'
        Write-Host "MySQL started on 127.0.0.1:$port (version $version)."
        exit 0
    }
}
