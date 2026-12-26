@echo off
chcp 65001 >nul
title VoxGuild - Desligar Servidores Locais deste PC
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "Write-Host 'Encerrando servidores locais do VoxGuild neste computador...' -ForegroundColor Yellow;" ^
  "Stop-Process -Name 'voxguild-sfu' -Force -ErrorAction SilentlyContinue;" ^
  "Stop-Process -Name 'cloudflared' -Force -ErrorAction SilentlyContinue;" ^
  "Get-NetTCPConnection -LocalPort 4000,7880 -State Listen -ErrorAction SilentlyContinue | ForEach-Object { Stop-Process -Id $_.OwningProcess -Force -ErrorAction SilentlyContinue };" ^
  "Write-Host '[OK] Seu computador NAO esta mais rodando como servidor (portas 4000 e 7880 encerradas)!' -ForegroundColor Green;" ^
  "Write-Host 'Voce tambem ja pode fechar/desinstalar o Radmin VPN se quiser.' -ForegroundColor Cyan;"
echo.
pause
