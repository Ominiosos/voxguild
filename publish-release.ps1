param(
    [string]$Version = "0.8.3",
    [int]$BuildNumber = 12,
    [string]$ServerUrl = "",
    [string]$Notes = "v0.8.3: Tela de Perfil redesenhada (Previa fixa ao vivo + vitrines visuais de Decoracoes, Faixas/Bandeiras e Temas) e suporte a Nuvem Gratuita (Neon Postgres + Render + Cloudflare HTTPS)!"
)

$ErrorActionPreference = "Stop"
$Root = $PSScriptRoot
$FlutterBin = "C:\Users\Leruya\dev\flutter\bin\flutter.bat"
$ClientDir = Join-Path $Root "client-flutter"
$ReleaseBuildDir = Join-Path $ClientDir "build\windows\x64\runner\Release"

if (-not (Test-Path (Join-Path $ReleaseBuildDir "voxguild.exe"))) {
    Write-Host "[1/3] Compilando cliente Windows Release..." -ForegroundColor Cyan
    Push-Location $ClientDir
    & $FlutterBin build windows --release
    Pop-Location
}

Write-Host "[2/3] Empacotando VoxGuild v$Version para distribuição e Auto-Update..." -ForegroundColor Cyan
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

$Manifest = @{
    version      = $Version
    buildNumber  = $BuildNumber
    filename     = $ZipName
    downloadPath = "/uploads/releases/$ZipName"
    sizeBytes    = $FileInfo.Length
    sha256       = $Hash
    releaseNotes = $Notes
    publishedAt  = (Get-Date).ToUniversalTime().ToString("o")
} | ConvertTo-Json -Depth 4

[System.IO.File]::WriteAllText((Join-Path $ReleasesDir "latest.json"), $Manifest, [System.Text.UTF8Encoding]::new($false))

Write-Host "[3/3] Pacote publicado com sucesso!" -ForegroundColor Green
Write-Host " -> Arquivo .zip : $ZipPath ($([math]::Round($FileInfo.Length / 1MB, 1)) MB)"
Write-Host " -> Página Web   : http://localhost:4000/download"
Write-Host " -> API Updater  : http://localhost:4000/api/releases/latest"
