param(
    [string]$Version = "1.1.0",
    [int]$BuildNumber = 23,
    [string]$ServerUrl = "https://voxguild-api.onrender.com",
    [string]$CdnBaseUrl = "https://voxguild-ominiosos.netlify.app",
    [string]$Notes = "v1.1.0 (Sussurros • Ominiosos): Nova tela Início com resumo de notificações e radar de onde seus amigos estão em voz, salas de call dinâmicas com 3 modos ao vivo (Grade, Mesa de Pôquer interativa com 8 lugares e Quadro Colaborativo para desenhar, escrever e colar fotos), animação de entrada e Diagnóstico de Conexão & Voz em Configurações!"
)

$ErrorActionPreference = "Stop"
$Root = $PSScriptRoot
$FlutterBin = "C:\Users\Leruya\dev\flutter\bin\flutter.bat"
$ClientDir = Join-Path $Root "client-flutter"
$ReleaseBuildDir = Join-Path $ClientDir "build\windows\x64\runner\Release"

if (-not (Test-Path (Join-Path $ReleaseBuildDir "BadRolls.exe"))) {
    Write-Host "[1/4] Compilando cliente Windows Release BadRolls.exe..." -ForegroundColor Cyan
    Push-Location $ClientDir
    & $FlutterBin --no-version-check build windows --release
    Pop-Location
}

Write-Host "[2/4] Sincronizando BadRolls-Desktop local e atalhos da Área de Trabalho..." -ForegroundColor Cyan
# Encerrar instância antiga voxguild.exe se ainda estiver aberta com o ícone antigo travado
Get-Process -Name "voxguild","BadRolls" -ErrorAction SilentlyContinue | Where-Object {
    $_.Path -like "$Root\*"
} | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Milliseconds 400

$LocalDesktopDir = Join-Path $Root "BadRolls-Desktop"
New-Item -ItemType Directory -Force -Path $LocalDesktopDir | Out-Null
Copy-Item -Recurse -Force "$ReleaseBuildDir\*" $LocalDesktopDir
Remove-Item -Force "$LocalDesktopDir\*_old_*" -ErrorAction SilentlyContinue

if ($ServerUrl -ne "") {
    $localCfg = @{ apiBaseUrl = $ServerUrl } | ConvertTo-Json
    [System.IO.File]::WriteAllText((Join-Path $LocalDesktopDir "server_config.json"), $localCfg, [System.Text.UTF8Encoding]::new($false))
}

$CscExe = "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
$LauncherSrc = Join-Path $Root "tools\VoxGuildLauncher.cs"
$AppIcon = Join-Path $ClientDir "windows\runner\resources\app_icon.ico"
$UserDesktop = [Environment]::GetFolderPath("Desktop")
if ((Test-Path $CscExe) -and (Test-Path $LauncherSrc) -and ($UserDesktop -ne "")) {
    $SussurrosDesktopExe = Join-Path $UserDesktop "Sussurros.exe"
    & $CscExe /nologo /target:winexe /optimize+ "/win32icon:$AppIcon" "/out:$SussurrosDesktopExe" /r:System.Windows.Forms.dll $LauncherSrc | Out-Null
    foreach ($legacyName in @("VoxGuild.exe", "BadRolls.exe")) {
        $LegacyDesktopExe = Join-Path $UserDesktop $legacyName
        if (Test-Path $LegacyDesktopExe) {
            Remove-Item -Force $LegacyDesktopExe -ErrorAction SilentlyContinue
        }
    }
}

# Forçar atualização imediata do cache de ícones do Windows Explorer / Barra de Tarefas
try {
    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class IconCacheHelper {
    [DllImport("shell32.dll")]
    public static extern void SHChangeNotify(int wEventId, int uFlags, IntPtr dwItem1, IntPtr dwItem2);
}
"@ -ErrorAction SilentlyContinue
    [IconCacheHelper]::SHChangeNotify(0x08000000, 0x0000, [IntPtr]::Zero, [IntPtr]::Zero)
    & ie4uinit.exe -show | Out-Null
} catch {}

Write-Host "[3/4] Empacotando BadRolls v$Version para distribuição e Auto-Update..." -ForegroundColor Cyan
$StageDir = Join-Path $env:TEMP "badrolls_pkg_$Version"
if (Test-Path $StageDir) { Remove-Item -Recurse -Force $StageDir }
New-Item -ItemType Directory -Force -Path $StageDir | Out-Null
Copy-Item -Recurse -Force "$ReleaseBuildDir\*" $StageDir
Remove-Item -Force "$StageDir\*_old_*" -ErrorAction SilentlyContinue
# Manter cópia voxguild.exe dentro do .zip para auto-update transparente de quem estava na v0.8.6..v1.0.1
Copy-Item -Force (Join-Path $StageDir "BadRolls.exe") (Join-Path $StageDir "voxguild.exe")

