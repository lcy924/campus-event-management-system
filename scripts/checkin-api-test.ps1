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
$usernamePrefix = "day3test_${runId}_"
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

function New-TestActivity {
    param(
        [string]$Suffix,
        [int]$Capacity,
        [string]$AdminToken
    )

    $start = (Get-Date).AddDays(2).Date.AddHours(14)
    $body = @{
        title = "Day3 签到测试-$runId-$Suffix"
        category = '测试'
        description = 'Day 3 二维码签到、有效期、身份校验与并发控制真实数据库测试活动。'
        location = '测试场地'
        startTime = $start.ToString('yyyy-MM-dd HH:mm:ss')
        endTime = $start.AddHours(2).ToString('yyyy-MM-dd HH:mm:ss')
        registrationDeadline = $start.AddDays(-1).ToString('yyyy-MM-dd HH:mm:ss')
        capacity = $Capacity
        organizer = 'Day3 自动化测试'
    }
    $created = Invoke-Api POST '/api/admin/activities' $body $AdminToken
    if ($created.Status -ne 200) {
        throw "Test activity creation failed: $($created.Raw)"
    }
    $id = [long]$created.Json.data.id
    $script:activityIds.Add($id)
    $published = Invoke-Api POST "/api/admin/activities/$id/publish" $null $AdminToken
    if ($published.Status -ne 200) {
        throw "Test activity publish failed: $($published.Raw)"
    }
    return $id
}

function Move-ToCheckinWindow([long]$ActivityId) {
    Invoke-DatabaseSql @"
UPDATE activity
SET start_time = DATE_SUB(NOW(), INTERVAL 1 MINUTE),
    end_time = DATE_ADD(NOW(), INTERVAL 1 HOUR)
WHERE id = $ActivityId;
"@ | Out-Null
}

function Open-Checkin([long]$ActivityId, [string]$AdminToken) {
    $response = Invoke-Api POST "/api/admin/activities/$ActivityId/check-in/open" $null $AdminToken
    if ($response.Status -ne 200) {
        throw "Open check-in failed: $($response.Raw)"
    }
    $content = [string]$response.Json.data.qrContent
    if ($content -notmatch '#t=([A-Za-z0-9_-]{43})$') {
        throw "QR content does not contain a 256-bit check-in token: $content"
    }
    return [pscustomobject]@{
        Response = $response
        Token = [string]$Matches[1]
    }
}

Write-Host "Running Day 3 check-in tests against $BaseUrl"

