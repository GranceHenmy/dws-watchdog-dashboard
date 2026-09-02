param(
    [Parameter(Mandatory = $true, Position = 0)]
    [ValidateSet('watch', 'summary', 'guard', 'status', 'verify')]
    [string]$Command,

    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$CommandArguments
)

$ErrorActionPreference = 'Stop'
$appDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$manifestPath = Join-Path $appDir 'security-manifest.json'
$watchdogPath = Join-Path $appDir 'DWSWatchdog.exe'
$dwsPath = Join-Path $appDir 'bin\dws.exe'
$configPath = Join-Path $appDir 'config.json'
$securityLog = Join-Path $appDir 'security.log'

function Write-SecurityEvent([string]$Message) {
    $stamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    Add-Content -LiteralPath $securityLog -Value "[$stamp] $Message" -Encoding UTF8
}

function Get-Sha256([string]$Path) {
    $stream = [IO.File]::OpenRead($Path)
    try {
        $sha = [Security.Cryptography.SHA256]::Create()
        try { return ([BitConverter]::ToString($sha.ComputeHash($stream))).Replace('-', '') }
        finally { $sha.Dispose() }
    } finally {
        $stream.Dispose()
    }
}

function Read-Json([string]$Path) {
    $json = [IO.File]::ReadAllText($Path, [Text.Encoding]::UTF8)
    $convertCommand = Get-Command ConvertFrom-Json -ErrorAction SilentlyContinue
    if ($convertCommand) {
        return ($json | ConvertFrom-Json)
    }
    Add-Type -AssemblyName System.Web.Extensions
    $serializer = New-Object Web.Script.Serialization.JavaScriptSerializer
    return $serializer.DeserializeObject($json)
}

if (-not (Test-Path -LiteralPath $manifestPath) -or -not (Test-Path -LiteralPath $configPath)) {
    Write-SecurityEvent 'Blocked: manifest or configuration is missing.'
    throw 'DWSWatchdog security manifest or configuration is missing.'
}

$manifest = Read-Json $manifestPath
$watchdogHash = Get-Sha256 $watchdogPath
$dwsHash = Get-Sha256 $dwsPath

if ($watchdogHash -ne $manifest.watchdog_sha256 -or $dwsHash -ne $manifest.dws_sha256) {
    Write-SecurityEvent "Blocked: executable hash mismatch (watchdog=$watchdogHash, dws=$dwsHash)."
    throw 'Executable integrity verification failed. Refusing to run.'
}

$config = Read-Json $configPath
$logDir = [string]$config.log_dir
if ($logDir -and (Test-Path -LiteralPath $logDir)) {
    $resolvedApp = [IO.Path]::GetFullPath($appDir).TrimEnd('\') + '\'
    $resolvedLogs = [IO.Path]::GetFullPath($logDir).TrimEnd('\') + '\'
    if ($resolvedLogs.StartsWith($resolvedApp, [StringComparison]::OrdinalIgnoreCase)) {
        $cutoff = (Get-Date).AddDays(-[int]$manifest.log_retention_days)
        Get-ChildItem -LiteralPath $resolvedLogs -File -ErrorAction SilentlyContinue |
            Where-Object { $_.LastWriteTime -lt $cutoff -and $_.Name -match '^(\d{4}-\d{2}-\d{2}\.jsonl|guard\.log|todo-state-\d{4}-\d{2}-\d{2}\.json)$' } |
            Remove-Item -Force -ErrorAction SilentlyContinue
    }
}

if ($Command -eq 'verify') {
    Write-Output 'DWSWatchdog integrity verification passed.'
    exit 0
}

& $watchdogPath $Command @CommandArguments
exit $LASTEXITCODE
