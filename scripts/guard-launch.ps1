$ErrorActionPreference = 'Stop'
$appDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$runner = Join-Path $appDir 'safe-run.ps1'

& powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $runner verify | Out-Null
if ($LASTEXITCODE -ne 0) {
    throw 'DWSWatchdog integrity verification failed.'
}

$now = Get-Date
if ($now.DayOfWeek -in @('Saturday', 'Sunday')) {
    exit 0
}

$config = Get-Content -LiteralPath (Join-Path $appDir 'config.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$start = [TimeSpan]::Parse([string]$config.work_start)
$end = [TimeSpan]::Parse([string]$config.work_end)
if ($now.TimeOfDay -lt $start -or $now.TimeOfDay -ge $end) {
    exit 0
}

# Watch now starts from the interactive user's Startup folder so it can read
# the user's DPAPI-protected DWS credentials. A scheduled Guard must not start
# a second consumer in its isolated logon session.

$dashboardTask = Get-ScheduledTask -TaskName 'DWS-Watchdog-Dashboard' -ErrorAction SilentlyContinue
if ($dashboardTask -and $dashboardTask.State -ne 'Running') {
    Start-ScheduledTask -TaskName 'DWS-Watchdog-Dashboard'
}
