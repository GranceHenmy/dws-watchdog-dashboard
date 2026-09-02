param(
    [ValidateRange(1024, 65535)]
    [int]$Port = 18761
)

$ErrorActionPreference = 'Stop'
$url = "http://127.0.0.1:$Port/"
try {
    Invoke-RestMethod -Uri ($url + 'health') -TimeoutSec 2 | Out-Null
} catch {
    Start-ScheduledTask -TaskName 'DWS-Watchdog-Dashboard'
    $ready = $false
    foreach ($attempt in 1..20) {
        Start-Sleep -Milliseconds 250
        try {
            Invoke-RestMethod -Uri ($url + 'health') -TimeoutSec 1 | Out-Null
            $ready = $true
            break
        } catch { }
    }
    if (-not $ready) { throw 'Local dashboard did not become ready.' }
}
Start-Process $url
