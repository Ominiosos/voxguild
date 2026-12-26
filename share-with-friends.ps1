param(
    [string]$HostIp = "",
    [string]$Version = "0.8.3",
    [int]$BuildNumber = 12,
    [string]$Notes = "v0.8.3: Tela de Perfil redesenhada (Previa fixa ao vivo + vitrines visuais de Decoracoes, Faixas/Bandeiras e Temas) e suporte a Nuvem Gratuita (Neon Postgres + Render + Cloudflare HTTPS)!",
    [switch]$RequestFirewallAdmin
)

$ErrorActionPreference = "Stop"
$Root = $PSScriptRoot

Write-Host "=== Preparar VoxGuild para Enviar aos Amigos ===" -ForegroundColor Cyan

# 1. Auto-detect Tailscale (100.x), Radmin VPN (26.x), or LAN IPv4 (192.168.x / 10.x)
if ($HostIp -eq "") {
    $ips = Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
        Where-Object { $_.IPAddress -ne "127.0.0.1" -and $_.IPAddress -notlike "169.254.*" } |
        Select-Object -ExpandProperty IPAddress

    $tailscale = $ips | Where-Object { $_ -like "100.*" } | Select-Object -First 1
    $radmin    = $ips | Where-Object { $_ -like "26.*" }  | Select-Object -First 1
    $lan       = $ips | Where-Object { $_ -notlike "10.5.*" } | Select-Object -First 1

    if ($radmin) {
        $HostIp = $radmin
        Write-Host "-> Detectado IP do Radmin VPN: $HostIp" -ForegroundColor Green
    } elseif ($tailscale) {
        $HostIp = $tailscale
        Write-Host "-> Detectado IP do Tailscale: $HostIp" -ForegroundColor Green
    } elseif ($lan) {
        $HostIp = $lan
        Write-Host "-> Detectado IP da Rede Local (Wi-Fi/Cabo): $HostIp" -ForegroundColor Yellow
    } else {
        $HostIp = "localhost"
    }
}

# 2. Configure Windows Firewall rules (with optional UAC elevation prompt)
$existingRule = Get-NetFirewallRule -DisplayName "VoxGuild API & Portal (TCP 4000)" -ErrorAction SilentlyContinue
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

