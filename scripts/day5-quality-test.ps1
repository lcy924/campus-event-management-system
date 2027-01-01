param(
    [string]$BaseUrl = 'http://127.0.0.1:8080'
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'env.ps1')
$projectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
Import-ProjectEnv -Path (Join-Path $projectRoot '.env')

$mysql = 'C:\Program Files\MySQL\MySQL Server 5.7\bin\mysql.exe'
$mysqlPort = Get-ProjectSetting -Name 'MYSQL_PORT' -DefaultValue '3307'
$rootPassword = Get-RequiredProjectSetting -Name 'MYSQL_ROOT_PASSWORD'
$runId = Get-Date -Format 'yyyyMMdd-HHmmss'
$usernamePrefix = "day5test_${runId}_"
$studentHash = '$2a$10$ah9a3u29UOceTnH0PGS0juc6XSWHM5cs7iHdt8sOL2vjuj.r302NS'
$script:passed = 0
$script:activityIds = [System.Collections.Generic.List[long]]::new()

function Invoke-DatabaseSql {
    param([string]$Sql)

    $previousPassword = $env:MYSQL_PWD
    try {
        $env:MYSQL_PWD = $rootPassword
        $output = $Sql |
            & $mysql "--host=127.0.0.1" "--port=$mysqlPort" '--user=root' '--protocol=TCP' `
                '--default-character-set=utf8mb4' '--database=campus_events' `
                '--batch' '--skip-column-names'
        if ($LASTEXITCODE -ne 0) {
            throw 'Database test query failed.'
        }
        return $output
    }
    finally {
        $env:MYSQL_PWD = $previousPassword
    }
}

function Invoke-Api {
    param(
        [string]$Method,
        [string]$Path,
        [object]$Body = $null,
        [string]$Token = $null
    )

    $headers = @{}
    if ($Token) {
        $headers.Authorization = "Bearer $Token"
    }
    $parameters = @{
        Uri = "$BaseUrl$Path"
        Method = $Method
        Headers = $headers
        SkipHttpErrorCheck = $true
        TimeoutSec = 20
    }
    if ($null -ne $Body) {
        $json = $Body | ConvertTo-Json -Compress -Depth 8
        $parameters.ContentType = 'application/json; charset=utf-8'
        $parameters.Body = [System.Text.Encoding]::UTF8.GetBytes($json)
    }

    $response = Invoke-WebRequest @parameters
    $jsonResult = $null
    if ($response.Content) {
        $jsonResult = $response.Content | ConvertFrom-Json
    }
    return [pscustomobject]@{
        Status = [int]$response.StatusCode
        Json = $jsonResult
        Raw = $response.Content
    }
}

function Pass([string]$Message) {
    $script:passed++
    Write-Host "[PASS] $Message"
}

function Assert-True([bool]$Condition, [string]$Message) {
    if (-not $Condition) {
        throw $Message
    }
    Pass $Message
}

function Assert-Status($Response, [int]$Expected, [string]$Message) {
    if ($Response.Status -ne $Expected) {
        throw "$Message (expected HTTP $Expected, actual $($Response.Status): $($Response.Raw))"
    }
    Pass "$Message -> HTTP $Expected"
}

function Get-DatabaseScalar([string]$Sql) {
    $rows = @(Invoke-DatabaseSql $Sql)
    if ($rows.Count -eq 0) {
        throw "Expected a database scalar but received no rows: $Sql"
    }
    return [string]$rows[0]
}

function New-TestActivity([string]$AdminToken) {
    $start = (Get-Date).AddDays(4).Date.AddHours(14)
    $body = @{
        title = "Day5 质量检查-$runId"
        category = '质量检查'
        description = 'Day 5 权限隔离、唯一约束和数据库索引质量检查临时活动。'
        location = '质量检查场地'
        startTime = $start.ToString('yyyy-MM-dd HH:mm:ss')
        endTime = $start.AddHours(2).ToString('yyyy-MM-dd HH:mm:ss')
        registrationDeadline = $start.AddDays(-1).ToString('yyyy-MM-dd HH:mm:ss')
        capacity = 5
        organizer = 'Day5 自动化测试'
    }
    $created = Invoke-Api POST '/api/admin/activities' $body $AdminToken
    if ($created.Status -ne 200) {
        throw "Day 5 test activity creation failed: $($created.Raw)"
    }
    $id = [long]$created.Json.data.id
    $script:activityIds.Add($id)
    $published = Invoke-Api POST "/api/admin/activities/$id/publish" $null $AdminToken
    if ($published.Status -ne 200) {
        throw "Day 5 test activity publish failed: $($published.Raw)"
    }
    return $id
}

