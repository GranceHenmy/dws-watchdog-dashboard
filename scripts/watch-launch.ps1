$ErrorActionPreference = 'Stop'
$appDir = [IO.Path]::GetFullPath($PSScriptRoot)
$safeRun = Join-Path $appDir 'safe-run.ps1'
& $safeRun watch *> $null
exit $LASTEXITCODE