$failed = $false
try {
    $health = Invoke-Api GET '/api/health'
    Assert-Status $health 200 'Check-in test reaches backend health endpoint'
    Assert-True ($health.Json.data.databaseVersion -match '^5\.7\.37') 'Check-in test uses the real local MySQL database'

    $schemaHashLength = Get-DatabaseScalar @"
SELECT CHARACTER_MAXIMUM_LENGTH
FROM information_schema.COLUMNS
WHERE TABLE_SCHEMA = DATABASE()
  AND TABLE_NAME = 'checkin_session'
  AND COLUMN_NAME = 'token_hash';
"@
    Assert-Equal $schemaHashLength '32' 'Database stores only a 32-byte check-in credential digest'
    $plainColumnCount = Get-DatabaseScalar @"
SELECT COUNT(*)
FROM information_schema.COLUMNS
WHERE TABLE_SCHEMA = DATABASE()
  AND TABLE_NAME = 'checkin_session'
  AND COLUMN_NAME IN ('token', 'qr_content', 'qr_image');
"@
    Assert-Equal $plainColumnCount '0' 'Database has no plaintext credential or QR image column'

    $adminLogin = Invoke-Api POST '/api/auth/login' @{
        username = 'admin'
        password = 'Admin@123456'
    }
    if ($adminLogin.Status -ne 200) {
        throw "Admin login failed: $($adminLogin.Raw)"
    }
    $adminToken = $adminLogin.Json.data.token

    $valueRows = [System.Collections.Generic.List[string]]::new()
    for ($i = 1; $i -le 3; $i++) {
        $username = "$usernamePrefix$($i.ToString('00'))"
        $realName = "Day3 User $($i.ToString('00'))"
        $escapedRealName = ConvertTo-JsonString $realName
        $valueRows.Add("('$username','$studentHash','$escapedRealName','STUDENT',1)")
    }
    Invoke-DatabaseSql @"
INSERT INTO app_user (username, password_hash, real_name, role, enabled)
VALUES $($valueRows -join ',');
"@ | Out-Null

    $userRows = @(Invoke-DatabaseSql @"
SELECT id, username
FROM app_user
WHERE username LIKE '$usernamePrefix%'
ORDER BY username;
"@)
    Assert-Equal $userRows.Count 3 'Created three temporary student accounts'
    $userIds = [System.Collections.Generic.List[long]]::new()
    $tokens = [System.Collections.Generic.List[string]]::new()
    foreach ($row in $userRows) {
        $parts = ([string]$row) -split "`t", 2
        $userIds.Add([long]$parts[0])
        $login = Invoke-Api POST '/api/auth/login' @{
            username = $parts[1]
            password = 'Student@123456'
        }
        if ($login.Status -ne 200) {
            throw "Temporary user login failed: $($login.Raw)"
        }
        $tokens.Add([string]$login.Json.data.token)
    }
    Pass 'All temporary students authenticated with independent JWTs'

    # A core activity has REGISTERED, WAITLISTED, and CANCELLED students.
    $coreActivity = New-TestActivity -Suffix 'core' -Capacity 1 -AdminToken $adminToken
    Invoke-Api POST "/api/activities/$coreActivity/registrations" $null $tokens[0] | Out-Null
    Invoke-Api POST "/api/activities/$coreActivity/registrations" $null $tokens[1] | Out-Null
    Invoke-Api POST "/api/activities/$coreActivity/registrations" $null $tokens[2] | Out-Null
    Invoke-Api DELETE "/api/activities/$coreActivity/registrations/me" $null $tokens[2] | Out-Null

    $beforeStart = Invoke-Api POST "/api/admin/activities/$coreActivity/check-in/open" $null $adminToken
    Assert-Status $beforeStart 409 'Administrator cannot open check-in before the activity starts'

    Move-ToCheckinWindow $coreActivity
    $opened = Open-Checkin $coreActivity $adminToken
    $openedResponse = $opened.Response
    $coreToken = $opened.Token
    Assert-True ([string]$openedResponse.Json.data.qrContent -match '/check-in#t=[A-Za-z0-9_-]{43}$') 'QR contains a frontend URL plus an opaque 256-bit token'
    Assert-True ([string]$openedResponse.Json.data.qrContent -notmatch "activities/$coreActivity") 'QR content does not contain the activity id'
    Assert-True ([string]$openedResponse.Json.data.qrImageDataUrl -like 'data:image/png;base64,iVBOR*') 'Backend ZXing generation returns a PNG data URL'
    $hashLength = Get-DatabaseScalar "SELECT LENGTH(token_hash) FROM checkin_session WHERE id=$($openedResponse.Json.data.sessionId);"
    Assert-Equal $hashLength '32' 'Opened session persists only the SHA-256 digest'

    $anonymousCheckin = Invoke-Api POST '/api/check-ins' @{ token = $coreToken }
    Assert-Status $anonymousCheckin 401 'Anonymous user cannot check in'
    $adminCheckin = Invoke-Api POST '/api/check-ins' @{ token = $coreToken } $adminToken
    Assert-Status $adminCheckin 403 'Administrator JWT cannot use the student check-in endpoint'
    $invalidToken = Invoke-Api POST '/api/check-ins' @{ token = 'invalid' } $tokens[0]
    Assert-Status $invalidToken 400 'Malformed check-in credential is rejected'

    $waitlistedCheckin = Invoke-Api POST '/api/check-ins' @{ token = $coreToken } $tokens[1]
    Assert-Status $waitlistedCheckin 409 'WAITLISTED student cannot check in'
    $cancelledCheckin = Invoke-Api POST '/api/check-ins' @{ token = $coreToken } $tokens[2]
    Assert-Status $cancelledCheckin 409 'CANCELLED student cannot check in'

    $spoofedCheckin = Invoke-Api POST '/api/check-ins' @{
        token = $coreToken
        userId = $userIds[1]
        activityId = 999999
    } $tokens[0]
    Assert-Status $spoofedCheckin 200 'REGISTERED student check-in succeeds'
    Assert-Equal $spoofedCheckin.Json.data.activityId $coreActivity 'Server resolves activity from the token and ignores submitted activityId'
    $spoofedOwner = Get-DatabaseScalar "SELECT user_id FROM registration WHERE activity_id=$coreActivity AND status='CHECKED_IN';"
    Assert-Equal $spoofedOwner ([string]$userIds[0]) 'Server resolves student identity from JWT and ignores submitted userId'
    $checkedAtBeforeDuplicate = Get-DatabaseScalar "SELECT DATE_FORMAT(checked_in_at, '%Y-%m-%d %H:%i:%s.%f') FROM registration WHERE activity_id=$coreActivity AND user_id=$($userIds[0]);"

    Start-Sleep -Milliseconds 1100
    $duplicateCheckin = Invoke-Api POST '/api/check-ins' @{ token = $coreToken } $tokens[0]
    Assert-Status $duplicateCheckin 409 'A student cannot check in twice for the same activity'
    $checkedAtAfterDuplicate = Get-DatabaseScalar "SELECT DATE_FORMAT(checked_in_at, '%Y-%m-%d %H:%i:%s.%f') FROM registration WHERE activity_id=$coreActivity AND user_id=$($userIds[0]);"
    Assert-Equal $checkedAtAfterDuplicate $checkedAtBeforeDuplicate 'Duplicate check-in does not overwrite the original check-in timestamp'
    $checkedRows = Get-DatabaseScalar "SELECT COUNT(*) FROM registration WHERE activity_id=$coreActivity AND user_id=$($userIds[0]) AND status='CHECKED_IN';"
    Assert-Equal $checkedRows '1' 'Exactly one checked-in registration row exists'

    $summary = Invoke-Api GET "/api/admin/activities/$coreActivity/check-in" $null $adminToken
    Assert-Status $summary 200 'Administrator can read check-in state and rate'
    Assert-Equal $summary.Json.data.checkedInCount 1 'Check-in summary reports one checked-in student'
    Assert-Equal $summary.Json.data.eligibleCount 1 'Check-in rate denominator includes REGISTERED and CHECKED_IN only'
    Assert-Equal $summary.Json.data.checkinRate 100 'Check-in rate is 100 percent after the only formal student checks in'
    $checkedList = Invoke-Api GET "/api/admin/activities/$coreActivity/registrations?status=CHECKED_IN&page=1&size=20" $null $adminToken
    Assert-Status $checkedList 200 'Administrator can query the checked-in roster with the existing registration API'
    Assert-Equal $checkedList.Json.data.total 1 'Checked-in roster contains one record'
    Assert-True ($null -ne $checkedList.Json.data.records[0].checkedInAt) 'Checked-in roster includes the check-in timestamp'

    # Reissuing, closing, reopening, and rate calculation on a two-person roster.
    $sessionActivity = New-TestActivity -Suffix 'session' -Capacity 2 -AdminToken $adminToken
    Invoke-Api POST "/api/activities/$sessionActivity/registrations" $null $tokens[0] | Out-Null
    Invoke-Api POST "/api/activities/$sessionActivity/registrations" $null $tokens[1] | Out-Null
    Move-ToCheckinWindow $sessionActivity
    $firstSession = Open-Checkin $sessionActivity $adminToken
    $secondSession = Open-Checkin $sessionActivity $adminToken
    $openSessionCount = Get-DatabaseScalar "SELECT COUNT(*) FROM checkin_session WHERE activity_id=$sessionActivity AND closed_at IS NULL;"
    Assert-Equal $openSessionCount '1' 'Reissuing closes the old session and leaves one open session'
    $oldTokenCheckin = Invoke-Api POST '/api/check-ins' @{ token = $firstSession.Token } $tokens[0]
    Assert-Status $oldTokenCheckin 409 'Old QR token is invalid after administrator reissues the code'
    $newTokenCheckin = Invoke-Api POST '/api/check-ins' @{ token = $secondSession.Token } $tokens[0]
    Assert-Status $newTokenCheckin 200 'Reissued QR token works for a REGISTERED student'

    $halfRate = Invoke-Api GET "/api/admin/activities/$sessionActivity/check-in" $null $adminToken
    Assert-Equal $halfRate.Json.data.eligibleCount 2 'Rate denominator remains two after one student checks in'
    Assert-Equal $halfRate.Json.data.uncheckedCount 1 'Unchecked formal count is one'
    Assert-Equal $halfRate.Json.data.checkinRate 50 'Check-in rate is 50 percent after one of two students checks in'

    $closed = Invoke-Api POST "/api/admin/activities/$sessionActivity/check-in/close" $null $adminToken
    Assert-Status $closed 200 'Administrator can close the current check-in session'
    Assert-Equal $closed.Json.data.state 'CLOSED' 'Closing immediately changes the check-in state to CLOSED'
    $closedTokenCheckin = Invoke-Api POST '/api/check-ins' @{ token = $secondSession.Token } $tokens[1]
    Assert-Status $closedTokenCheckin 409 'Closed QR token cannot be used by another registered student'

    $reopened = Open-Checkin $sessionActivity $adminToken
    $secondStudentCheckin = Invoke-Api POST '/api/check-ins' @{ token = $reopened.Token } $tokens[1]
    Assert-Status $secondStudentCheckin 200 'Administrator can reopen check-in with a fresh token'
    $fullRate = Invoke-Api GET "/api/admin/activities/$sessionActivity/check-in" $null $adminToken
    Assert-Equal $fullRate.Json.data.checkinRate 100 'Check-in rate reaches 100 percent when both formal students check in'
    Assert-Equal $fullRate.Json.data.eligibleCount 2 'Checked-in students remain in the formal denominator'

    # Expiration is enforced from the server-side session timestamp.
    $expiryActivity = New-TestActivity -Suffix 'expiry' -Capacity 1 -AdminToken $adminToken
    Invoke-Api POST "/api/activities/$expiryActivity/registrations" $null $tokens[0] | Out-Null
    Move-ToCheckinWindow $expiryActivity
    $expiring = Open-Checkin $expiryActivity $adminToken
    Invoke-DatabaseSql "UPDATE checkin_session SET expires_at = DATE_SUB(NOW(), INTERVAL 1 SECOND) WHERE id=$($expiring.Response.Json.data.sessionId);" | Out-Null
    $expiredCheckin = Invoke-Api POST '/api/check-ins' @{ token = $expiring.Token } $tokens[0]
    Assert-Status $expiredCheckin 409 'Expired QR credential is rejected'
    $expiredState = Invoke-Api GET "/api/admin/activities/$expiryActivity/check-in" $null $adminToken
    Assert-Equal $expiredState.Json.data.state 'EXPIRED' 'Expired session is reported as EXPIRED without requiring a background job'

    # Cancelling an activity closes its active session and rejects check-in.
    $cancelActivity = New-TestActivity -Suffix 'cancel' -Capacity 1 -AdminToken $adminToken
    Invoke-Api POST "/api/activities/$cancelActivity/registrations" $null $tokens[0] | Out-Null
    Move-ToCheckinWindow $cancelActivity
    $cancelledSession = Open-Checkin $cancelActivity $adminToken
    $cancelResult = Invoke-Api POST "/api/admin/activities/$cancelActivity/cancel" $null $adminToken
    Assert-Status $cancelResult 200 'Administrator can cancel an activity with an open check-in session'
    $activeAfterCancel = Get-DatabaseScalar "SELECT COUNT(*) FROM checkin_session WHERE activity_id=$cancelActivity AND closed_at IS NULL;"
    Assert-Equal $activeAfterCancel '0' 'Activity cancellation closes active check-in sessions in the same operation'
    $cancelledActivityCheckin = Invoke-Api POST '/api/check-ins' @{ token = $cancelledSession.Token } $tokens[0]
    Assert-Status $cancelledActivityCheckin 409 'Check-in is rejected after the activity is cancelled'

    # Ten independent HTTP clients submit the same student's token at the same instant.
    $raceActivity = New-TestActivity -Suffix 'race' -Capacity 1 -AdminToken $adminToken
    Invoke-Api POST "/api/activities/$raceActivity/registrations" $null $tokens[0] | Out-Null
    Move-ToCheckinWindow $raceActivity
    $raceSession = Open-Checkin $raceActivity $adminToken
    if (-not ('ConcurrentCheckinProbe' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Text;
using System.Threading;

public static class ConcurrentCheckinProbe
{
    public static string[] Run(string url, string bearer, string json, int clients, int timeoutSeconds)
    {
        var barrier = new Barrier(clients);
        var results = new string[clients];
        var errors = new Exception[clients];
        var threads = new Thread[clients];

        for (var i = 0; i < clients; i++)
        {
            var index = i;
            threads[i] = new Thread(() =>
            {
                try
                {
                    using (var handler = new HttpClientHandler { UseProxy = false })
                    using (var client = new HttpClient(handler)
                    {
                        Timeout = TimeSpan.FromSeconds(timeoutSeconds)
                    })
                    {
                        client.DefaultRequestHeaders.Authorization =
                            new AuthenticationHeaderValue("Bearer", bearer);
                        barrier.SignalAndWait(TimeSpan.FromSeconds(timeoutSeconds));
                        using (var content = new StringContent(json, Encoding.UTF8, "application/json"))
                        using (var response = client.PostAsync(url, content).GetAwaiter().GetResult())
                        {
                            results[index] =
                                ((int)response.StatusCode) + "|" +
                                response.Content.ReadAsStringAsync().GetAwaiter().GetResult();
                        }
                    }
                }
                catch (Exception ex)
                {
                    errors[index] = ex;
                }
            });
        }

        foreach (var thread in threads) thread.Start();
        foreach (var thread in threads)
        {
            if (!thread.Join(TimeSpan.FromSeconds(timeoutSeconds + 5)))
            {
                throw new TimeoutException("Concurrent check-in thread timed out.");
            }
        }
        for (var i = 0; i < errors.Length; i++)
        {
            if (errors[i] != null)
            {
                throw new Exception("Concurrent check-in client " + i + " failed.", errors[i]);
            }
        }
        return results;
    }
}
'@
    }

    $jsonBody = @{ token = $raceSession.Token } | ConvertTo-Json -Compress
    $raceResults = [ConcurrentCheckinProbe]::Run(
        "$BaseUrl/api/check-ins",
        $tokens[0],
        $jsonBody,
        10,
        30
    )
    Assert-Equal $raceResults.Count 10 'Ten independent HTTP clients received check-in responses'
    $successCount = 0
    $conflictCount = 0
    foreach ($result in $raceResults) {
        $parts = ([string]$result) -split '\|', 2
        if ([int]$parts[0] -eq 200) { $successCount++ }
        if ([int]$parts[0] -eq 409) { $conflictCount++ }
    }
    Assert-Equal $successCount 1 'Exactly one concurrent check-in request succeeds'
    Assert-Equal $conflictCount 9 'The other nine concurrent check-in requests are rejected as conflicts'
    $raceCheckedRows = Get-DatabaseScalar "SELECT COUNT(*) FROM registration WHERE activity_id=$raceActivity AND status='CHECKED_IN' AND checked_in_at IS NOT NULL;"
    Assert-Equal $raceCheckedRows '1' 'Concurrency produces exactly one CHECKED_IN row with a timestamp'

    Write-Host "All $($script:passed) check-in API checks passed."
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
        Invoke-DatabaseSql "DELETE FROM app_user WHERE username LIKE '$usernamePrefix%';" | Out-Null
        Write-Host 'Check-in test data was cleaned from MySQL.'
    }
    catch {
        $failed = $true
        Write-Warning "Check-in test cleanup failed: $_"
    }
}

if ($failed) {
    exit 1
}
