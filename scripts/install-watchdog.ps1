param(
    [Parameter(Mandatory = $true)]
    [string]$SourceExe,

    [string]$InstallDir = 'C:\Tools\dws-watchdog',

    [ValidateRange(1, 3650)]
    [int]$LogRetentionDays = 30,

    [switch]$Force
)

$ErrorActionPreference = 'Stop'
$SourceExe = [IO.Path]::GetFullPath($SourceExe)
$InstallDir = [IO.Path]::GetFullPath($InstallDir)

if (-not (Test-Path -LiteralPath $SourceExe -PathType Leaf)) {
    throw "Source executable not found: $SourceExe"
}
if ([IO.Path]::GetExtension($SourceExe) -ne '.exe') {
    throw 'SourceExe must be an EXE file.'
}

$sourceHashBefore = (Get-FileHash -LiteralPath $SourceExe -Algorithm SHA256).Hash
New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null
$destinationExe = Join-Path $InstallDir 'DWSWatchdog.exe'
if ((Test-Path -LiteralPath $destinationExe) -and -not $Force) {
    throw "Destination already exists: $destinationExe. Use -Force only after reviewing the replacement."
}

Copy-Item -LiteralPath $SourceExe -Destination $destinationExe -Force
$sourceHashAfter = (Get-FileHash -LiteralPath $SourceExe -Algorithm SHA256).Hash
$destinationHash = (Get-FileHash -LiteralPath $destinationExe -Algorithm SHA256).Hash
if ($sourceHashBefore -ne $sourceHashAfter -or $sourceHashBefore -ne $destinationHash) {
    throw 'Source changed during copy or destination hash does not match.'
}

Push-Location $InstallDir
try {
    & $destinationExe install --no-tasks
    if ($LASTEXITCODE -ne 0) { throw "DWSWatchdog initialization failed with exit code $LASTEXITCODE." }
} finally {
    Pop-Location
}

$dwsPath = Join-Path $InstallDir 'bin\dws.exe'
if (-not (Test-Path -LiteralPath $dwsPath -PathType Leaf)) {
    throw 'Initialization did not produce bin\dws.exe.'
}

$pluginScripts = Split-Path -Parent $MyInvocation.MyCommand.Path
foreach ($name in @('safe-run.ps1', 'guard-launch.ps1', 'register-hardened-tasks.ps1', 'get-watchdog-dashboard.ps1', 'dashboard-server.ps1', 'open-watchdog-dashboard.ps1', 'hidden-launch.vbs')) {
    Copy-Item -LiteralPath (Join-Path $pluginScripts $name) -Destination (Join-Path $InstallDir $name) -Force
}
New-Item -ItemType Directory -Path (Join-Path $InstallDir 'dashboard') -Force | Out-Null
Copy-Item -LiteralPath (Join-Path $pluginScripts 'index.html') -Destination (Join-Path $InstallDir 'dashboard\index.html') -Force

$manifest = [ordered]@{
    watchdog_sha256 = $destinationHash
    dws_sha256 = (Get-FileHash -LiteralPath $dwsPath -Algorithm SHA256).Hash
    log_retention_days = $LogRetentionDays
}
$manifest | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $InstallDir 'security-manifest.json') -Encoding UTF8

New-Item -ItemType Directory -Path (Join-Path $InstallDir 'logs') -Force | Out-Null
$account = [Security.Principal.WindowsIdentity]::GetCurrent().Name
& icacls.exe $InstallDir /inheritance:r /grant:r "$($account):(OI)(CI)F" '*S-1-5-18:(OI)(CI)F' '*S-1-5-32-544:(OI)(CI)F' | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'Failed to restrict installation directory permissions.' }

& powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File (Join-Path $InstallDir 'register-hardened-tasks.ps1')
if ($LASTEXITCODE -ne 0) { throw 'Failed to register hardened scheduled tasks.' }

Write-Output "DWSWatchdog securely installed at $InstallDir"
Write-Output "Executable SHA256: $destinationHash"
