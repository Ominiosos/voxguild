@echo off
chcp 65001 >nul
title VoxGuild - Abrir Site Publico HTTPS Gratis (Sem Radmin VPN)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0start-public-tunnel.ps1"
echo.
pause
