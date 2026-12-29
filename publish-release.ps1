param(
    [string]$Version = "0.8.3",
    [int]$BuildNumber = 12,
    [string]$ServerUrl = "https://voxguild-api.onrender.com",
    [string]$CdnBaseUrl = "https://voxguild-ominiosos.netlify.app",
    [string]$Notes = "v0.8.3: Tela de Perfil redesenhada (Previa fixa ao vivo + vitrines visuais de Decoracoes, Faixas/Bandeiras e Temas) e suporte a Nuvem Gratuita (Neon Postgres + Render + Cloudflare HTTPS)!"
)

$ErrorActionPreference = "Stop"
$Root = $PSScriptRoot
$FlutterBin = "C:\Users\Leruya\dev\flutter\bin\flutter.bat"
$ClientDir = Join-Path $Root "client-flutter"
$ReleaseBuildDir = Join-Path $ClientDir "build\windows\x64\runner\Release"

if (-not (Test-Path (Join-Path $ReleaseBuildDir "voxguild.exe"))) {
    Write-Host "[1/4] Compilando cliente Windows Release..." -ForegroundColor Cyan
    Push-Location $ClientDir
    & $FlutterBin --no-version-check build windows --release
    Pop-Location
}

Write-Host "[2/4] Sincronizando VoxGuild-Desktop local e executável da Área de Trabalho..." -ForegroundColor Cyan
$LocalDesktopDir = Join-Path $Root "VoxGuild-Desktop"
New-Item -ItemType Directory -Force -Path $LocalDesktopDir | Out-Null
try {
    Copy-Item -Recurse -Force "$ReleaseBuildDir\*" $LocalDesktopDir
    Remove-Item -Force "$LocalDesktopDir\voxguild_old_*.exe" -ErrorAction SilentlyContinue
} catch {
    Write-Host " (Aviso: VoxGuild aberto no momento — ele sincronizará automaticamente ao reabrir pelo ícone da Área de Trabalho)" -ForegroundColor Yellow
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
    $DesktopExe = Join-Path $UserDesktop "VoxGuild.exe"
    & $CscExe /nologo /target:winexe /optimize+ "/win32icon:$AppIcon" "/out:$DesktopExe" /r:System.Windows.Forms.dll $LauncherSrc | Out-Null
}

Write-Host "[3/4] Empacotando VoxGuild v$Version para distribuição e Auto-Update..." -ForegroundColor Cyan
$StageDir = Join-Path $env:TEMP "voxguild_pkg_$Version"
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

$ZipName = "VoxGuild-Windows-v$Version.zip"
$ZipPath = Join-Path $ReleasesDir $ZipName
if (Test-Path $ZipPath) { Remove-Item -Force $ZipPath }

Add-Type -AssemblyName System.IO.Compression.FileSystem
[System.IO.Compression.ZipFile]::CreateFromDirectory($StageDir, $ZipPath, [System.IO.Compression.CompressionLevel]::Optimal, $false)
Remove-Item -Recurse -Force $StageDir

$FileInfo = Get-Item $ZipPath
$Hash = (Get-FileHash -Path $ZipPath -Algorithm SHA256).Hash.ToLower()

$DownloadUrl = if ($CdnBaseUrl -ne "") { "$($CdnBaseUrl.TrimEnd('/'))/releases/$ZipName" } else { "" }

$ApkBuildPath = Join-Path $ClientDir "build\app\outputs\flutter-apk\app-release.apk"
$ApkName = "VoxGuild-Android-v$Version.apk"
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
    Copy-Item -Force $ZipPath (Join-Path $NetlifyReleasesDir $ZipName)
    if (Test-Path $ApkBuildPath) {
        Copy-Item -Force $ApkBuildPath (Join-Path $NetlifyReleasesDir $ApkName)
    }
    [System.IO.File]::WriteAllText((Join-Path $NetlifyReleasesDir "latest.json"), $Manifest, [System.Text.UTF8Encoding]::new($false))
}

Write-Host "[4/4] Pacote publicado e Área de Trabalho atualizada com sucesso!" -ForegroundColor Green
Write-Host " -> Desktop Exe  : $(Join-Path ([Environment]::GetFolderPath('Desktop')) 'VoxGuild.exe')"
Write-Host " -> Arquivo .zip : $ZipPath ($([math]::Round($FileInfo.Length / 1MB, 1)) MB)"
Write-Host " -> Site Nuvem   : $CdnBaseUrl"
Write-Host " -> API Updater  : $ServerUrl/api/releases/latest"
