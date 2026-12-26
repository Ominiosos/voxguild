$ErrorActionPreference = "Stop"
$Root = $PSScriptRoot

Write-Host "=== VoxGuild Local Launcher (Sem Docker) ===" -ForegroundColor Cyan

# Load strong CSPRNG secrets from .env
$DotEnv = Join-Path $Root ".env"
if (Test-Path $DotEnv) {
    Get-Content $DotEnv | ForEach-Object {
        $line = $_.Trim()
        if ($line -ne "" -and -not $line.StartsWith("#") -and $line.Contains("=")) {
            $idx = $line.IndexOf("=")
            $k = $line.Substring(0, $idx).Trim()
            $v = $line.Substring($idx + 1).Trim().Trim('"').Trim("'")
            [Environment]::SetEnvironmentVariable($k, $v, "Process")
        }
    }
}

# 1. Start Go WebRTC Voice SFU on :7880
$SfuExe = Join-Path $Root "voice-go\bin\voxguild-sfu.exe"
if (-not (Test-Path $SfuExe)) {
    Write-Host "[1/3] Compilando servidor de voz em Go..." -ForegroundColor Yellow
    Push-Location (Join-Path $Root "voice-go")
    go build -o "bin\voxguild-sfu.exe" ./cmd/sfu
    Pop-Location
}
Write-Host "[1/3] Iniciando Go WebRTC Voice SFU na porta 7880..." -ForegroundColor Green
Start-Process -FilePath $SfuExe -WorkingDirectory (Join-Path $Root "voice-go") -WindowStyle Minimized

# 2. Setup & Start Elixir Phoenix Backend on :4000 (SQLite local fallback when Docker/Postgres is off)
$env:VOX_DB_ADAPTER = "sqlite"
$MixPs1 = Join-Path $Root "backend-elixir\mix.ps1"
Write-Host "[2/3] Preparando banco local e iniciando Elixir Phoenix na porta 4000..." -ForegroundColor Green
& $MixPs1 ecto.create
& $MixPs1 ecto.migrate
& $MixPs1 run priv/repo/seeds.exs

# 3. Open Flutter Windows Desktop Client if built
$ClientExe = Join-Path $Root "client-flutter\build\windows\x64\runner\Release\voxguild.exe"
if (Test-Path $ClientExe) {
    Write-Host "[3/3] Abrindo cliente VoxGuild Desktop..." -ForegroundColor Green
    Start-Process -FilePath $ClientExe
}

Write-Host "Backend Elixir rodando em http://localhost:4000 (Ctrl+C para encerrar)" -ForegroundColor Cyan
& $MixPs1 phx.server --no-halt
