$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms

try {
    $picker = New-Object System.Windows.Forms.OpenFileDialog
    $picker.Title = '请选择您自己的 DWSWatchdog.exe'
    $picker.Filter = 'DWSWatchdog 程序 (DWSWatchdog.exe)|DWSWatchdog.exe|EXE 程序 (*.exe)|*.exe'
    $picker.CheckFileExists = $true
    if ($picker.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) {
        throw '安装已取消：未选择 DWSWatchdog.exe。'
    }

    $payloadDir = Split-Path -Parent $MyInvocation.MyCommand.Path
    $installDir = Join-Path $env:LOCALAPPDATA 'DWSWatchdog'
    if (Test-Path -LiteralPath (Join-Path $installDir 'DWSWatchdog.exe')) {
        throw "已存在安装：$installDir。为保护现有配置，本安装包不会覆盖它。"
    }

    & (Join-Path $payloadDir 'install-watchdog.ps1') -SourceExe $picker.FileName -InstallDir $installDir

    foreach ($name in @(
        'safe-run.ps1','guard-launch.ps1','register-hardened-tasks.ps1',
        'get-watchdog-dashboard.ps1','dashboard-server.ps1','open-watchdog-dashboard.ps1',
        'hidden-launch.vbs','watch-launch.ps1','DWSWatchdogDashboard.exe',
        'Microsoft.Web.WebView2.Core.dll','Microsoft.Web.WebView2.WinForms.dll','WebView2Loader.dll'
    )) {
        Copy-Item -LiteralPath (Join-Path $payloadDir $name) -Destination (Join-Path $installDir $name) -Force
    }

    $dashboardDir = Join-Path $installDir 'dashboard'
    New-Item -ItemType Directory -Path $dashboardDir -Force | Out-Null
    foreach ($name in @('index.html','app.webmanifest','app-icon.png','favicon.ico')) {
        Copy-Item -LiteralPath (Join-Path $payloadDir $name) -Destination (Join-Path $dashboardDir $name) -Force
    }

    & powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File (Join-Path $installDir 'register-hardened-tasks.ps1')
    if ($LASTEXITCODE -ne 0) { throw '计划任务注册失败。' }

    $shell = New-Object -ComObject WScript.Shell
    $startupLink = Join-Path ([Environment]::GetFolderPath('Startup')) 'DWS Watchdog Login.lnk'
    $startup = $shell.CreateShortcut($startupLink)
    $startup.TargetPath = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
    $startup.Arguments = "-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$(Join-Path $installDir 'watch-launch.ps1')`""
    $startup.WorkingDirectory = $installDir
    $startup.Description = '用户登录后启动 DWS 值守'
    $startup.Save()

    $appPath = Join-Path $installDir 'DWSWatchdogDashboard.exe'
    $desktopLink = Join-Path ([Environment]::GetFolderPath('Desktop')) 'DWS 值守仪表盘.lnk'
    $desktop = $shell.CreateShortcut($desktopLink)
    $desktop.TargetPath = $appPath
    $desktop.WorkingDirectory = $installDir
    $desktop.IconLocation = "$appPath,0"
    $desktop.Description = '打开 DWS 值守仪表盘'
    $desktop.Save()

    $runtimeInstaller = Join-Path $payloadDir 'MicrosoftEdgeWebview2Setup.exe'
    if (Test-Path -LiteralPath $runtimeInstaller -PathType Leaf) {
        $runtimeProcess = Start-Process -FilePath $runtimeInstaller -ArgumentList '/silent','/install' -Wait -PassThru
        if ($runtimeProcess.ExitCode -notin @(0, -2147219198)) {
            throw "WebView2 Runtime 安装失败，退出码：$($runtimeProcess.ExitCode)"
        }
    }

    Start-ScheduledTask -TaskName 'DWS-Watchdog-Dashboard'
    Start-Process -FilePath $appPath
    [System.Windows.Forms.MessageBox]::Show(
        "安装完成。`n`n位置：$installDir`n已创建桌面入口；下次登录后自动开始值守。",
        'DWS 值守仪表盘', 'OK', 'Information'
    ) | Out-Null
}
catch {
    [System.Windows.Forms.MessageBox]::Show($_.Exception.Message, 'DWS 值守仪表盘安装失败', 'OK', 'Error') | Out-Null
    exit 1
}
