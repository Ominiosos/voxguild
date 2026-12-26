@echo off
chcp 65001 >nul
title VoxGuild - Subir Servidor 24h na Nuvem (Neon + Render + Netlify)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Publicar-Na-Nuvem-24h.ps1"
echo.
pause
