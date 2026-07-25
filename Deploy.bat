@echo off
setlocal
chcp 65001 >nul 2>&1

echo.
echo   ================================================
echo.
echo      G E R A L D E V
echo.
echo      IQSoft IEMode v5.1
echo      Configurador IE Mode
echo      Clinica San Pablo - Sistemas
echo.
echo   ================================================
echo.

net session >nul 2>&1
if %errorLevel% neq 0 (
    echo [ERROR] Este script requiere permisos de Administrador.
    echo         Click derecho - Ejecutar como administrador.
    echo.
    pause
    exit /b 1
)

echo [INFO] Ejecutando instalacion...
echo.

powershell.exe -NoProfile -NoLogo -ExecutionPolicy Bypass -File "%~dp0Install.ps1"
rem FIX v5.1: se captura el codigo de salida inmediatamente, antes de que
rem cualquier otro comando lo sobrescriba.
set "PS_EXIT=%ERRORLEVEL%"

if "%PS_EXIT%"=="0" (
    echo.
    echo [OK] Instalacion completada exitosamente.
    echo     Los sitios de IQSoft se abriran en modo IE automaticamente.
    echo     Ya NO necesitas agregarlos manualmente cada 30 dias.
) else (
    echo.
    echo [ERROR] La instalacion fallo ^(codigo %PS_EXIT%^). Revisa los mensajes de arriba.
    echo         Log: C:\ProgramData\IQSoft\Logs\IQSoft-IEMode.log
)

echo.
pause
exit /b %PS_EXIT%
