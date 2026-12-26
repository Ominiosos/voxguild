$ErrorActionPreference = "Stop"
$Root = $PSScriptRoot
$ToolsDir = Join-Path $Root "tools"
New-Item -ItemType Directory -Force -Path $ToolsDir | Out-Null
$CfExe = Join-Path $ToolsDir "cloudflared.exe"

Write-Host "==============================================================" -ForegroundColor Cyan
Write-Host "  VOXGUILD - SITE PUBLICO HTTPS GRATIS (SEM RADMIN VPN!)      " -ForegroundColor Cyan
Write-Host "==============================================================" -ForegroundColor Cyan

# 1. Auto-download official cloudflared standalone binary if not present
if (-not (Test-Path $CfExe)) {
    $sysCf = Get-Command cloudflared -ErrorAction SilentlyContinue
    if ($sysCf) {
        $CfExe = $sysCf.Source
    } else {
        Write-Host "-> Baixando Cloudflare Tunnel oficial (cloudflared.exe, gratuito e sem cadastro)..." -ForegroundColor Yellow
        Invoke-WebRequest -UseBasicParsing -Uri "https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-windows-amd64.exe" -OutFile $CfExe
        Write-Host "-> cloudflared.exe pronto!" -ForegroundColor Green
    }
}

# 2. Clean old quick tunnels and start Tunnel 1 (Go WebRTC Voice SFU :7880) & Tunnel 2 (Elixir API & Download :4000)
Stop-Process -Name "cloudflared" -Force -ErrorAction SilentlyContinue
$VoiceLog = Join-Path $ToolsDir "tunnel_voice.log"
$ApiLog   = Join-Path $ToolsDir "tunnel_api.log"
Remove-Item -Force $VoiceLog, $ApiLog -ErrorAction SilentlyContinue

Write-Host "-> Abrindo tunel HTTPS/WSS criptografado para Voz WebRTC (:7880)..." -ForegroundColor Cyan
Start-Process -WindowStyle Hidden -FilePath $CfExe -ArgumentList "tunnel --url http://127.0.0.1:7880 --no-autoupdate --logfile `"$VoiceLog`""

Write-Host "-> Abrindo tunel HTTPS criptografado para Site de Download & Chat (:4000)..." -ForegroundColor Cyan
Start-Process -WindowStyle Hidden -FilePath $CfExe -ArgumentList "tunnel --url http://127.0.0.1:4000 --no-autoupdate --logfile `"$ApiLog`""

$VoiceHttps = ""
$ApiHttps   = ""
for ($i = 0; $i -lt 30; $i++) {
    Start-Sleep -Seconds 1
    if ($VoiceHttps -eq "" -and (Test-Path $VoiceLog)) {
        $m = Select-String -Path $VoiceLog -Pattern "https://[a-z0-9-]+\.trycloudflare\.com" | Select-Object -First 1
        if ($m) { $VoiceHttps = $m.Matches[0].Value }
    }
    if ($ApiHttps -eq "" -and (Test-Path $ApiLog)) {
        $m2 = Select-String -Path $ApiLog -Pattern "https://[a-z0-9-]+\.trycloudflare\.com" | Select-Object -First 1
        if ($m2) { $ApiHttps = $m2.Matches[0].Value }
    }
    if ($VoiceHttps -ne "" -and $ApiHttps -ne "") { break }
}

if ($ApiHttps -eq "" -or $VoiceHttps -eq "") {
    throw "Nao foi possivel obter os links publicos trycloudflare.com. Verifique sua internet."
}

$VoiceWss = ($VoiceHttps -replace "^https://", "wss://") + "/ws/voice"
Write-Host "-> Tunel de API & Site : $ApiHttps" -ForegroundColor Green
Write-Host "-> Tunel de Voz WSS    : $VoiceWss" -ForegroundColor Green

# 3. Restart local Elixir Phoenix with VOICE_SFU_PUBLIC_WS_URL pointing to the public WSS voice tunnel!
Get-NetTCPConnection -LocalPort 4000 -State Listen -ErrorAction SilentlyContinue | ForEach-Object {
    Stop-Process -Id $_.OwningProcess -Force -ErrorAction SilentlyContinue
}
Start-Sleep -Milliseconds 600

Write-Host "-> Reiniciando Elixir (:4000) conectado ao tunel publico de Voz..." -ForegroundColor Cyan
Start-Process -WindowStyle Minimized -FilePath "powershell.exe" -ArgumentList "-NoProfile -ExecutionPolicy Bypass -Command `"`$env:VOX_DB_ADAPTER='sqlite'; `$env:VOICE_SFU_PUBLIC_WS_URL='$VoiceWss'; Set-Location '$Root\backend-elixir'; & '.\mix.ps1' phx.server --no-halt`""

# Make sure Go SFU (:7880) is running too
$sfuListening = Get-NetTCPConnection -LocalPort 7880 -State Listen -ErrorAction SilentlyContinue
if (-not $sfuListening) {
    Start-Process -WindowStyle Minimized -FilePath "$Root\voice-go\bin\voxguild-sfu.exe" -WorkingDirectory "$Root\voice-go"
}

Start-Sleep -Seconds 3

# 4. Repackage release .zip with the public HTTPS URL so the cousin downloads a pre-configured app!
& (Join-Path $Root "publish-release.ps1") -ServerUrl $ApiHttps

$DownloadUrl = "$ApiHttps/download"
Set-Clipboard -Value $DownloadUrl

Write-Host ""
Write-Host "==============================================================" -ForegroundColor Green
Write-Host "  SITE PUBLICO ONLINE NA INTERNET (JA COPIADO NO CTRL+V)!     " -ForegroundColor Green
Write-Host "==============================================================" -ForegroundColor Green
Write-Host ""
Write-Host "  Mande ESTE link para seu primo abrir no Opera GX agora:" -ForegroundColor White
Write-Host "    $DownloadUrl" -ForegroundColor Yellow
Write-Host ""
Write-Host "  - NAO precisa de Radmin VPN!"
Write-Host "  - Funciona mesmo com sua NordVPN ligada!"
Write-Host "  - O .zip que ele baixar ja vem configurado em $ApiHttps"
Write-Host "==============================================================" -ForegroundColor Green
