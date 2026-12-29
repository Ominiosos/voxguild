param(
    [string]$Version = "1.0.0",
    [int]$BuildNumber = 16,
    [string]$ServerUrl = "https://voxguild-api.onrender.com",
    [string]$CdnBaseUrl = "https://voxguild-ominiosos.netlify.app",
    [string]$Notes = "BadRolls v1.0.0 (Ominiosos): Nova identidade visual ocultista oficial, Bandeja Ritual de Dados RPG e Vampiro V5 (/roll, /vtm, /omen), Chamadas Diretas em DMs, Volume Individual na Call (0% a 200%), Tópicos, Enquetes, Mensagens Fixadas, Busca Global e Categorias Recolhíveis!"
)

$ErrorActionPreference = "Stop"
$Root = $PSScriptRoot
$FlutterBin = "C:\Users\Leruya\dev\flutter\bin\flutter.bat"
$ClientDir = Join-Path $Root "client-flutter"
$ReleaseBuildDir = Join-Path $ClientDir "build\windows\x64\runner\Release"

if (-not (Test-Path (Join-Path $ReleaseBuildDir "voxguild.exe"))) {
    Write-Host "[1/4] Compilando cliente Windows Release BadRolls..." -ForegroundColor Cyan
    Push-Location $ClientDir
    & $FlutterBin --no-version-check build windows --release
    Pop-Location
}

Write-Host "[2/4] Sincronizando BadRolls Desktop local e atalhos da Área de Trabalho..." -ForegroundColor Cyan
$LocalDesktopDir = Join-Path $Root "VoxGuild-Desktop"
New-Item -ItemType Directory -Force -Path $LocalDesktopDir | Out-Null
try {
    Copy-Item -Recurse -Force "$ReleaseBuildDir\*" $LocalDesktopDir
    Remove-Item -Force "$LocalDesktopDir\voxguild_old_*.exe" -ErrorAction SilentlyContinue
} catch {
    Write-Host " (Aviso: BadRolls aberto no momento; sincronizará automaticamente ao reabrir pelo executável da Área de Trabalho)" -ForegroundColor Yellow
}
if ($ServerUrl -ne "") {
    $localCfg = @{ apiBaseUrl = $ServerUrl } | ConvertTo-Json
    [System.IO.File]::WriteAllText((Join-Path $LocalDesktopDir "server_config.json"), $localCfg, [System.Text.UTF8Encoding]::new($false))
}

$CscExe = "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
$LauncherSrc = Join-Path $Root "tools\VoxGuildLauncher.cs"
$AppIcon = Join-Path $ClientDir "windows\runner\resources\app_icon.ico"
$UserDesktop = [Environment]::GetFolderPath("Desktop")
if ((Test-Path $CscExe) -and (Test-Path $LauncherSrc) -and ($UserDesktop -ne "")) {
    $BadRollsDesktopExe = Join-Path $UserDesktop "BadRolls.exe"
    & $CscExe /nologo /target:winexe /optimize+ "/win32icon:$AppIcon" "/out:$BadRollsDesktopExe" /r:System.Windows.Forms.dll $LauncherSrc | Out-Null
    $LegacyDesktopExe = Join-Path $UserDesktop "VoxGuild.exe"
    if (Test-Path $LegacyDesktopExe) {
        Copy-Item -Force $BadRollsDesktopExe $LegacyDesktopExe -ErrorAction SilentlyContinue
    }
}

Write-Host "[3/4] Empacotando BadRolls v$Version para distribuição e Auto-Update..." -ForegroundColor Cyan
$StageDir = Join-Path $env:TEMP "badrolls_pkg_$Version"
if (Test-Path $StageDir) { Remove-Item -Recurse -Force $StageDir }
New-Item -ItemType Directory -Force -Path $StageDir | Out-Null
Copy-Item -Recurse -Force "$ReleaseBuildDir\*" $StageDir
Remove-Item -Force "$StageDir\voxguild_old_*.exe" -ErrorAction SilentlyContinue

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

Write-Host "[4/4] BadRolls v$Version publicado e Área de Trabalho atualizada com sucesso!" -ForegroundColor Green
Write-Host " -> Desktop Exe  : $(Join-Path ([Environment]::GetFolderPath('Desktop')) 'BadRolls.exe')"
Write-Host " -> Arquivo .zip : $ZipPath ($([math]::Round($FileInfo.Length / 1MB, 1)) MB)"
Write-Host " -> Site Nuvem   : $CdnBaseUrl"
Write-Host " -> API Updater  : $ServerUrl/api/releases/latest"