if ($isAdmin) {
    Write-Host "-> Liberando portas do VoxGuild no Firewall do Windows (4000 TCP, 7880 TCP, 50000-50100 UDP em todos os perfis)..." -ForegroundColor Green
    Remove-NetFirewallRule -DisplayName "VoxGuild API & Portal (TCP 4000)" -ErrorAction SilentlyContinue
    Remove-NetFirewallRule -DisplayName "VoxGuild Voice SFU WS (TCP 7880)" -ErrorAction SilentlyContinue
    Remove-NetFirewallRule -DisplayName "VoxGuild WebRTC Media (UDP 50000-50100)" -ErrorAction SilentlyContinue
    New-NetFirewallRule -DisplayName "VoxGuild API & Portal (TCP 4000)" -Direction Inbound -Action Allow -Profile Any -Protocol TCP -LocalPort 4000 | Out-Null
    New-NetFirewallRule -DisplayName "VoxGuild Voice SFU WS (TCP 7880)" -Direction Inbound -Action Allow -Profile Any -Protocol TCP -LocalPort 7880 | Out-Null
    New-NetFirewallRule -DisplayName "VoxGuild WebRTC Media (UDP 50000-50100)" -Direction Inbound -Action Allow -Profile Any -Protocol UDP -LocalPort 50000-50100 | Out-Null
} elseif ($RequestFirewallAdmin -and -not $existingRule) {
    Write-Host "-> Solicitando permissao de Administrador para liberar as portas 4000, 7880 e UDP 50000-50100 no Firewall..." -ForegroundColor Yellow
    $fwCmd = "Remove-NetFirewallRule -DisplayName 'VoxGuild*' -ErrorAction SilentlyContinue; New-NetFirewallRule -DisplayName 'VoxGuild API & Portal (TCP 4000)' -Direction Inbound -Action Allow -Profile Any -Protocol TCP -LocalPort 4000 | Out-Null; New-NetFirewallRule -DisplayName 'VoxGuild Voice SFU WS (TCP 7880)' -Direction Inbound -Action Allow -Profile Any -Protocol TCP -LocalPort 7880 | Out-Null; New-NetFirewallRule -DisplayName 'VoxGuild WebRTC Media (UDP 50000-50100)' -Direction Inbound -Action Allow -Profile Any -Protocol UDP -LocalPort 50000-50100 | Out-Null"
    try {
        Start-Process powershell.exe -Verb RunAs -Wait -ArgumentList "-NoProfile -ExecutionPolicy Bypass -Command `"$fwCmd`""
        Write-Host "-> Portas liberadas no Firewall do Windows com sucesso!" -ForegroundColor Green
    } catch {
        Write-Host "-> Aviso: permissao de Administrador cancelada. Verifique se o Firewall permite conexoes nas portas 4000, 7880 e UDP 50000-50100." -ForegroundColor Yellow
    }
} elseif (-not $existingRule) {
    Write-Host "-> Dica: clique duas vezes em Preparar-Servidor-Para-Amigo.bat para liberar todas as portas no Firewall com 1 clique." -ForegroundColor Yellow
}

# 3. Package release with pre-configured ServerUrl
$ServerUrl = "http://${HostIp}:4000"
& (Join-Path $Root "publish-release.ps1") -Version $Version -BuildNumber $BuildNumber -ServerUrl $ServerUrl -Notes $Notes

# 4. Sync Enviar-Para-Amigo folder (both lightweight 1-click .bat downloader and full preconfigured .zip)
$FriendDir = Join-Path $Root "Enviar-Para-Amigo"
New-Item -ItemType Directory -Force -Path $FriendDir | Out-Null

$ZipSrc = Join-Path $Root "backend-elixir\priv\uploads\releases\VoxGuild-Windows-v$Version.zip"
if (Test-Path $ZipSrc) {
    Remove-Item -Force (Join-Path $FriendDir "VoxGuild-Windows-v*.zip") -ErrorAction SilentlyContinue
    Copy-Item -Force $ZipSrc (Join-Path $FriendDir "VoxGuild-Windows-v$Version.zip")
}

$InstallerBat = Join-Path $FriendDir "Instalar-VoxGuild.bat"
if (Test-Path $InstallerBat) {
    $batContent = [System.IO.File]::ReadAllText($InstallerBat, [System.Text.UTF8Encoding]::new($false))
    $batUpdated = [regex]::Replace($batContent, "\`$DefaultServer = 'http://[^']+';", "`$DefaultServer = '$ServerUrl';")
    [System.IO.File]::WriteAllText($InstallerBat, $batUpdated, [System.Text.UTF8Encoding]::new($false))
}

# 5. Live reachability & VPN conflict check (e.g., NordVPN NordLynx blocking Radmin VPN 26.0.0.0/8)
$nordUp = Get-NetAdapter -Name "NordLynx" -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq "Up" }
$reachableOnHostIp = $false
try {
    $probe = Invoke-WebRequest -UseBasicParsing -TimeoutSec 3 "$ServerUrl/api/health"
    if ($probe.StatusCode -eq 200) { $reachableOnHostIp = $true }
} catch {}

Write-Host ""
if (-not $reachableOnHostIp -and $nordUp -and $HostIp -like "26.*") {
    Write-Host " [ATENCAO IMPORTANTE - NORDVPN DETECTADA]" -ForegroundColor Red
    Write-Host " Sua NordVPN (NordLynx) esta LIGADA e bloqueando o trafego do Radmin VPN ($HostIp)!" -ForegroundColor Yellow
    Write-Host " -> PAUSE / DESCONECTE a NordVPN enquanto estiver hospedando o servidor para seu amigo conseguir entrar!" -ForegroundColor Yellow
    Write-Host ""
}

Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host " PRONTO! Pasta preparada em: $FriendDir" -ForegroundColor Green
Write-Host ""
Write-Host " Voce tem 2 formas super faceis de mandar para seu amigo:" -ForegroundColor Cyan
Write-Host "   OPCAO A (Recomendada - arquivo leve de 4 KB no WhatsApp/Discord):" -ForegroundColor White
Write-Host "     Envie o arquivo: Enviar-Para-Amigo\Instalar-VoxGuild.bat"
Write-Host "     (Ele baixa a ultima versao v$Version direto da sua maquina, cria atalho no Desktop dele e abre!)"
Write-Host ""
Write-Host "   OPCAO B (Link direto no navegador):" -ForegroundColor White
Write-Host "     Mande o link: $ServerUrl/download"
Write-Host "==========================================================" -ForegroundColor Cyan
