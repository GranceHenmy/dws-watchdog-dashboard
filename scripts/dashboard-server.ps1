param(
    [string]$InstallDir = $PSScriptRoot,
    [ValidateRange(1024, 65535)]
    [int]$Port = 18761
)

$ErrorActionPreference = 'Stop'
$InstallDir = [IO.Path]::GetFullPath($InstallDir)
$dashboardPath = Join-Path $InstallDir 'dashboard\index.html'
$faviconPath = Join-Path $InstallDir 'dashboard\favicon.ico'
$appIconPath = Join-Path $InstallDir 'dashboard\app-icon.png'
$manifestPath = Join-Path $InstallDir 'dashboard\app.webmanifest'
$dataScript = Join-Path $InstallDir 'get-watchdog-dashboard.ps1'
$pidPath = Join-Path $InstallDir 'logs\dashboard-server.pid'
$startTaskName = 'DWS-Watchdog-Start'

if (-not (Test-Path -LiteralPath $dashboardPath -PathType Leaf) -or -not (Test-Path -LiteralPath $dataScript -PathType Leaf)) {
    throw 'Dashboard assets are missing.'
}

$listener = [Net.HttpListener]::new()
$listener.Prefixes.Add("http://127.0.0.1:$Port/")
$listener.Start()
[IO.File]::WriteAllText($pidPath, [string]$PID, [Text.UTF8Encoding]::new($false))

function Write-Response($Context, [int]$Status, [string]$ContentType, [byte[]]$Body) {
    $Context.Response.StatusCode = $Status
    $Context.Response.ContentType = $ContentType
    $Context.Response.ContentLength64 = $Body.Length
    $Context.Response.Headers['Cache-Control'] = 'no-store'
    $Context.Response.Headers['X-Content-Type-Options'] = 'nosniff'
    $Context.Response.Headers['Content-Security-Policy'] = "default-src 'self'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; connect-src 'self'; img-src 'self' data:"
    $Context.Response.OutputStream.Write($Body, 0, $Body.Length)
    $Context.Response.Close()
}

try {
    while ($listener.IsListening) {
        $context = $listener.GetContext()
        try {
            switch ($context.Request.Url.AbsolutePath) {
                '/' {
                    Write-Response $context 200 'text/html; charset=utf-8' ([IO.File]::ReadAllBytes($dashboardPath))
                }
                '/favicon.ico' {
                    Write-Response $context 200 'image/x-icon' ([IO.File]::ReadAllBytes($faviconPath))
                }
                '/app-icon.png' {
                    Write-Response $context 200 'image/png' ([IO.File]::ReadAllBytes($appIconPath))
                }
                '/app.webmanifest' {
                    Write-Response $context 200 'application/manifest+json; charset=utf-8' ([IO.File]::ReadAllBytes($manifestPath))
                }
                '/api/dashboard' {
                    $json = & $dataScript -InstallDir $InstallDir
                    Write-Response $context 200 'application/json; charset=utf-8' ([Text.Encoding]::UTF8.GetBytes([string]$json))
                }
                '/api/watch/start' {
                    if ($context.Request.HttpMethod -ne 'POST' -or $context.Request.Headers['X-Watchdog-Action'] -ne 'start') {
                        Write-Response $context 405 'application/json; charset=utf-8' ([Text.Encoding]::UTF8.GetBytes('{"error":"method_not_allowed"}'))
                        continue
                    }
                    $task = Get-ScheduledTask -TaskName $startTaskName -ErrorAction Stop
                    if ($task.State -eq 'Disabled') {
                        Enable-ScheduledTask -TaskName $startTaskName -ErrorAction Stop | Out-Null
                        $task = Get-ScheduledTask -TaskName $startTaskName -ErrorAction Stop
                    }
                    $nativeLaunch = $context.Request.Headers['X-Watchdog-Launch'] -eq 'native'
                    if (-not $nativeLaunch -and $task.State -ne 'Running') {
                        Start-ScheduledTask -TaskName $startTaskName -ErrorAction Stop
                    }
                    Write-Response $context 202 'application/json; charset=utf-8' ([Text.Encoding]::UTF8.GetBytes('{"ok":true,"state":"starting"}'))
                }
                '/health' {
                    Write-Response $context 200 'application/json; charset=utf-8' ([Text.Encoding]::UTF8.GetBytes('{"ok":true}'))
                }
                default {
                    Write-Response $context 404 'application/json; charset=utf-8' ([Text.Encoding]::UTF8.GetBytes('{"error":"not_found"}'))
                }
            }
        } catch {
            if ($context.Response.OutputStream.CanWrite) {
                Write-Response $context 500 'application/json; charset=utf-8' ([Text.Encoding]::UTF8.GetBytes('{"error":"dashboard_unavailable"}'))
            }
        }
    }
} finally {
    $listener.Stop()
    $listener.Close()
    Remove-Item -LiteralPath $pidPath -Force -ErrorAction SilentlyContinue
}
