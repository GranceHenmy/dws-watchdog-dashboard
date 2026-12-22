param(
    [string]$InstallDir = $PSScriptRoot,
    [ValidateRange(1, 30)]
    [int]$Days = 7
)

[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
$ErrorActionPreference = 'Stop'
$InstallDir = [IO.Path]::GetFullPath($InstallDir)
$configPath = Join-Path $InstallDir 'config.json'
$manifestPath = Join-Path $InstallDir 'security-manifest.json'
$watchdogPath = Join-Path $InstallDir 'DWSWatchdog.exe'
$dwsPath = Join-Path $InstallDir 'bin\dws.exe'

if (-not (Test-Path -LiteralPath $configPath) -or -not (Test-Path -LiteralPath $manifestPath)) {
    throw 'Protected DWSWatchdog installation not found.'
}

$config = Get-Content -LiteralPath $configPath -Raw -Encoding UTF8 | ConvertFrom-Json
$manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
$integrity = ((Get-FileHash -LiteralPath $watchdogPath -Algorithm SHA256).Hash -eq $manifest.watchdog_sha256) -and
             ((Get-FileHash -LiteralPath $dwsPath -Algorithm SHA256).Hash -eq $manifest.dws_sha256)

if (-not $integrity) { throw 'Integrity check failed' }
$authenticated = $false
try {
    $auth = & $dwsPath auth status --format json 2>$null | ConvertFrom-Json
    $authenticated = [bool]$auth.authenticated -and [bool]$auth.token_valid
} catch { }

$pidPath = Join-Path ([string]$config.log_dir) 'watchdog.pid'
$watchRunning = $false
if (Test-Path -LiteralPath $pidPath) {
    $watchPid = 0
    if ([int]::TryParse((Get-Content -LiteralPath $pidPath -Raw).Trim(), [ref]$watchPid)) {
        $watchRunning = $null -ne (Get-Process -Id $watchPid -ErrorAction SilentlyContinue)
    }
}

$busConnected = $false
$consumers = 0
if ($authenticated) {
    try {
        $events = & $dwsPath event status --format json 2>$null | ConvertFrom-Json
        $busConnected = $events.bus.live.source_state.state -eq 'connected'
        if ($events.bus.live.consumers) { $consumers = @($events.bus.live.consumers).Count }
    } catch { }
}

$taskNames = @('DWS-Watchdog-Start', 'DWS-Watchdog-Summary', 'DWS-Watchdog-Guard', 'DWS-Watchdog-Dashboard')
$installedTasks = @(Get-ScheduledTask -TaskName 'DWS-Watchdog-*' -ErrorAction SilentlyContinue)
$startupShortcut = Join-Path ([Environment]::GetFolderPath('Startup')) 'DWS Watchdog Login.lnk'
$loginStartupConfigured = Test-Path -LiteralPath $startupShortcut -PathType Leaf
$tasks = foreach ($taskName in $taskNames) {
    $task = $installedTasks | Where-Object TaskName -eq $taskName | Select-Object -First 1
    $state = if ($taskName -eq 'DWS-Watchdog-Start' -and $loginStartupConfigured) {
        if ($watchRunning) { 'Running' } else { 'LoginReady' }
    }
    elseif ($task) {
        [string]$task.State
    }
    else {
        'Missing'
    }
    [ordered]@{
        name = $taskName -replace '^DWS-Watchdog-', ''
        state = $state
    }
}

$trend = @()
$today = (Get-Date).Date
for ($offset = $Days - 1; $offset -ge 0; $offset--) {
    $date = $today.AddDays(-$offset)
    $path = Join-Path ([string]$config.log_dir) ($date.ToString('yyyy-MM-dd') + '.jsonl')
    $total = 0; $private = 0; $group = 0; $mentions = 0; $actionable = 0
    if (Test-Path -LiteralPath $path) {
        foreach ($line in Get-Content -LiteralPath $path -Encoding UTF8) {
            if ([string]::IsNullOrWhiteSpace($line)) { continue }
            try {
                $event = $line | ConvertFrom-Json
                $total++
                if ([string]$event.kind -eq '私聊') { $private++ }
                elseif ([string]$event.kind -eq '群消息') { $group++ }
                else { $mentions++ }
                if ($event.alert -eq $true) { $actionable++ }
            } catch { }
        }
    }
    $trend += [ordered]@{ date=$date.ToString('MM-dd'); total=$total; private=$private; group=$group; mentions=$mentions; actionable=$actionable }
}

$todoCount = 0
$todoPath = Join-Path ([string]$config.log_dir) ('todo-state-' + $today.ToString('yyyy-MM-dd') + '.json')
if (Test-Path -LiteralPath $todoPath) {
    try { $todoCount = @((Get-Content -LiteralPath $todoPath -Raw -Encoding UTF8 | ConvertFrom-Json).PSObject.Properties).Count } catch { }
}

$todayStats = $trend[-1]
$sevenDayEvents = ($trend | ForEach-Object { [int]$_['total'] } | Measure-Object -Sum).Sum
$sevenDayActionable = ($trend | ForEach-Object { [int]$_['actionable'] } | Measure-Object -Sum).Sum
$healthyTaskCount = @($tasks | Where-Object { $_.state -in @('Ready', 'Running', 'LoginReady') }).Count
[ordered]@{
    generated_at = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
    service = [ordered]@{
        integrity = $integrity
        authenticated = $authenticated
        watch_running = $watchRunning
        bus_connected = $busConnected
        consumers = $consumers
        work_hours = "$( $config.work_start )-$( $config.work_end )"
    }
    tasks = $tasks
    today = [ordered]@{
        total = $todayStats.total
        private = $todayStats.private
        group = $todayStats.group
        mentions = $todayStats.mentions
        actionable = $todayStats.actionable
        todos = $todoCount
    }
    monitoring = [ordered]@{
        checked_today = $todayStats.total
        checked_seven_days = [int]$sevenDayEvents
        actionable_seven_days = [int]$sevenDayActionable
        healthy_tasks = $healthyTaskCount
        total_tasks = @($tasks).Count
    }
    trend = $trend
} | ConvertTo-Json -Depth 6 -Compress

