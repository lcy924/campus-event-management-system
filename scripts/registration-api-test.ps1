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
$runDigits = Get-Date -Format 'yyyyMMddHHmmssfff'
$usernamePrefix = "day2test_${runId}_"
$studentHash = '$2a$10$ah9a3u29UOceTnH0PGS0juc6XSWHM5cs7iHdt8sOL2vjuj.r302NS'
$script:passed = 0
$script:activityIds = [System.Collections.Generic.List[long]]::new()
$script:triggerName = "trg_day2_fail_$runDigits"
$script:triggerCreated = $false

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

function New-TestActivity {
    param(
        [string]$Suffix,
        [int]$Capacity,
        [string]$AdminToken
    )

    $start = (Get-Date).AddDays(3).Date.AddHours(14)
    $body = @{
        title = "Day2 报名测试-$runId-$Suffix"
        category = '测试'
        description = 'Day 2 报名、候补、递补与并发控制真实数据库测试活动。'
        location = '测试场地'
        startTime = $start.ToString('yyyy-MM-dd HH:mm:ss')
        endTime = $start.AddHours(2).ToString('yyyy-MM-dd HH:mm:ss')
        registrationDeadline = $start.AddDays(-1).ToString('yyyy-MM-dd HH:mm:ss')
        capacity = $Capacity
        organizer = 'Day2 自动化测试'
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

function Invoke-Register([long]$ActivityId, [string]$Token) {
    return Invoke-Api POST "/api/activities/$ActivityId/registrations" $null $Token
}

function Invoke-CancelRegistration([long]$ActivityId, [string]$Token) {
    return Invoke-Api DELETE "/api/activities/$ActivityId/registrations/me" $null $Token
}

function Get-Summary([long]$ActivityId, [string]$Token) {
    return Invoke-Api GET "/api/activities/$ActivityId/registrations/me" $null $Token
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

Write-Host "Running Day 2 registration tests against $BaseUrl"

$failed = $false
try {
    $health = Invoke-Api GET '/api/health'
    Assert-Status $health 200 'Registration test reaches backend health endpoint'
    Assert-True ($health.Json.data.databaseVersion -match '^5\.7\.37') 'Registration test uses the real local MySQL database'

    $adminLogin = Invoke-Api POST '/api/auth/login' @{
        username = 'admin'
        password = 'Admin@123456'
    }
    if ($adminLogin.Status -ne 200) {
        throw "Admin login failed: $($adminLogin.Raw)"
    }
    $adminToken = $adminLogin.Json.data.token

    $valueRows = [System.Collections.Generic.List[string]]::new()
    for ($i = 1; $i -le 12; $i++) {
        $username = "$usernamePrefix$($i.ToString('00'))"
        $realName = "Day2 User $($i.ToString('00'))"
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
    Assert-Equal $userRows.Count 12 'Created 12 temporary student accounts in MySQL'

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
            throw "Temporary user login failed for $($parts[1]): $($login.Raw)"
        }
        $tokens.Add([string]$login.Json.data.token)
    }
    Pass 'All temporary students authenticated with independent JWT tokens'

    # Normal registration and duplicate registration.
    $normalActivity = New-TestActivity -Suffix 'normal' -Capacity 2 -AdminToken $adminToken
    $normal = Invoke-Register $normalActivity $tokens[0]
    Assert-Status $normal 200 'Normal student registration succeeds'
    Assert-Equal $normal.Json.data.myStatus 'REGISTERED' 'Registration with available capacity becomes REGISTERED'
    Assert-Equal $normal.Json.data.registeredCount 1 'Registered count reflects the committed database row'
    Assert-Equal $normal.Json.data.remainingCapacity 1 'Remaining capacity is computed from REGISTERED rows'
    $normalRegistrationId = [long]$normal.Json.data.registrationId

    $duplicate = Invoke-Register $normalActivity $tokens[0]
    Assert-Status $duplicate 409 'Duplicate active registration is rejected'
    $normalRows = Get-DatabaseScalar "SELECT COUNT(*) FROM registration WHERE activity_id=$normalActivity AND user_id=$($userIds[0]);"
    Assert-Equal $normalRows '1' 'Duplicate registration leaves exactly one database row'

    # Full capacity, waitlist ordering, and strict microsecond queue timestamps.
    $queueActivity = New-TestActivity -Suffix 'queue' -Capacity 1 -AdminToken $adminToken
    $registeredA = Invoke-Register $queueActivity $tokens[0]
    Assert-Equal $registeredA.Json.data.myStatus 'REGISTERED' 'First student takes the only formal place'
    $registrationIdA = [long]$registeredA.Json.data.registrationId

    $waitB = Invoke-Register $queueActivity $tokens[1]
    Assert-Status $waitB 200 'Full activity accepts a student into the waitlist'
    Assert-Equal $waitB.Json.data.myStatus 'WAITLISTED' 'Student is WAITLISTED when capacity is full'

    Invoke-DatabaseSql @"
UPDATE registration
SET queue_at = DATE_ADD(NOW(6), INTERVAL 1 SECOND)
WHERE activity_id=$queueActivity AND user_id=$($userIds[1]);
"@ | Out-Null
    $futureTailMicros = Get-DatabaseScalar @"
SELECT DATE_FORMAT(queue_at, '%Y-%m-%d %H:%i:%s.%f')
FROM registration
WHERE activity_id=$queueActivity AND user_id=$($userIds[1]);
"@

    $waitC = Invoke-Register $queueActivity $tokens[2]
    Assert-Equal $waitC.Json.data.myStatus 'WAITLISTED' 'Next full-capacity student joins the waitlist'
    $queueGap = Get-DatabaseScalar @"
SELECT TIMESTAMPDIFF(
    MICROSECOND,
    b.queue_at,
    c.queue_at
)
FROM registration b
JOIN registration c ON c.activity_id=b.activity_id
WHERE b.activity_id=$queueActivity
  AND b.user_id=$($userIds[1])
  AND c.user_id=$($userIds[2]);
"@
    Assert-Equal $queueGap '1' 'Database NOW(6) and tail plus 1 microsecond produce a strict queue step'
    $secondTailMicros = Get-DatabaseScalar @"
SELECT DATE_FORMAT(queue_at, '%Y-%m-%d %H:%i:%s.%f')
FROM registration
WHERE activity_id=$queueActivity AND user_id=$($userIds[2]);
"@
    Assert-True ($secondTailMicros -gt $futureTailMicros) 'Queue timestamp increases beyond a future existing tail'

    # Cancelling a formal registration promotes exactly the first waitlisted student.
    $cancelA = Invoke-CancelRegistration $queueActivity $tokens[0]
    Assert-Status $cancelA 200 'Formal student can cancel before activity start'
    Assert-Equal $cancelA.Json.data.myStatus 'CANCELLED' 'Cancelled formal registration changes to CANCELLED'
    $statusB = Get-Summary $queueActivity $tokens[1]
    $statusC = Get-Summary $queueActivity $tokens[2]
    Assert-Equal $statusB.Json.data.myStatus 'REGISTERED' 'First waitlisted student is promoted automatically'
    Assert-Equal $statusC.Json.data.myStatus 'WAITLISTED' 'Only one waitlisted student is promoted per cancellation'

    $duplicateCancel = Invoke-CancelRegistration $queueActivity $tokens[0]
    Assert-Status $duplicateCancel 409 'Duplicate cancellation is rejected'

    # Cancelling a waitlisted registration must not promote anyone.
    $waitD = Invoke-Register $queueActivity $tokens[3]
    $waitE = Invoke-Register $queueActivity $tokens[4]
    Assert-Equal $waitD.Json.data.myStatus 'WAITLISTED' 'Fourth student joins the waitlist in order'
    Assert-Equal $waitE.Json.data.myStatus 'WAITLISTED' 'Fifth student joins the waitlist in order'
    $cancelD = Invoke-CancelRegistration $queueActivity $tokens[3]
    Assert-Equal $cancelD.Json.data.myStatus 'CANCELLED' 'Waitlisted student can cancel'
    $registeredAfterWaitCancel = Get-DatabaseScalar "SELECT COUNT(*) FROM registration WHERE activity_id=$queueActivity AND status='REGISTERED';"
    Assert-Equal $registeredAfterWaitCancel '1' 'Cancelling a waitlisted student does not change formal capacity'
    $waitlistAfterWaitCancel = Get-DatabaseScalar "SELECT COUNT(*) FROM registration WHERE activity_id=$queueActivity AND status='WAITLISTED';"
    Assert-Equal $waitlistAfterWaitCancel '2' 'Cancelling a waitlisted student does not promote another waitlisted student'

    # Re-registration reuses the cancelled row and joins the tail with a fresh queue timestamp.
    $reRegisterA = Invoke-Register $queueActivity $tokens[0]
    Assert-Status $reRegisterA 200 'Cancelled student can register again while registration is open'
    Assert-Equal $reRegisterA.Json.data.myStatus 'WAITLISTED' 'Re-registration goes to the waitlist when capacity is full'
    Assert-Equal $reRegisterA.Json.data.registrationId $registrationIdA 'Re-registration reuses the existing registration row id'
    $reRegisterGap = Get-DatabaseScalar @"
SELECT TIMESTAMPDIFF(MICROSECOND, e.queue_at, a.queue_at)
FROM registration e
JOIN registration a ON a.activity_id=e.activity_id
WHERE e.activity_id=$queueActivity
  AND e.user_id=$($userIds[4])
  AND a.user_id=$($userIds[0]);
"@
    Assert-True ([long]$reRegisterGap -ge 1) 'Re-registered student receives a strictly later queue timestamp than the old tail'

    # Consecutive promotions follow queue_at ASC, id ASC across multiple cancellations.
    $cancelB = Invoke-CancelRegistration $queueActivity $tokens[1]
    Assert-Equal $cancelB.Json.data.myStatus 'CANCELLED' 'First promoted student later cancels their formal registration'
    Assert-Equal (Get-Summary $queueActivity $tokens[2]).Json.data.myStatus 'REGISTERED' 'Queue head replaces the first promoted student'
    $cancelC = Invoke-CancelRegistration $queueActivity $tokens[2]
    Assert-Equal $cancelC.Json.data.myStatus 'CANCELLED' 'Second promoted student cancels their formal registration'
    Assert-Equal (Get-Summary $queueActivity $tokens[4]).Json.data.myStatus 'REGISTERED' 'Next original waitlisted student is promoted in order'
    $cancelE = Invoke-CancelRegistration $queueActivity $tokens[4]
    Assert-Equal $cancelE.Json.data.myStatus 'CANCELLED' 'Third promoted student cancels their formal registration'
    Assert-Equal (Get-Summary $queueActivity $tokens[0]).Json.data.myStatus 'REGISTERED' 'Re-registered student at the queue tail is promoted last'

    # Registration deadline is enforced by the backend.
    $deadlineActivity = New-TestActivity -Suffix 'deadline' -Capacity 1 -AdminToken $adminToken
    Invoke-DatabaseSql @"
UPDATE activity
SET registration_deadline = DATE_SUB(NOW(), INTERVAL 1 SECOND)
WHERE id=$deadlineActivity;
"@ | Out-Null
    $lateRegistration = Invoke-Register $deadlineActivity $tokens[0]
    Assert-Status $lateRegistration 409 'Registration after the deadline is rejected'

    # Admin cancellation cascades to active registrations and waitlisted rows.
    $cancelActivity = New-TestActivity -Suffix 'admin-cancel' -Capacity 1 -AdminToken $adminToken
    Invoke-Register $cancelActivity $tokens[0] | Out-Null
    Invoke-Register $cancelActivity $tokens[1] | Out-Null
    $adminCancel = Invoke-Api POST "/api/admin/activities/$cancelActivity/cancel" $null $adminToken
    Assert-Status $adminCancel 200 'Admin cancels a published activity with active registrations'
    $activeAfterAdminCancel = Get-DatabaseScalar @"
SELECT COUNT(*)
FROM registration
WHERE activity_id=$cancelActivity
  AND status IN ('REGISTERED','WAITLISTED');
"@
    Assert-Equal $activeAfterAdminCancel '0' 'Admin activity cancellation closes all formal and waitlisted records'
    $closedActivityRegistration = Invoke-Register $cancelActivity $tokens[2]
    Assert-Status $closedActivityRegistration 409 'Registration into a cancelled activity is rejected'

    # Student "my registrations" paging and status filtering.
    $myRegistrations = Invoke-Api GET '/api/registrations/me?page=1&size=20&status=REGISTERED' $null $tokens[0]
    Assert-Status $myRegistrations 200 'Student can query their own registrations'
    $myNormal = @($myRegistrations.Json.data.records | Where-Object { $_.activity.id -eq $normalActivity })
    Assert-Equal $myNormal.Count 1 'My registrations only returns records belonging to the authenticated student'
    Assert-Equal $myNormal[0].status 'REGISTERED' 'My registrations status filter returns REGISTERED records'
    Assert-Equal $myNormal[0].activity.id $normalActivity 'My registrations includes the related activity details'

    # Cancellation must stop once the activity has started, even after the registration deadline.
    $startedActivity = New-TestActivity -Suffix 'started' -Capacity 1 -AdminToken $adminToken
    Invoke-Register $startedActivity $tokens[0] | Out-Null
    Invoke-DatabaseSql @"
UPDATE activity
SET start_time = DATE_SUB(NOW(), INTERVAL 1 SECOND),
    end_time = DATE_ADD(NOW(), INTERVAL 1 HOUR)
WHERE id=$startedActivity;
"@ | Out-Null
    $startedCancel = Invoke-CancelRegistration $startedActivity $tokens[0]
    Assert-Status $startedCancel 409 'Student cannot cancel after the activity has started'

    # Role and cross-student data isolation.
    $adminListAsStudent = Invoke-Api GET "/api/admin/activities/$normalActivity/registrations?page=1&size=20" $null $tokens[0]
    Assert-Status $adminListAsStudent 403 'Student cannot query the administrative registration list'
    $studentEndpointAsAdmin = Invoke-Register $normalActivity $adminToken
    Assert-Status $studentEndpointAsAdmin 403 'Administrator cannot create a student registration'

    # 10 independent HTTP clients and database connections compete for one place.
    $raceActivity = New-TestActivity -Suffix 'race' -Capacity 1 -AdminToken $adminToken
    if (-not ('ConcurrentRegistrationProbe' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Text;
using System.Threading;

public static class ConcurrentRegistrationProbe
{
    public static string[] Run(string url, string[] tokens, int timeoutSeconds)
    {
        var barrier = new Barrier(tokens.Length);
        var results = new string[tokens.Length];
        var errors = new Exception[tokens.Length];
        var threads = new Thread[tokens.Length];

        for (var i = 0; i < tokens.Length; i++)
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
                            new AuthenticationHeaderValue("Bearer", tokens[index]);
                        barrier.SignalAndWait(TimeSpan.FromSeconds(timeoutSeconds));
                        using (var content = new StringContent("", Encoding.UTF8, "application/json"))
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
                throw new TimeoutException("Concurrent registration thread timed out.");
            }
        }
        for (var i = 0; i < errors.Length; i++)
        {
            if (errors[i] != null)
            {
                throw new Exception("Concurrent registration client " + i + " failed.", errors[i]);
            }
        }
        return results;
    }
}
'@
    }

    $raceTokens = [string[]]@($tokens[0], $tokens[1], $tokens[2], $tokens[3], $tokens[4], $tokens[5], $tokens[6], $tokens[7], $tokens[8], $tokens[9])
    $raceResults = [ConcurrentRegistrationProbe]::Run(
        "$BaseUrl/api/activities/$raceActivity/registrations",
        $raceTokens,
        30
    )
    Assert-Equal $raceResults.Count 10 'Ten independent HTTP clients received responses'

    $raceStatuses = [System.Collections.Generic.List[string]]::new()
    foreach ($result in $raceResults) {
        $parts = ([string]$result) -split '\|', 2
        Assert-Equal ([int]$parts[0]) 200 'Concurrent registration request completed without transport or server failure'
        $payload = $parts[1] | ConvertFrom-Json
        $raceStatuses.Add([string]$payload.data.myStatus)
    }
    Assert-Equal @($raceStatuses | Where-Object { $_ -eq 'REGISTERED' }).Count 1 'Exactly one of ten concurrent users gets the last place'
    Assert-Equal @($raceStatuses | Where-Object { $_ -eq 'WAITLISTED' }).Count 9 'The other nine concurrent users enter the waitlist'

    $raceRegistered = Get-DatabaseScalar "SELECT COUNT(*) FROM registration WHERE activity_id=$raceActivity AND status='REGISTERED';"
    $raceWaitlisted = Get-DatabaseScalar "SELECT COUNT(*) FROM registration WHERE activity_id=$raceActivity AND status='WAITLISTED';"
    Assert-Equal $raceRegistered '1' 'Database contains exactly one formal registration after the last-place race'
    Assert-Equal $raceWaitlisted '9' 'Database contains nine waitlisted registrations after the last-place race'
    $distinctQueueTimes = Get-DatabaseScalar @"
SELECT COUNT(DISTINCT queue_at)
FROM registration
WHERE activity_id=$raceActivity AND status='WAITLISTED';
"@
    Assert-Equal $distinctQueueTimes '9' 'All nine concurrent waitlist queue timestamps are distinct and strictly ordered'

    # Administrative list paging, status filters, user details, and timestamps.
    $adminWaitlist = Invoke-Api GET "/api/admin/activities/$raceActivity/registrations?page=1&size=5&status=WAITLISTED" $null $adminToken
    Assert-Status $adminWaitlist 200 'Administrator can query the activity waitlist'
    Assert-Equal $adminWaitlist.Json.data.total 9 'Administrator waitlist filter reports all nine waitlisted students'
    Assert-Equal $adminWaitlist.Json.data.size 5 'Administrator registration list honors page size'
    Assert-Equal @($adminWaitlist.Json.data.records).Count 5 'Administrator registration list returns one page of records'
    Assert-True (@($adminWaitlist.Json.data.records | Where-Object { $_.status -ne 'WAITLISTED' }).Count -eq 0) 'Administrator status filter returns only WAITLISTED rows'
    Assert-True ([string]$adminWaitlist.Json.data.records[0].username -like "$usernamePrefix*") 'Administrator list includes the student username'
    Assert-True (-not [string]::IsNullOrWhiteSpace([string]$adminWaitlist.Json.data.records[0].realName)) 'Administrator list includes the student real name'
    Assert-True ($null -ne $adminWaitlist.Json.data.records[0].queueAt) 'Administrator waitlist rows include queue time'

    $adminRegistered = Invoke-Api GET "/api/admin/activities/$raceActivity/registrations?page=1&size=20&status=REGISTERED" $null $adminToken
    Assert-Status $adminRegistered 200 'Administrator can query formal registrations'
    Assert-Equal $adminRegistered.Json.data.total 1 'Administrator formal filter reports only the last-place winner'
    Assert-True ($null -ne $adminRegistered.Json.data.records[0].registeredAt) 'Administrator formal registration row includes registration time'

    # Force the promotion step to fail and verify the cancellation is rolled back with it.
    $rollbackActivity = New-TestActivity -Suffix 'rollback' -Capacity 1 -AdminToken $adminToken
    Invoke-Register $rollbackActivity $tokens[0] | Out-Null
    Invoke-Register $rollbackActivity $tokens[1] | Out-Null
    $triggerSql = @'
DELIMITER $$
CREATE TRIGGER __TRIGGER_NAME__
BEFORE UPDATE ON registration
FOR EACH ROW
BEGIN
  IF OLD.activity_id = __ACTIVITY_ID__
     AND OLD.status = 'WAITLISTED'
     AND NEW.status = 'REGISTERED' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'forced promotion failure';
  END IF;
END$$
DELIMITER ;
'@.Replace('__TRIGGER_NAME__', $script:triggerName).Replace(
        '__ACTIVITY_ID__',
        [string]$rollbackActivity
    )
    Invoke-DatabaseSql $triggerSql | Out-Null
    $script:triggerCreated = $true
    $failedCancel = Invoke-CancelRegistration $rollbackActivity $tokens[0]
    Assert-Status $failedCancel 500 'Forced promotion failure makes the cancellation request fail'
    $rollbackA = Get-DatabaseScalar "SELECT status FROM registration WHERE activity_id=$rollbackActivity AND user_id=$($userIds[0]);"
    $rollbackB = Get-DatabaseScalar "SELECT status FROM registration WHERE activity_id=$rollbackActivity AND user_id=$($userIds[1]);"
    Assert-Equal $rollbackA 'REGISTERED' 'Failed transaction rolls back the formal student cancellation'
    Assert-Equal $rollbackB 'WAITLISTED' 'Failed transaction rolls back the partial promotion update'

    Invoke-DatabaseSql "DROP TRIGGER IF EXISTS $script:triggerName;" | Out-Null
    $script:triggerCreated = $false

    Write-Host "All $($script:passed) registration API checks passed."
}
catch {
    $failed = $true
    Write-Error $_
}
finally {
    if ($script:triggerCreated) {
        try {
            Invoke-DatabaseSql "DROP TRIGGER IF EXISTS $script:triggerName;" | Out-Null
        }
        catch {
            Write-Warning "Failed to remove test trigger $($script:triggerName): $_"
        }
    }
    try {
        if ($script:activityIds.Count -gt 0) {
            $ids = ($script:activityIds | ForEach-Object { [string]$_ }) -join ','
            Invoke-DatabaseSql @"
DELETE FROM registration WHERE activity_id IN ($ids);
DELETE FROM operation_log WHERE target_type='ACTIVITY' AND target_id IN ($ids);
DELETE FROM activity WHERE id IN ($ids);
"@ | Out-Null
        }
        Invoke-DatabaseSql "DELETE FROM app_user WHERE username LIKE '$usernamePrefix%';" | Out-Null
        Write-Host 'Registration test data was cleaned from MySQL.'
    }
    catch {
        $failed = $true
        Write-Warning "Registration test cleanup failed: $_"
    }
}

if ($failed) {
    exit 1
}
