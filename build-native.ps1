param([string]$Version = '2.2.0')

$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath($PSScriptRoot)
$buildDir = Join-Path $root '.build\webview2-1.0.4191.47'
$packageDir = Join-Path $buildDir 'package'
$artifactsDir = Join-Path $root 'artifacts\native'
$nupkg = Join-Path $buildDir 'Microsoft.Web.WebView2.1.0.4191.47.nupkg'
$zip = Join-Path $buildDir 'Microsoft.Web.WebView2.1.0.4191.47.zip'

New-Item -ItemType Directory -Path $buildDir,$artifactsDir -Force | Out-Null
if (-not (Test-Path -LiteralPath $nupkg)) {
    Invoke-WebRequest -Uri 'https://www.nuget.org/api/v2/package/Microsoft.Web.WebView2/1.0.4191.47' -OutFile $nupkg
}
if (-not (Test-Path -LiteralPath $packageDir)) {
    Copy-Item -LiteralPath $nupkg -Destination $zip -Force
    Expand-Archive -LiteralPath $zip -DestinationPath $packageDir
}

$compiler = "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if (-not (Test-Path -LiteralPath $compiler)) { throw '未找到 .NET Framework C# 编译器。' }

& $compiler /nologo /target:winexe /platform:x64 /optimize+ `
    /reference:System.dll /reference:System.Drawing.dll /reference:System.Windows.Forms.dll `
    "/reference:$packageDir\lib\net462\Microsoft.Web.WebView2.Core.dll" `
    "/reference:$packageDir\lib\net462\Microsoft.Web.WebView2.WinForms.dll" `
    "/win32icon:$root\dashboard\app-icon.ico" `
    "/win32manifest:$root\src\app.manifest" `
    "/out:$artifactsDir\DWSWatchdogDashboard.exe" `
    "$root\src\DWSWatchdogDashboard.cs"
if ($LASTEXITCODE -ne 0) { throw '原生应用编译失败。' }

Copy-Item -LiteralPath "$packageDir\lib\net462\Microsoft.Web.WebView2.Core.dll" -Destination $artifactsDir -Force
Copy-Item -LiteralPath "$packageDir\lib\net462\Microsoft.Web.WebView2.WinForms.dll" -Destination $artifactsDir -Force
Copy-Item -LiteralPath "$packageDir\runtimes\win-x64\native\WebView2Loader.dll" -Destination $artifactsDir -Force
Write-Output "原生应用已生成：$artifactsDir"

