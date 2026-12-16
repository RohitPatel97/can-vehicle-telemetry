param(
    [string]$ContentDirectory,
    [string]$InstallDirectory = (Join-Path $env:LOCALAPPDATA 'Programs\CAN Telemetry Demo')
)
$ErrorActionPreference = 'Stop'
$repoDirectory = Split-Path -Parent $PSScriptRoot
if (-not $ContentDirectory) { $ContentDirectory = Join-Path $repoDirectory 'demo' }
$ContentDirectory = (Resolve-Path -LiteralPath $ContentDirectory).Path
$buildDirectory = Join-Path $repoDirectory 'build-desktop'
$sdkDirectory = Join-Path $buildDirectory 'webview2-sdk'
$compiler = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$sdkVersion = '1.0.4314.35'
$sdkHash = '90778DEB1B77E36292828B4B5833C9255C27533F40E0DDD55891AE718944EDC4'
$sdkArchive = Join-Path $buildDirectory "webview2-$sdkVersion.zip"
$appId = 'rohitpatel.can-telemetry-demo'
$InstallDirectory = [IO.Path]::GetFullPath($InstallDirectory)
$installationMarker = Join-Path $InstallDirectory 'installation.json'

if (-not (Test-Path -LiteralPath $compiler)) { throw 'The Windows .NET Framework C# compiler is unavailable.' }
foreach ($contentFile in @('index.html', 'evidence.json')) {
    if (-not (Test-Path -LiteralPath (Join-Path $ContentDirectory $contentFile))) {
        throw "Missing $contentFile. Generate the offline demo first."
    }
}
if (Test-Path -LiteralPath $InstallDirectory) {
    if (-not (Test-Path -LiteralPath $installationMarker) -or
        (Get-Content -LiteralPath $installationMarker -Raw | ConvertFrom-Json).app_id -ne $appId) {
        throw 'The destination exists and is not a recognized CAN Telemetry Demo installation.'
    }
}
if (Get-Process -Name 'CAN Telemetry Demo' -ErrorAction SilentlyContinue) {
    throw 'Close CAN Telemetry Demo before updating it.'
}

New-Item -ItemType Directory -Path $buildDirectory -Force | Out-Null
if (-not (Test-Path -LiteralPath $sdkArchive)) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    Invoke-WebRequest -UseBasicParsing -Uri "https://api.nuget.org/v3-flatcontainer/microsoft.web.webview2/$sdkVersion/microsoft.web.webview2.$sdkVersion.nupkg" -OutFile $sdkArchive
}
if ((Get-FileHash -LiteralPath $sdkArchive -Algorithm SHA256).Hash -ne $sdkHash) {
    throw 'The WebView2 SDK checksum does not match the pinned package.'
}
Expand-Archive -LiteralPath $sdkArchive -DestinationPath $sdkDirectory -Force

# A small programmatic app icon, embedded into the executable and shortcuts.
Add-Type -AssemblyName System.Drawing
$iconPath = Join-Path $buildDirectory 'app.ico'
$bitmap = New-Object Drawing.Bitmap 64,64
$graphics = [Drawing.Graphics]::FromImage($bitmap)
$graphics.SmoothingMode = [Drawing.Drawing2D.SmoothingMode]::AntiAlias
$graphics.Clear([Drawing.Color]::FromArgb(13,22,35))
$pen = New-Object Drawing.Pen ([Drawing.Color]::FromArgb(119,215,189)),3
$wave = [Drawing.PointF[]]@([Drawing.PointF]::new(5,22),[Drawing.PointF]::new(17,22),[Drawing.PointF]::new(24,9),[Drawing.PointF]::new(32,33),[Drawing.PointF]::new(40,16),[Drawing.PointF]::new(47,22),[Drawing.PointF]::new(59,22))
$graphics.DrawLines($pen,$wave)
$font = New-Object Drawing.Font 'Segoe UI',14,([Drawing.FontStyle]::Bold)
$brush = New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(244,244,238))
$graphics.DrawString('CAN',$font,$brush,8,36)
$icon = [Drawing.Icon]::FromHandle($bitmap.GetHicon())
$iconStream = [IO.File]::Create($iconPath)
try { $icon.Save($iconStream) } finally { $iconStream.Dispose(); $graphics.Dispose(); $pen.Dispose(); $font.Dispose(); $brush.Dispose(); $bitmap.Dispose() }

