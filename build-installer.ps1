param([string]$Version = '2.2.0')

$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath($PSScriptRoot)
$stage = Join-Path $root '.build\installer-stage'
$artifacts = Join-Path $root 'artifacts'
$native = Join-Path $artifacts 'native'

& (Join-Path $root 'build-native.ps1') -Version $Version
if (Test-Path -LiteralPath $stage) {
    $resolvedStage = [IO.Path]::GetFullPath($stage)
    if (-not $resolvedStage.StartsWith($root, [StringComparison]::OrdinalIgnoreCase)) { throw '拒绝清理仓库外路径。' }
    Remove-Item -LiteralPath $resolvedStage -Recurse -Force
}
New-Item -ItemType Directory -Path $stage,$artifacts -Force | Out-Null

Copy-Item -LiteralPath (Join-Path $root 'installer\setup.cmd'),(Join-Path $root 'installer\consumer-install.ps1') -Destination $stage
Copy-Item -Path (Join-Path $root 'scripts\*') -Destination $stage
Copy-Item -Path (Join-Path $native '*') -Destination $stage
Copy-Item -LiteralPath (Join-Path $root 'dashboard\index.html') -Destination (Join-Path $stage 'index.html')
Copy-Item -LiteralPath (Join-Path $root 'dashboard\app.webmanifest') -Destination (Join-Path $stage 'app.webmanifest')
Copy-Item -LiteralPath (Join-Path $root 'dashboard\app-icon.png') -Destination (Join-Path $stage 'app-icon.png')
Copy-Item -LiteralPath (Join-Path $root 'dashboard\app-icon.ico') -Destination (Join-Path $stage 'favicon.ico')
Copy-Item -LiteralPath (Join-Path $root 'docs\安装与使用.md') -Destination (Join-Path $stage 'README.txt')
Invoke-WebRequest -Uri 'https://go.microsoft.com/fwlink/p/?LinkId=2124703' -OutFile (Join-Path $stage 'MicrosoftEdgeWebview2Setup.exe')

$files = @(Get-ChildItem -LiteralPath $stage -File | Sort-Object Name)
$strings = for ($i=0; $i -lt $files.Count; $i++) { "FILE$i=`"$($files[$i].Name)`"" }
$entries = for ($i=0; $i -lt $files.Count; $i++) { "%FILE$i%=" }
$target = Join-Path $artifacts "DWS-Watchdog-Consumer-Setup-$Version.exe"
$sed = @"
[Version]
Class=IEXPRESS
SEDVersion=3
[Options]
PackagePurpose=InstallApp
ShowInstallProgramWindow=1
HideExtractAnimation=0
UseLongFileName=1
InsideCompressed=1
CAB_FixedSize=0
CAB_ResvCodeSigning=0
RebootMode=N
InstallPrompt=%InstallPrompt%
DisplayLicense=
FinishMessage=
TargetName=%TargetName%
FriendlyName=%FriendlyName%
AppLaunched=%AppLaunched%
PostInstallCmd=<None>
AdminQuietInstCmd=
UserQuietInstCmd=
SourceFiles=SourceFiles
[Strings]
InstallPrompt="Install DWS Watchdog Dashboard now?"
TargetName=$target
FriendlyName="DWS Watchdog Dashboard Setup"
AppLaunched=setup.cmd
$($strings -join "`r`n")
[SourceFiles]
SourceFiles0=$stage\
[SourceFiles0]
$($entries -join "`r`n")
"@
$sedPath = Join-Path $stage 'package.sed'
[IO.File]::WriteAllText($sedPath, $sed, [Text.Encoding]::ASCII)
foreach ($attempt in 1..3) {
    & "$env:WINDIR\System32\iexpress.exe" /N /Q $sedPath
    Start-Sleep -Seconds 5
    if ((Test-Path -LiteralPath $target) -and (Get-Item -LiteralPath $target).Length -gt 1000000) { break }
}
if (-not (Test-Path -LiteralPath $target) -or (Get-Item -LiteralPath $target).Length -le 1000000) {
    throw '安装包生成不完整。'
}
$hash = (Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash
[IO.File]::WriteAllText((Join-Path $artifacts "DWS-Watchdog-Consumer-Setup-$Version.sha256.txt"), "$hash  DWS-Watchdog-Consumer-Setup-$Version.exe`r`n", [Text.Encoding]::ASCII)
Write-Output "安装包已生成：$target"