Write-Host "Running Day 5 quality checks against $BaseUrl"

$failed = $false
try {
    $health = Invoke-Api GET '/api/health'
    Assert-Status $health 200 'Backend health endpoint is reachable'
    Assert-True ($health.Json.data.databaseVersion -match '^5\.7\.37') 'Quality checks use the project MySQL 5.7.37 instance'

    $adminLogin = Invoke-Api POST '/api/auth/login' @{
        username = 'admin'
        password = 'Admin@123456'
    }
    $studentLogin = Invoke-Api POST '/api/auth/login' @{
        username = 'student'
        password = 'Student@123456'
    }
    Assert-Status $adminLogin 200 'Administrator can log in'
    Assert-Status $studentLogin 200 'Student can log in'
    $adminToken = [string]$adminLogin.Json.data.token
    $studentToken = [string]$studentLogin.Json.data.token

    Assert-Status (Invoke-Api GET '/api/auth/me') 401 'Anonymous user cannot read the current account'
    Assert-Status (Invoke-Api GET '/api/admin/dashboard') 401 'Anonymous user cannot read dashboard data'
    Assert-Status (Invoke-Api GET '/api/admin/operation-logs') 401 'Anonymous user cannot read operation logs'
    Assert-Status (Invoke-Api GET '/api/registrations/me') 401 'Anonymous user cannot read registration records'
    Assert-Status (Invoke-Api GET '/api/admin/dashboard' $null $studentToken) 403 'Student cannot read administrator dashboard data'
    Assert-Status (Invoke-Api GET '/api/admin/operation-logs' $null $studentToken) 403 'Student cannot read administrator operation logs'
    Assert-Status (Invoke-Api GET '/api/admin/activities' $null $studentToken) 403 'Student cannot manage activities'
    Assert-Status (Invoke-Api GET '/api/admin/activities/1/check-in' $null $studentToken) 403 'Student cannot control check-in sessions'
    Assert-Status (Invoke-Api GET '/api/registrations/me' $null $adminToken) 403 'Administrator cannot use student-only registration list'
    Assert-Status (Invoke-Api POST '/api/activities/1/registrations' $null $adminToken) 403 'Administrator cannot register as a student'
    Assert-Status (Invoke-Api POST '/api/check-ins' @{ token = 'not-a-valid-token' } $adminToken) 403 'Administrator cannot submit student check-in'

    $testActivityId = New-TestActivity $adminToken
    $usersSql = @"
INSERT INTO app_user (username, password_hash, real_name, role, enabled)
VALUES
  ('${usernamePrefix}owner', '$studentHash', '质量检查学生甲', 'STUDENT', 1),
  ('${usernamePrefix}other', '$studentHash', '质量检查学生乙', 'STUDENT', 1),
  ('${usernamePrefix}disabled', '$studentHash', '质量检查禁用账号', 'STUDENT', 1);
"@
    Invoke-DatabaseSql $usersSql | Out-Null

    $ownerLogin = Invoke-Api POST '/api/auth/login' @{
        username = "${usernamePrefix}owner"
        password = 'Student@123456'
    }
    $otherLogin = Invoke-Api POST '/api/auth/login' @{
        username = "${usernamePrefix}other"
        password = 'Student@123456'
    }
    $disabledLogin = Invoke-Api POST '/api/auth/login' @{
        username = "${usernamePrefix}disabled"
        password = 'Student@123456'
    }
    Assert-Status $ownerLogin 200 'Temporary owner student can log in'
    Assert-Status $otherLogin 200 'Temporary second student can log in'
    Assert-Status $disabledLogin 200 'Temporary account can obtain a JWT while enabled'
    $ownerToken = [string]$ownerLogin.Json.data.token
    $otherToken = [string]$otherLogin.Json.data.token
    $disabledToken = [string]$disabledLogin.Json.data.token

    $registered = Invoke-Api POST "/api/activities/$testActivityId/registrations" $null $ownerToken
    Assert-Status $registered 200 'Owner student can register for the test activity'
    Assert-True ($registered.Json.data.myStatus -eq 'REGISTERED') 'Registration creates a REGISTERED record while capacity remains'
    Assert-Status (Invoke-Api POST "/api/activities/$testActivityId/registrations" $null $ownerToken) 409 'Duplicate registration is rejected'

    $ownerMine = Invoke-Api GET '/api/registrations/me?page=1&size=20' $null $ownerToken
    $otherMine = Invoke-Api GET '/api/registrations/me?page=1&size=20' $null $otherToken
    Assert-Status $ownerMine 200 'Owner student can read their own registration list'
    Assert-Status $otherMine 200 'Second student can read their own registration list'
    Assert-True (@($ownerMine.Json.data.records | Where-Object { [long]$_.activity.id -eq $testActivityId }).Count -eq 1) 'Owner list contains only the expected owned registration'
    Assert-True (@($otherMine.Json.data.records | Where-Object { [long]$_.activity.id -eq $testActivityId }).Count -eq 0) 'Second student list does not expose another student registration'

    $otherSummary = Invoke-Api GET "/api/activities/$testActivityId/registrations/me" $null $otherToken
    Assert-Status $otherSummary 200 'Second student can read aggregate capacity for a published activity'
    Assert-True ($null -eq $otherSummary.Json.data.registrationId) 'Second student receives no registration identifier belonging to the owner'
    Assert-True ($null -eq $otherSummary.Json.data.myStatus) 'Second student receives no personal status belonging to the owner'
    Assert-True ([long]$otherSummary.Json.data.registeredCount -eq 1) 'Aggregate occupied count includes the owner registration without exposing identity'

    $adminRoster = Invoke-Api GET "/api/admin/activities/$testActivityId/registrations?page=1&size=20" $null $adminToken
    Assert-Status $adminRoster 200 'Administrator can read the activity registration roster'
    Assert-True (@($adminRoster.Json.data.records | Where-Object { $_.username -eq "${usernamePrefix}owner" }).Count -eq 1) 'Administrator roster contains the owner student'
    Assert-True (@($adminRoster.Json.data.records | Where-Object { $_.username -eq "${usernamePrefix}other" }).Count -eq 0) 'Administrator roster does not invent records for non-registered students'

    Invoke-DatabaseSql "UPDATE app_user SET enabled=0 WHERE username='${usernamePrefix}disabled';" | Out-Null
    Assert-Status (Invoke-Api GET '/api/auth/me' $null $disabledToken) 401 'A JWT issued before account disable is rejected immediately'
    Assert-Status (Invoke-Api POST "/api/activities/$testActivityId/registrations" $null $disabledToken) 401 'Disabled account cannot use its existing JWT for registration'
    $disabledLoginAfter = Invoke-Api POST '/api/auth/login' @{
        username = "${usernamePrefix}disabled"
        password = 'Student@123456'
    }
    Assert-Status $disabledLoginAfter 401 'Disabled account cannot obtain a new JWT'

    $requiredIndexes = @(
        'app_user|uk_app_user_username|username|0',
        'registration|uk_registration_activity_user|activity_id,user_id|0',
        'registration|idx_registration_waitlist|activity_id,status,queue_at,id|1',
        'registration|idx_registration_checkin|activity_id,status,checked_in_at,id|1',
        'registration|idx_registration_user_updated|user_id,updated_at,id|1',
        'checkin_session|uk_checkin_session_token_hash|token_hash|0',
        'checkin_session|idx_checkin_session_activity|activity_id,closed_at,expires_at,id|1',
        'operation_log|idx_operation_log_created|created_at,id|1',
        'operation_log|idx_operation_log_action_created|action,created_at,id|1'
    )
    $actualIndexes = @(Invoke-DatabaseSql @"
SELECT CONCAT(
  TABLE_NAME, '|', INDEX_NAME, '|',
  GROUP_CONCAT(COLUMN_NAME ORDER BY SEQ_IN_INDEX), '|', MAX(NON_UNIQUE)
)
FROM information_schema.STATISTICS
WHERE TABLE_SCHEMA = 'campus_events'
GROUP BY TABLE_NAME, INDEX_NAME;
"@)
    foreach ($expectedIndex in $requiredIndexes) {
        Assert-True ($actualIndexes -contains $expectedIndex) "Required index is present: $expectedIndex"
    }

    $requiredConstraints = @(
        'activity|fk_activity_creator|FOREIGN KEY',
        'registration|uk_registration_activity_user|UNIQUE',
        'registration|fk_registration_activity|FOREIGN KEY',
        'registration|fk_registration_user|FOREIGN KEY',
        'checkin_session|uk_checkin_session_token_hash|UNIQUE',
        'checkin_session|fk_checkin_session_activity|FOREIGN KEY',
        'checkin_session|fk_checkin_session_creator|FOREIGN KEY',
        'operation_log|fk_operation_log_user|FOREIGN KEY'
    )
    $actualConstraints = @(Invoke-DatabaseSql @"
SELECT CONCAT(TABLE_NAME, '|', CONSTRAINT_NAME, '|', CONSTRAINT_TYPE)
FROM information_schema.TABLE_CONSTRAINTS
WHERE TABLE_SCHEMA = 'campus_events';
"@)
    foreach ($expectedConstraint in $requiredConstraints) {
        Assert-True ($actualConstraints -contains $expectedConstraint) "Required constraint is present: $expectedConstraint"
    }

    $tables = @('app_user', 'activity', 'registration', 'checkin_session', 'operation_log')
    $engines = @(Invoke-DatabaseSql @"
SELECT CONCAT(TABLE_NAME, '|', ENGINE)
FROM information_schema.TABLES
WHERE TABLE_SCHEMA = 'campus_events';
"@)
    foreach ($table in $tables) {
        Assert-True ($engines -contains "$table|InnoDB") "Table $table uses transactional InnoDB storage"
    }

    $queueColumnType = Get-DatabaseScalar @"
SELECT COLUMN_TYPE
FROM information_schema.COLUMNS
WHERE TABLE_SCHEMA = 'campus_events'
  AND TABLE_NAME = 'registration'
  AND COLUMN_NAME = 'queue_at';
"@
    Assert-True ($queueColumnType -eq 'datetime(6)') 'Waitlist queue timestamp keeps microsecond precision'
    $tokenColumnType = Get-DatabaseScalar @"
SELECT COLUMN_TYPE
FROM information_schema.COLUMNS
WHERE TABLE_SCHEMA = 'campus_events'
  AND TABLE_NAME = 'checkin_session'
  AND COLUMN_NAME = 'token_hash';
"@
    Assert-True ($tokenColumnType -eq 'binary(32)') 'Check-in token storage is a fixed 32-byte SHA-256 digest'

    Write-Host "All $($script:passed) Day 5 quality checks passed."
}
catch {
    $failed = $true
    Write-Error $_
}
finally {
    try {
        if ($script:activityIds.Count -gt 0) {
            $ids = ($script:activityIds | ForEach-Object { [string]$_ }) -join ','
            Invoke-DatabaseSql @"
DELETE FROM checkin_session WHERE activity_id IN ($ids);
DELETE FROM registration WHERE activity_id IN ($ids);
DELETE FROM operation_log WHERE target_type='ACTIVITY' AND target_id IN ($ids);
DELETE FROM activity WHERE id IN ($ids);
"@ | Out-Null
        }
        Invoke-DatabaseSql "DELETE FROM registration WHERE user_id IN (SELECT id FROM app_user WHERE username LIKE '${usernamePrefix}%'); DELETE FROM app_user WHERE username LIKE '${usernamePrefix}%';" | Out-Null
        Write-Host 'Day 5 test data was cleaned from MySQL.'
    }
    catch {
        $failed = $true
        Write-Warning "Day 5 test cleanup failed: $_"
    }
}

if ($failed) {
    exit 1
}
