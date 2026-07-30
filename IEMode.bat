@echo off
setlocal
chcp 65001 >nul 2>&1
title GeralDev - IQSoft IEMode

rem ---------------------------------------------------------------
rem  Punto de entrada unico. Se auto-eleva a Administrador.
rem ---------------------------------------------------------------

net session >nul 2>&1
if %errorLevel% neq 0 (
    echo.
    echo   Se requieren permisos de Administrador. Solicitando elevacion...
    powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b 0
)

mode con: cols=118 lines=46

powershell.exe -NoProfile -NoLogo -ExecutionPolicy Bypass -File "%~dp0Start.ps1"
set "PS_EXIT=%ERRORLEVEL%"

if not "%PS_EXIT%"=="0" (
    echo.
    echo   [AVISO] El menu termino con codigo %PS_EXIT%.
    echo.
    pause
)

exit /b %PS_EXIT%
