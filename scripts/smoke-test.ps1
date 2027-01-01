param(
    [string]$BaseUrl = 'http://127.0.0.1:8080'
)

$ErrorActionPreference = 'Stop'
$script:passed = 0
$runId = Get-Date -Format 'yyyyMMdd-HHmmss'
$title = "联调测试活动-$runId"
$editedTitle = "$title（已编辑）"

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
        TimeoutSec = 10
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

function Assert-Equal($Actual, $Expected, [string]$Message) {
    if ($Actual -ne $Expected) {
        throw "$Message (expected: $Expected, actual: $Actual)"
    }
    Pass $Message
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

Write-Host "Running API smoke tests against $BaseUrl"

$health = Invoke-Api GET '/api/health'
Assert-Status $health 200 'Health endpoint is available'
Assert-Equal $health.Json.code 0 'Success response uses code 0'
Assert-Equal $health.Json.data.database 'UP' 'Health check reaches the real database'
Assert-True ($health.Json.data.databaseVersion -match '^5\.7\.37') 'Connected database is local MySQL 5.7.37'

$unauthorized = Invoke-Api GET '/api/admin/activities'
Assert-Status $unauthorized 401 'Admin API rejects anonymous requests'
Assert-Equal $unauthorized.Json.code 401 'Unauthorized response has unified payload'

$badLogin = Invoke-Api POST '/api/auth/login' @{ username = 'admin'; password = 'not-the-password' }
Assert-Status $badLogin 401 'Login rejects a wrong password'
Assert-Equal $badLogin.Json.message '用户名或密码错误' 'Wrong-password message does not leak account details'

$adminLogin = Invoke-Api POST '/api/auth/login' @{ username = 'admin'; password = 'Admin@123456' }
Assert-Status $adminLogin 200 'Admin can log in'
Assert-Equal $adminLogin.Json.data.user.role 'ADMIN' 'Admin login returns ADMIN role'
$adminToken = $adminLogin.Json.data.token
Assert-Equal (($adminToken -split '\.').Count) 3 'Login returns a JWT in three segments'

$adminMe = Invoke-Api GET '/api/auth/me' $null $adminToken
Assert-Status $adminMe 200 'JWT authenticates /api/auth/me'
Assert-Equal $adminMe.Json.data.username 'admin' 'JWT principal is loaded from the database'

$studentLogin = Invoke-Api POST '/api/auth/login' @{ username = 'student'; password = 'Student@123456' }
Assert-Status $studentLogin 200 'Student can log in'
Assert-Equal $studentLogin.Json.data.user.role 'STUDENT' 'Student login returns STUDENT role'
$studentToken = $studentLogin.Json.data.token

$studentDenied = Invoke-Api GET '/api/admin/activities' $null $studentToken
Assert-Status $studentDenied 403 'Student is forbidden from admin APIs'
Assert-Equal $studentDenied.Json.code 403 'Forbidden response has unified payload'

$invalidToken = Invoke-Api GET '/api/auth/me' $null 'invalid.jwt.token'
Assert-Status $invalidToken 401 'Tampered JWT is rejected'

$hall = Invoke-Api GET '/api/activities?page=1&size=3' $null $studentToken
Assert-Status $hall 200 'Student can read the published activity hall'
Assert-Equal $hall.Json.data.size 3 'Hall pagination honors page size'
Assert-True ($hall.Json.data.total -ge 1) 'Hall pagination reports currently visible activities'
Assert-True (@($hall.Json.data.records | Where-Object { $_.status -ne 'PUBLISHED' }).Count -eq 0) 'Hall exposes published activities only'

$visibleSample = $hall.Json.data.records[0]
$keywordEncoded = [uri]::EscapeDataString([string]$visibleSample.title)
$keywordSearch = Invoke-Api GET "/api/activities?keyword=$keywordEncoded&page=1&size=12" $null $studentToken
Assert-Status $keywordSearch 200 'Hall supports keyword search'
Assert-True ($keywordSearch.Json.data.total -ge 1) 'Keyword search finds the currently visible activity'
Assert-True (@($keywordSearch.Json.data.records | Where-Object { $_.id -eq $visibleSample.id }).Count -eq 1) 'Keyword search returns the matching activity'

$categoryEncoded = [uri]::EscapeDataString([string]$visibleSample.category)
$categorySearch = Invoke-Api GET "/api/activities?category=$categoryEncoded&page=1&size=12" $null $studentToken
Assert-Status $categorySearch 200 'Hall supports category filtering'
Assert-True ($categorySearch.Json.data.total -ge 1) 'Category filter finds the sampled activity category'
Assert-True (@($categorySearch.Json.data.records | Where-Object { $_.category -ne $visibleSample.category }).Count -eq 0) 'Category filter returns one category'

$visibleDetail = Invoke-Api GET "/api/activities/$($visibleSample.id)" $null $studentToken
Assert-Status $visibleDetail 200 'Published activity detail is available'
Assert-Equal $visibleDetail.Json.data.id $visibleSample.id 'Detail reads the requested database row'

$studentCreate = Invoke-Api POST '/api/admin/activities' @{
    title = '学生不应创建'
    category = '测试'
    description = '无权限请求'
    location = '无'
    startTime = (Get-Date).AddDays(10).ToString('yyyy-MM-dd HH:mm:ss')
    endTime = (Get-Date).AddDays(10).AddHours(2).ToString('yyyy-MM-dd HH:mm:ss')
    registrationDeadline = (Get-Date).AddDays(8).ToString('yyyy-MM-dd HH:mm:ss')
    capacity = 10
    organizer = '测试'
} $studentToken
Assert-Status $studentCreate 403 'Student cannot create activities even with a valid JWT'

$start = (Get-Date).AddDays(10).Date.AddHours(14)
$validBody = @{
    title = $title
    category = '创新创业'
    description = '用于验证活动创建、编辑、发布、取消、分页、详情和权限控制的真实数据库联调活动。'
    location = '创新实践中心 301'
    startTime = $start.ToString('yyyy-MM-dd HH:mm:ss')
    endTime = $start.AddHours(2).ToString('yyyy-MM-dd HH:mm:ss')
    registrationDeadline = $start.AddDays(-2).ToString('yyyy-MM-dd HH:mm:ss')
    capacity = 60
    organizer = '项目联调测试组'
}

$badScheduleBody = $validBody.Clone()
$badScheduleBody.title = "时间错误-$runId"
$badScheduleBody.endTime = $start.AddHours(-1).ToString('yyyy-MM-dd HH:mm:ss')
$badSchedule = Invoke-Api POST '/api/admin/activities' $badScheduleBody $adminToken
Assert-Status $badSchedule 400 'Activity validation rejects an end time before start time'
Assert-Equal $badSchedule.Json.code 400 'Validation error uses unified payload'

$badDateBody = $validBody.Clone()
$badDateBody.title = "日期格式错误-$runId"
$badDateBody.startTime = '2027/01/01 10:00'
$badDate = Invoke-Api POST '/api/admin/activities' $badDateBody $adminToken
Assert-Status $badDate 400 'Malformed date is handled as a bad request'

$created = Invoke-Api POST '/api/admin/activities' $validBody $adminToken
Assert-Status $created 200 'Admin creates a draft activity in MySQL'
$activityId = [long]$created.Json.data.id
Assert-True ($activityId -gt 1006) 'Created activity receives a database-generated id'
Assert-Equal $created.Json.data.status 'DRAFT' 'New activity starts as DRAFT'

$draftHallEncoded = [uri]::EscapeDataString($title)
$draftHall = Invoke-Api GET "/api/activities?keyword=$draftHallEncoded&page=1&size=12" $null $studentToken
Assert-Equal $draftHall.Json.data.total 0 'Draft activity is hidden from the student hall'

$draftStudentDetail = Invoke-Api GET "/api/activities/$activityId" $null $studentToken
Assert-Status $draftStudentDetail 404 'Draft activity detail is hidden from students'

$adminList = Invoke-Api GET "/api/admin/activities?page=1&size=10&status=DRAFT&keyword=$draftHallEncoded" $null $adminToken
Assert-Status $adminList 200 'Admin list supports status and keyword filters'
Assert-Equal $adminList.Json.data.total 1 'Admin list finds the newly-created draft'
Assert-Equal $adminList.Json.data.records[0].id $activityId 'Admin pagination returns the database row'

$editBody = $validBody.Clone()
$editBody.title = $editedTitle
$editBody.location = '创新创业学院路演厅'
$editBody.capacity = 72
$edited = Invoke-Api PUT "/api/admin/activities/$activityId" $editBody $adminToken
Assert-Status $edited 200 'Admin edits a draft activity'
Assert-Equal $edited.Json.data.location '创新创业学院路演厅' 'Edited fields are persisted'
Assert-Equal $edited.Json.data.capacity 72 'Edited numeric field is persisted'

$published = Invoke-Api POST "/api/admin/activities/$activityId/publish" $null $adminToken
Assert-Status $published 200 'Admin publishes a draft activity'
Assert-Equal $published.Json.data.status 'PUBLISHED' 'Publish transition updates status'
Assert-True ($null -ne $published.Json.data.publishedAt) 'Publish transition records timestamp'

$editedEncoded = [uri]::EscapeDataString($editedTitle)
$publishedHall = Invoke-Api GET "/api/activities?keyword=$editedEncoded&page=1&size=12" $null $studentToken
Assert-Equal $publishedHall.Json.data.total 1 'Published activity appears in the student hall'
Assert-Equal $publishedHall.Json.data.records[0].id $activityId 'Hall search returns the published database row'

$publishedDetail = Invoke-Api GET "/api/activities/$activityId" $null $studentToken
Assert-Status $publishedDetail 200 'Student can view published activity detail'
Assert-Equal $publishedDetail.Json.data.capacity 72 'Detail reflects edited database value'

$editPublished = Invoke-Api PUT "/api/admin/activities/$activityId" $editBody $adminToken
Assert-Status $editPublished 409 'Published activity cannot be edited'

$publishAgain = Invoke-Api POST "/api/admin/activities/$activityId/publish" $null $adminToken
Assert-Status $publishAgain 409 'Publish transition rejects an invalid source state'

$cancelled = Invoke-Api POST "/api/admin/activities/$activityId/cancel" $null $adminToken
Assert-Status $cancelled 200 'Admin cancels a published activity'
Assert-Equal $cancelled.Json.data.status 'CANCELLED' 'Cancel transition updates status'
Assert-True ($null -ne $cancelled.Json.data.cancelledAt) 'Cancel transition records timestamp'

$cancelledDetail = Invoke-Api GET "/api/activities/$activityId" $null $studentToken
Assert-Status $cancelledDetail 404 'Cancelled activity disappears from student detail'

$cancelledHall = Invoke-Api GET "/api/activities?keyword=$editedEncoded&page=1&size=12" $null $studentToken
Assert-Equal $cancelledHall.Json.data.total 0 'Cancelled activity disappears from student hall'

$cancelledAdminList = Invoke-Api GET "/api/admin/activities?page=1&size=10&status=CANCELLED&keyword=$editedEncoded" $null $adminToken
Assert-Status $cancelledAdminList 200 'Admin list can query cancelled activities'
Assert-Equal $cancelledAdminList.Json.data.total 1 'Cancelled activity remains visible to admin'

$cancelAgain = Invoke-Api POST "/api/admin/activities/$activityId/cancel" $null $adminToken
Assert-Status $cancelAgain 409 'Cancel transition rejects an invalid source state'

$badStatusFilter = Invoke-Api GET '/api/admin/activities?status=UNKNOWN' $null $adminToken
Assert-Status $badStatusFilter 400 'Admin list rejects an unsupported status filter'

$badPageSize = Invoke-Api GET '/api/activities?page=1&size=100' $null $studentToken
Assert-Status $badPageSize 400 'Hall rejects an oversized page size'

Write-Host ""
Write-Host "All $($script:passed) API checks passed. Test activity id: $activityId"