$coreDll = Join-Path $sdkDirectory 'lib\net462\Microsoft.Web.WebView2.Core.dll'
$formsDll = Join-Path $sdkDirectory 'lib\net462\Microsoft.Web.WebView2.WinForms.dll'
$buildExecutable = Join-Path $buildDirectory 'CAN Telemetry Demo.exe'
$compilerArgs = @('/nologo','/target:winexe','/platform:x64','/optimize+','/warnaserror+',
    "/out:$buildExecutable", "/win32icon:$iconPath",
    "/win32manifest:$(Join-Path $repoDirectory 'desktop\app.manifest')",
    '/reference:System.dll','/reference:System.Core.dll','/reference:System.Drawing.dll',
    '/reference:System.Windows.Forms.dll', "/reference:$coreDll", "/reference:$formsDll",
    (Join-Path $repoDirectory 'desktop\Program.cs'))
& $compiler @compilerArgs
if ($LASTEXITCODE -ne 0) { throw "Desktop compilation failed with exit code $LASTEXITCODE." }

New-Item -ItemType Directory -Path $InstallDirectory -Force | Out-Null
$installedContent = Join-Path $InstallDirectory 'content'
New-Item -ItemType Directory -Path $installedContent -Force | Out-Null
$evidence = Get-Content -LiteralPath (Join-Path $ContentDirectory 'evidence.json') -Raw | ConvertFrom-Json
@{app_id=$appId;installed_at=[DateTime]::UtcNow.ToString('o');capture_revision=$evidence.git_revision;sdk_version=$sdkVersion} |
    ConvertTo-Json | Set-Content -LiteralPath $installationMarker -Encoding UTF8
foreach ($item in @($buildExecutable,$coreDll,$formsDll,$iconPath,
    (Join-Path $sdkDirectory 'runtimes\win-x64\native\WebView2Loader.dll'))) {
    Copy-Item -LiteralPath $item -Destination $InstallDirectory -Force
}
Copy-Item -LiteralPath (Join-Path $sdkDirectory 'LICENSE.txt') -Destination (Join-Path $InstallDirectory 'WebView2-LICENSE.txt') -Force
Copy-Item -LiteralPath (Join-Path $sdkDirectory 'NOTICE.txt') -Destination (Join-Path $InstallDirectory 'WebView2-NOTICE.txt') -Force
foreach ($contentFile in @('index.html','evidence.json')) {
    Copy-Item -LiteralPath (Join-Path $ContentDirectory $contentFile) -Destination $installedContent -Force
}
@'
<?xml version="1.0" encoding="utf-8"?>
<configuration><startup useLegacyV2RuntimeActivationPolicy="true"><supportedRuntime version="v4.0" sku=".NETFramework,Version=v4.8" /></startup></configuration>
'@ | Set-Content -LiteralPath (Join-Path $InstallDirectory 'CAN Telemetry Demo.exe.config') -Encoding UTF8

$installedExe = Join-Path $InstallDirectory 'CAN Telemetry Demo.exe'
$desktopShortcut = Join-Path ([Environment]::GetFolderPath('Desktop')) 'CAN Telemetry Demo.lnk'
$startShortcut = Join-Path ([Environment]::GetFolderPath('Programs')) 'CAN Telemetry Demo.lnk'
$shell = New-Object -ComObject WScript.Shell
foreach ($shortcutPath in @($desktopShortcut,$startShortcut)) {
    $shortcut = $shell.CreateShortcut($shortcutPath)
    $shortcut.TargetPath = $installedExe
    $shortcut.WorkingDirectory = $InstallDirectory
    $shortcut.IconLocation = "$installedExe,0"
    $shortcut.Description = 'Offline CAN telemetry engineering walkthrough'
    $shortcut.Save()
}
[pscustomobject]@{Executable=$installedExe;DesktopShortcut=$desktopShortcut;StartMenuShortcut=$startShortcut;CaptureRevision=$evidence.git_revision} | ConvertTo-Json