if ($ServerUrl -ne "") {
    $cfgJson = @{ apiBaseUrl = $ServerUrl } | ConvertTo-Json
    [System.IO.File]::WriteAllText((Join-Path $StageDir "server_config.json"), $cfgJson, [System.Text.UTF8Encoding]::new($false))
}

$ReleasesDir = Join-Path $Root "backend-elixir\priv\uploads\releases"
New-Item -ItemType Directory -Force -Path $ReleasesDir | Out-Null

$ZipName = "BadRolls-Windows-v$Version.zip"
$ZipPath = Join-Path $ReleasesDir $ZipName
if (Test-Path $ZipPath) { Remove-Item -Force $ZipPath }

Add-Type -AssemblyName System.IO.Compression.FileSystem
[System.IO.Compression.ZipFile]::CreateFromDirectory($StageDir, $ZipPath, [System.IO.Compression.CompressionLevel]::Optimal, $false)
Remove-Item -Recurse -Force $StageDir

$FileInfo = Get-Item $ZipPath
$Hash = (Get-FileHash -Path $ZipPath -Algorithm SHA256).Hash.ToLower()

$DownloadUrl = if ($CdnBaseUrl -ne "") { "$($CdnBaseUrl.TrimEnd('/'))/releases/$ZipName" } else { "" }

$ApkBuildPath = Join-Path $ClientDir "build\app\outputs\flutter-apk\app-release.apk"
$ApkName = "BadRolls-Android-v$Version.apk"
$AndroidUrl = ""
$AndroidSize = 0
$AndroidSha = ""
if (Test-Path $ApkBuildPath) {
    $ApkInfo = Get-Item $ApkBuildPath
    $AndroidSize = $ApkInfo.Length
    $AndroidSha = (Get-FileHash -Path $ApkBuildPath -Algorithm SHA256).Hash.ToLower()
    $AndroidUrl = "https://github.com/Ominiosos/voxguild/releases/download/v$Version/$ApkName"
}

$ManifestObj = [ordered]@{
    version      = $Version
    buildNumber  = $BuildNumber
    filename     = $ZipName
    downloadPath = "/uploads/releases/$ZipName"
    downloadUrl  = $DownloadUrl
    sizeBytes    = $FileInfo.Length
    sha256       = $Hash
    releaseNotes = $Notes
    publishedAt  = (Get-Date).ToUniversalTime().ToString("o")
}
if ($AndroidUrl -ne "") {
    $ManifestObj["androidFilename"] = $ApkName
    $ManifestObj["androidUrl"] = $AndroidUrl
    $ManifestObj["androidSizeBytes"] = $AndroidSize
    $ManifestObj["androidSha256"] = $AndroidSha
}
$Manifest = $ManifestObj | ConvertTo-Json -Depth 4

[System.IO.File]::WriteAllText((Join-Path $ReleasesDir "latest.json"), $Manifest, [System.Text.UTF8Encoding]::new($false))

$NetlifyReleasesDir = Join-Path $Root "netlify-site\releases"
if (Test-Path (Join-Path $Root "netlify-site")) {
    New-Item -ItemType Directory -Force -Path $NetlifyReleasesDir | Out-Null
    Get-ChildItem -Path $NetlifyReleasesDir -Filter "*.zip" -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
    Get-ChildItem -Path $NetlifyReleasesDir -Filter "*.apk" -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
    Copy-Item -Force $ZipPath (Join-Path $NetlifyReleasesDir $ZipName)
    [System.IO.File]::WriteAllText((Join-Path $NetlifyReleasesDir "latest.json"), $Manifest, [System.Text.UTF8Encoding]::new($false))
}

Write-Host "[4/4] Sussurros v$Version publicado e Área de Trabalho atualizada com sucesso!" -ForegroundColor Green
Write-Host " -> Desktop Exe  : $(Join-Path ([Environment]::GetFolderPath('Desktop')) 'Sussurros.exe')"
Write-Host " -> Arquivo .zip : $ZipPath ($([math]::Round($FileInfo.Length / 1MB, 1)) MB)"
Write-Host " -> Site Nuvem   : $CdnBaseUrl"
Write-Host " -> API Updater  : $ServerUrl/api/releases/latest"
