@echo off
chcp 65001 >nul
title Instalador Automatico - VoxGuild Desktop
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$ErrorActionPreference = 'Stop';" ^
  "$DefaultServer = 'http://26.125.233.182:4000';" ^
  "Write-Host '';" ^
  "Write-Host '====================================================' -ForegroundColor Cyan;" ^
  "Write-Host '   VOXGUILD - INSTALADOR E ATUALIZADOR AUTOMATICO   ' -ForegroundColor Cyan;" ^
  "Write-Host '====================================================' -ForegroundColor Cyan;" ^
  "Write-Host '';" ^
  "$ServerUrl = $DefaultServer;" ^
  "Write-Host ('Testando conexao com o servidor: ' + $ServerUrl + ' ...') -ForegroundColor Gray;" ^
  "$ok = $false;" ^
  "try { $r = Invoke-WebRequest -UseBasicParsing -TimeoutSec 5 ($ServerUrl + '/api/health'); if ($r.StatusCode -eq 200) { $ok = $true } } catch {};" ^
  "if (-not $ok) {" ^
  "  Write-Host '';" ^
  "  Write-Host '[!] Nao foi possivel alcancar ' -NoNewline -ForegroundColor Red; Write-Host $ServerUrl -ForegroundColor Yellow;" ^
  "  Write-Host 'Verifique:' -ForegroundColor Yellow;" ^
  "  Write-Host '  1. Voce e seu amigo estao conectados na MESMA sala do Radmin VPN?' -ForegroundColor White;" ^
  "  Write-Host '  2. Se o seu amigo usa outra VPN comercial (ex: NordVPN), peca para ele pausar a VPN comercial.' -ForegroundColor White;" ^
  "  Write-Host '  3. Se estiverem no mesmo Wi-Fi, digite abaixo o IP local dele (ex: http://192.168.15.6:4000).' -ForegroundColor White;" ^
  "  Write-Host '';" ^
  "  $custom = Read-Host 'Digite outro endereco do servidor (ou pressione ENTER para tentar de novo)';" ^
  "  if ($custom -and $custom.Trim() -ne '') {" ^
  "    $c = $custom.Trim().TrimEnd('/');" ^
  "    if ($c -notmatch '^https?://') { $c = 'http://' + $c };" ^
  "    if ($c -notmatch ':\d+$') { $c = $c + ':4000' };" ^
  "    $ServerUrl = $c;" ^
  "  };" ^
  "  $r2 = Invoke-WebRequest -UseBasicParsing -TimeoutSec 6 ($ServerUrl + '/api/health');" ^
  "};" ^
  "Write-Host '[OK] Conectado ao servidor VoxGuild!' -ForegroundColor Green;" ^
  "$meta = Invoke-RestMethod -UseBasicParsing -TimeoutSec 10 ($ServerUrl + '/api/releases/latest');" ^
  "if (-not $meta.available) { throw 'Nenhum pacote publicado no servidor ainda.' };" ^
  "$ver = $meta.version;" ^
  "$dlUrl = if ($meta.downloadPath) { $ServerUrl + $meta.downloadPath } else { $meta.downloadUrl };" ^
  "Write-Host ('Baixando a ultima versao v' + $ver + ' direto do servidor...') -ForegroundColor Cyan;" ^
  "$tmpZip = Join-Path $env:TEMP ('VoxGuild-v' + $ver + '.zip');" ^
  "Invoke-WebRequest -UseBasicParsing -Uri $dlUrl -OutFile $tmpZip;" ^
  "if ($meta.sha256 -and $meta.sha256.Length -eq 64) {" ^
  "  $actualHash = (Get-FileHash -Path $tmpZip -Algorithm SHA256).Hash.ToLower();" ^
  "  if ($actualHash -ne $meta.sha256.ToLower()) { Remove-Item -Force $tmpZip -ErrorAction SilentlyContinue; throw 'Falha na verificacao de seguranca SHA-256 do download!' };" ^
  "  Write-Host '[OK] Assinatura SHA-256 verificada com sucesso.' -ForegroundColor Green;" ^
  "};" ^
  "Stop-Process -Name 'voxguild' -Force -ErrorAction SilentlyContinue;" ^
  "Start-Sleep -Milliseconds 500;" ^
  "$installDir = Join-Path $env:LOCALAPPDATA 'VoxGuild';" ^
  "New-Item -ItemType Directory -Force -Path $installDir | Out-Null;" ^
  "Write-Host ('Instalando em ' + $installDir + ' ...') -ForegroundColor Cyan;" ^
  "Expand-Archive -Path $tmpZip -DestinationPath $installDir -Force;" ^
  "Remove-Item -Force $tmpZip -ErrorAction SilentlyContinue;" ^
  "$cfgJson = @{ apiBaseUrl = $ServerUrl } | ConvertTo-Json;" ^
  "[System.IO.File]::WriteAllText((Join-Path $installDir 'server_config.json'), $cfgJson, [System.Text.UTF8Encoding]::new($false));" ^
  "$exePath = Join-Path $installDir 'voxguild.exe';" ^
  "try {" ^
  "  $deskPath = [Environment]::GetFolderPath('Desktop');" ^
  "  $lnkPath = Join-Path $deskPath 'VoxGuild.lnk';" ^
  "  $wsh = New-Object -ComObject WScript.Shell;" ^
  "  $sc = $wsh.CreateShortcut($lnkPath);" ^
  "  $sc.TargetPath = $exePath;" ^
  "  $sc.WorkingDirectory = $installDir;" ^
  "  $sc.Description = 'VoxGuild Desktop';" ^
  "  $sc.Save();" ^
  "  Write-Host '[OK] Atalho VoxGuild criado na Area de Trabalho!' -ForegroundColor Green;" ^
  "} catch {};" ^
  "Write-Host '';" ^
  "Write-Host ('Pronto! Abrindo VoxGuild v' + $ver + ' conectado em ' + $ServerUrl + ' ...') -ForegroundColor Green;" ^
  "Start-Process -FilePath $exePath -WorkingDirectory $installDir;"
if errorlevel 1 (
  echo.
  echo Ocorreu um erro durante a instalacao. Veja a mensagem acima.
  pause
)
