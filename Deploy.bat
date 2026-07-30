@echo off
setlocal
chcp 65001 >nul 2>&1
mode con: cols=110 lines=42
title GeralDev - IQSoft IEMode - Instalacion local

rem Acceso directo: instala SOLO en este equipo, sin pasar por el menu.
rem Para el menu completo usa IEMode.bat

net session >nul 2>&1
if %errorLevel% neq 0 (
    echo.
    echo   Se requieren permisos de Administrador. Solicitando elevacion...
    powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b 0
)

powershell.exe -NoProfile -NoLogo -ExecutionPolicy Bypass -File "%~dp0Install.ps1"
set "PS_EXIT=%ERRORLEVEL%"

echo.
pause
exit /b %PS_EXIT%
