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
$usernamePrefix = "day4test_${runId}_"
$studentHash = '$2a$10$ah9a3u29UOceTnH0PGS0juc6XSWHM5cs7iHdt8sOL2vjuj.r302NS'
$script:passed = 0
$script:activityId = $null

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

function Assert-Equal($Actual, $Expected, [string]$Message) {
    if ($Actual -ne $Expected) {
        throw "$Message (expected: $Expected, actual: $Actual)"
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

function ConvertTo-JsonString([string]$Value) {
    return $Value.Replace('\', '\\').Replace("'", "\'")
}

function Expected-Rate([long]$Numerator, [long]$Denominator) {
    if ($Denominator -le 0) {
        return 0.0
    }
    return [Math]::Floor(($Numerator * 10000.0) / $Denominator + 0.5) / 100.0
}

Write-Host "Running Day 4 dashboard and operation-log tests against $BaseUrl"

$failed = $false
try {
    $health = Invoke-Api GET '/api/health'
    Assert-Status $health 200 'Day 4 test reaches backend health endpoint'

    $adminLogin = Invoke-Api POST '/api/auth/login' @{
        username = 'admin'
        password = 'Admin@123456'
    }
    Assert-Status $adminLogin 200 'Administrator logs in for dashboard tests'
    $adminToken = [string]$adminLogin.Json.data.token

    $studentLogin = Invoke-Api POST '/api/auth/login' @{
        username = 'student'
        password = 'Student@123456'
    }
    Assert-Status $studentLogin 200 'Student logs in for permission checks'
    $studentToken = [string]$studentLogin.Json.data.token

    $anonymousDashboard = Invoke-Api GET '/api/admin/dashboard'
    Assert-Status $anonymousDashboard 401 'Anonymous user cannot read the dashboard'
    $studentDashboard = Invoke-Api GET '/api/admin/dashboard' $null $studentToken
    Assert-Status $studentDashboard 403 'Student JWT cannot read the administrator dashboard'
    $studentLogs = Invoke-Api GET '/api/admin/operation-logs' $null $studentToken
    Assert-Status $studentLogs 403 'Student JWT cannot read administrator operation logs'
    $invalidLogPageSize = Invoke-Api GET '/api/admin/operation-logs?page=1&size=51' $null $adminToken
    Assert-Status $invalidLogPageSize 400 'Operation-log page size validation rejects values above 50'

    $baselineDashboard = Invoke-Api GET '/api/admin/dashboard' $null $adminToken
    Assert-Status $baselineDashboard 200 'Administrator reads baseline dashboard statistics'
    $baselineLogs = Invoke-Api GET '/api/admin/operation-logs?page=1&size=1' $null $adminToken
    Assert-Status $baselineLogs 200 'Administrator reads baseline operation-log total'

    $start = (Get-Date).AddDays(2).Date.AddHours(14)
    $activityTitle = "Day4 仪表盘联调活动-$runId"
    $category = "Day4测试-$runId"
    $created = Invoke-Api POST '/api/admin/activities' @{
        title = $activityTitle
        category = $category
        description = '用于验证第 4 天仪表盘聚合、热门排行和操作日志的真实接口测试活动。'
        location = '数据中心 401'
        startTime = $start.ToString('yyyy-MM-dd HH:mm:ss')
        endTime = $start.AddHours(2).ToString('yyyy-MM-dd HH:mm:ss')
        registrationDeadline = $start.AddDays(-1).ToString('yyyy-MM-dd HH:mm:ss')
        capacity = 1
        organizer = 'Day4 自动化测试'
    } $adminToken
    Assert-Status $created 200 'Administrator creates a temporary dashboard test activity'
    $script:activityId = [long]$created.Json.data.id

    $published = Invoke-Api POST "/api/admin/activities/$($script:activityId)/publish" $null $adminToken
    Assert-Status $published 200 'Administrator publishes the dashboard test activity'

    $studentRows = [System.Collections.Generic.List[string]]::new()
    for ($i = 1; $i -le 3; $i++) {
        $username = "$usernamePrefix$($i.ToString('00'))"
        $realName = ConvertTo-JsonString "Day4 User $($i.ToString('00'))"
        $studentRows.Add("('$username','$studentHash','$realName','STUDENT',1)")
    }
    Invoke-DatabaseSql @"
INSERT INTO app_user (username, password_hash, real_name, role, enabled)
VALUES $($studentRows -join ',');
"@ | Out-Null
    $createdUsers = @(Invoke-DatabaseSql @"
SELECT username
FROM app_user
WHERE username LIKE '$usernamePrefix%'
ORDER BY username;
"@)
    Assert-Equal $createdUsers.Count 3 'Created three isolated student accounts for the dashboard fixture'

    $tokens = [System.Collections.Generic.List[string]]::new()
    foreach ($username in $createdUsers) {
        $login = Invoke-Api POST '/api/auth/login' @{
            username = [string]$username
            password = 'Student@123456'
        }
        if ($login.Status -ne 200) {
            throw "Temporary student login failed: $($login.Raw)"
        }
        $tokens.Add([string]$login.Json.data.token)
    }

    $firstRegistration = Invoke-Api POST "/api/activities/$($script:activityId)/registrations" $null $tokens[0]
    Assert-Status $firstRegistration 200 'First student receives the only formal place'
    $secondRegistration = Invoke-Api POST "/api/activities/$($script:activityId)/registrations" $null $tokens[1]
    Assert-Status $secondRegistration 200 'Second student enters the waitlist'
    $thirdRegistration = Invoke-Api POST "/api/activities/$($script:activityId)/registrations" $null $tokens[2]
    Assert-Status $thirdRegistration 200 'Third student also enters the waitlist'

    Invoke-DatabaseSql @"
UPDATE activity
SET start_time = DATE_SUB(NOW(), INTERVAL 1 MINUTE),
    end_time = DATE_ADD(NOW(), INTERVAL 1 HOUR)
WHERE id = $($script:activityId);
"@ | Out-Null
    $opened = Invoke-Api POST "/api/admin/activities/$($script:activityId)/check-in/open" $null $adminToken
    Assert-Status $opened 200 'Administrator opens the temporary activity check-in session'
    $qrContent = [string]$opened.Json.data.qrContent
    if ($qrContent -notmatch '#t=([A-Za-z0-9_-]{43})$') {
        throw 'Opened check-in response does not contain a valid token.'
    }
    $checkinToken = [string]$Matches[1]
    $checkedIn = Invoke-Api POST '/api/check-ins' @{ token = $checkinToken } $tokens[0]
    Assert-Status $checkedIn 200 'Formal student checks in for the dashboard fixture'

    $dashboardResponse = Invoke-Api GET '/api/admin/dashboard' $null $adminToken
    Assert-Status $dashboardResponse 200 'Administrator reads dashboard statistics after fixture actions'
    $dashboard = $dashboardResponse.Json.data

    $dbActivityCount = [long](Get-DatabaseScalar 'SELECT COUNT(*) FROM activity;')
    $dbPublishedCount = [long](Get-DatabaseScalar "SELECT COUNT(*) FROM activity WHERE status='PUBLISHED';")
    $dbDraftCount = [long](Get-DatabaseScalar "SELECT COUNT(*) FROM activity WHERE status='DRAFT';")
    $dbCancelledCount = [long](Get-DatabaseScalar "SELECT COUNT(*) FROM activity WHERE status='CANCELLED';")
    $dbFormalCount = [long](Get-DatabaseScalar @"
SELECT COUNT(*)
FROM registration r
INNER JOIN activity a ON a.id = r.activity_id
WHERE a.status = 'PUBLISHED' AND r.status IN ('REGISTERED','CHECKED_IN');
"@)
    $dbWaitlistCount = [long](Get-DatabaseScalar @"
SELECT COUNT(*)
FROM registration r
INNER JOIN activity a ON a.id = r.activity_id
WHERE a.status = 'PUBLISHED' AND r.status = 'WAITLISTED';
"@)
    $dbCheckedInCount = [long](Get-DatabaseScalar @"
SELECT COUNT(*)
FROM registration r
INNER JOIN activity a ON a.id = r.activity_id
WHERE a.status = 'PUBLISHED' AND r.status = 'CHECKED_IN';
"@)
    $dbPublishedCapacity = [long](Get-DatabaseScalar "SELECT COALESCE(SUM(capacity),0) FROM activity WHERE status='PUBLISHED';")

    Assert-Equal ([long]$dashboard.activityCount) $dbActivityCount 'Dashboard activity count equals the database aggregate'
    Assert-Equal ([long]$dashboard.publishedActivityCount) $dbPublishedCount 'Dashboard published count equals the database aggregate'
    Assert-Equal ([long]$dashboard.draftActivityCount) $dbDraftCount 'Dashboard draft count equals the database aggregate'
    Assert-Equal ([long]$dashboard.cancelledActivityCount) $dbCancelledCount 'Dashboard cancelled count equals the database aggregate'
    Assert-Equal ([long]$dashboard.formalRegistrationCount) $dbFormalCount 'Dashboard formal registration count equals the database aggregate'
    Assert-Equal ([long]$dashboard.waitlistCount) $dbWaitlistCount 'Dashboard waitlist count equals the database aggregate'
    Assert-Equal ([long]$dashboard.checkedInCount) $dbCheckedInCount 'Dashboard checked-in count equals the database aggregate'
    Assert-Equal ([long]$dashboard.publishedCapacity) $dbPublishedCapacity 'Dashboard published capacity equals the database aggregate'
    Assert-Equal ([long]$dashboard.activityCount) ([long]$baselineDashboard.Json.data.activityCount + 1) 'Dashboard activity count increases by one for the fixture'
    Assert-Equal ([long]$dashboard.formalRegistrationCount) ([long]$baselineDashboard.Json.data.formalRegistrationCount + 1) 'Checked-in student remains in the formal registration total'
    Assert-Equal ([long]$dashboard.waitlistCount) ([long]$baselineDashboard.Json.data.waitlistCount + 2) 'Dashboard waitlist total increases by two'
    Assert-Equal ([long]$dashboard.checkedInCount) ([long]$baselineDashboard.Json.data.checkedInCount + 1) 'Dashboard checked-in total increases by one'

    $expectedRegistrationRate = Expected-Rate $dbFormalCount $dbPublishedCapacity
    $expectedCheckinRate = Expected-Rate $dbCheckedInCount $dbFormalCount
    Assert-True ([Math]::Abs([double]$dashboard.registrationRate - $expectedRegistrationRate) -lt 0.001) 'Backend registration rate matches formal registrations divided by published capacity'
    Assert-True ([Math]::Abs([double]$dashboard.checkinRate - $expectedCheckinRate) -lt 0.001) 'Backend check-in rate matches checked-in students divided by formal students'

    $categoryRow = @($dashboard.categories | Where-Object { $_.category -eq $category }) | Select-Object -First 1
    Assert-True ($null -ne $categoryRow) 'Dashboard category statistics include the fixture category'
    Assert-Equal ([long]$categoryRow.activityCount) 1 'Fixture category has one activity'
    Assert-Equal ([long]$categoryRow.capacity) 1 'Fixture category capacity comes from published activity capacity'
    Assert-Equal ([long]$categoryRow.formalRegistrationCount) 1 'Fixture category formal registration count is one'
    Assert-Equal ([long]$categoryRow.waitlistCount) 2 'Fixture category waitlist count is two'
    Assert-Equal ([long]$categoryRow.checkedInCount) 1 'Fixture category checked-in count is one'
    Assert-Equal ([double]$categoryRow.registrationRate) 100.0 'Fixture category registration rate is computed by the backend'
    Assert-Equal ([double]$categoryRow.checkinRate) 100.0 'Fixture category check-in rate is computed by the backend'

    $hotRow = @($dashboard.hotActivities | Where-Object { [long]$_.id -eq $script:activityId }) | Select-Object -First 1
    Assert-True ($null -ne $hotRow) 'Dashboard hot ranking includes the fixture activity'
    Assert-Equal ([long]$hotRow.formalRegistrationCount) 1 'Hot ranking exposes formal registration count from backend'
    Assert-Equal ([long]$hotRow.waitlistCount) 2 'Hot ranking exposes waitlist count from backend'
    Assert-Equal ([double]$hotRow.registrationRate) 100.0 'Hot ranking exposes backend registration rate'
    Assert-Equal ([long]$dashboard.hotActivities[0].id) $script:activityId 'Fixture ranks first while seeded activities have no registrations'

    $logsResponse = Invoke-Api GET '/api/admin/operation-logs?page=1&size=20' $null $adminToken
    Assert-Status $logsResponse 200 'Administrator reads paginated operation logs'
    $logTotal = [long]$logsResponse.Json.data.total
    Assert-Equal $logTotal ([long]$baselineLogs.Json.data.total + 3) 'Create, publish and check-in-open actions append exactly three audit logs'
    $fixtureLogs = @($logsResponse.Json.data.records | Where-Object { [long]$_.targetId -eq $script:activityId })
    Assert-Equal $fixtureLogs.Count 3 'Fixture audit records are present on the first log page'
    $fixtureActions = @($fixtureLogs.action | Sort-Object)
    Assert-True ($fixtureActions -contains 'ACTIVITY_CREATE') 'Operation log contains ACTIVITY_CREATE'
    Assert-True ($fixtureActions -contains 'ACTIVITY_PUBLISH') 'Operation log contains ACTIVITY_PUBLISH'
    Assert-True ($fixtureActions -contains 'CHECKIN_OPEN') 'Operation log contains CHECKIN_OPEN'

    $encodedTitle = [uri]::EscapeDataString($activityTitle)
    $filteredLogs = Invoke-Api GET "/api/admin/operation-logs?page=1&size=20&action=ACTIVITY_CREATE&keyword=$encodedTitle" $null $adminToken
    Assert-Status $filteredLogs 200 'Administrator filters operation logs by action and keyword'
    Assert-Equal ([long]$filteredLogs.Json.data.total) 1 'Action and keyword filter returns the single fixture creation log'
    Assert-Equal ([long]$filteredLogs.Json.data.records[0].targetId) $script:activityId 'Filtered log references the fixture activity'
    Assert-True ([string]$filteredLogs.Json.data.records[0].detail -like "*$activityTitle*") 'Filtered log detail contains the activity title'

    $cancelled = Invoke-Api POST "/api/admin/activities/$($script:activityId)/cancel" $null $adminToken
    Assert-Status $cancelled 200 'Administrator cancels the fixture after its formal student checked in'
    $dashboardAfterCancel = Invoke-Api GET '/api/admin/dashboard' $null $adminToken
    Assert-Status $dashboardAfterCancel 200 'Dashboard reloads after cancellation with preserved check-in history'
    Assert-Equal ([long]$dashboardAfterCancel.Json.data.formalRegistrationCount) ([long]$baselineDashboard.Json.data.formalRegistrationCount) 'Cancelled activity registrations leave the published-scope formal total'
    Assert-Equal ([long]$dashboardAfterCancel.Json.data.waitlistCount) ([long]$baselineDashboard.Json.data.waitlistCount) 'Cancelled activity waitlist leaves the published-scope waitlist total'
    Assert-Equal ([long]$dashboardAfterCancel.Json.data.checkedInCount) ([long]$baselineDashboard.Json.data.checkedInCount) 'Historical check-ins on a cancelled activity do not inflate published check-in metrics'

    Write-Host "All $($script:passed) Day 4 API checks passed."
}
catch {
    $failed = $true
    Write-Error $_
}
finally {
    try {
        if ($null -ne $script:activityId) {
            Invoke-DatabaseSql @"
DELETE FROM checkin_session WHERE activity_id = $($script:activityId);
DELETE FROM registration WHERE activity_id = $($script:activityId);
DELETE FROM operation_log WHERE target_type = 'ACTIVITY' AND target_id = $($script:activityId);
DELETE FROM activity WHERE id = $($script:activityId);
"@ | Out-Null
        }
        Invoke-DatabaseSql "DELETE FROM app_user WHERE username LIKE '$usernamePrefix%';" | Out-Null
        Write-Host 'Day 4 API test data was cleaned from MySQL.'
    }
    catch {
        $failed = $true
        Write-Warning "Day 4 test cleanup failed: $_"
    }
}

if ($failed) {
    exit 1
}
