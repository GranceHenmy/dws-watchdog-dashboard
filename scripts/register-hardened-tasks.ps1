$ErrorActionPreference = 'Stop'
$appDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$runner = Join-Path $appDir 'safe-run.ps1'
$guardRunner = Join-Path $appDir 'guard-launch.ps1'
$hiddenLauncher = Join-Path $appDir 'hidden-launch.vbs'
$wscript = "$env:SystemRoot\System32\wscript.exe"
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -ExecutionTimeLimit ([TimeSpan]::Zero)
$summarySettings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([TimeSpan]::FromMinutes(15))

function New-WatchdogAction([string]$Command) {
    $arguments = "//B //NoLogo `"$hiddenLauncher`" $Command"
    New-ScheduledTaskAction -Execute $wscript -Argument $arguments -WorkingDirectory $appDir
}

$startTrigger = New-ScheduledTaskTrigger -Weekly -DaysOfWeek Monday,Tuesday,Wednesday,Thursday,Friday -At '08:00'
Register-ScheduledTask -TaskName 'DWS-Watchdog-Start' -Action (New-WatchdogAction 'watch') -Trigger $startTrigger -Settings $settings -Force -ErrorAction Stop | Out-Null
Disable-ScheduledTask -TaskName 'DWS-Watchdog-Start' -ErrorAction Stop | Out-Null

$summaryTrigger = New-ScheduledTaskTrigger -Weekly -DaysOfWeek Monday,Tuesday,Wednesday,Thursday,Friday -At '20:00'
Register-ScheduledTask -TaskName 'DWS-Watchdog-Summary' -Action (New-WatchdogAction 'summary') -Trigger $summaryTrigger -Settings $summarySettings -Force -ErrorAction Stop | Out-Null

$guardTrigger = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(2) -RepetitionInterval (New-TimeSpan -Minutes 10) -RepetitionDuration (New-TimeSpan -Days 365)
$guardArguments = "//B //NoLogo `"$hiddenLauncher`" guard"
$guardAction = New-ScheduledTaskAction -Execute $wscript -Argument $guardArguments -WorkingDirectory $appDir
$guardTask = New-ScheduledTask -Action $guardAction -Trigger $guardTrigger -Settings $settings
Register-ScheduledTask -TaskName 'DWS-Watchdog-Guard' -InputObject $guardTask -Force -ErrorAction Stop | Out-Null

$dashboardTrigger = New-ScheduledTaskTrigger -Daily -At '00:05'
Register-ScheduledTask -TaskName 'DWS-Watchdog-Dashboard' -Action (New-WatchdogAction 'dashboard') -Trigger $dashboardTrigger -Settings $settings -Force -ErrorAction Stop | Out-Null

Write-Output 'Hardened DWSWatchdog tasks registered. Watch startup remains assigned to the interactive user Startup folder.'
