@echo off
chcp 65001 >nul
title Preparar Meu PC (Servidor VoxGuild) Para Amigos
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0share-with-friends.ps1" -RequestFirewallAdmin
echo.
pause
