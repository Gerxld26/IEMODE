<#
.SYNOPSIS
    Habilita administracion remota con cuentas locales en ESTE equipo.
.DESCRIPTION
    GeralDev - IQSoft IEMode
    Escribe LocalAccountTokenFilterPolicy = 1. Pensado para desplegarse como
    script de INICIO por GPO en los equipos donde el despliegue da
    "Acceso denegado". Requiere ejecutarse como administrador (o SYSTEM via GPO).
.NOTES
    Seguridad: aumenta la superficie Pass-the-Hash. En dominio, preferir cuenta
    de dominio con admin local, o desplegar la directiva IE Mode por GPO.
#>
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$key = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System'
New-ItemProperty -Path $key -Name 'LocalAccountTokenFilterPolicy' -PropertyType DWord -Value 1 -Force | Out-Null

$v = (Get-ItemProperty -Path $key -Name 'LocalAccountTokenFilterPolicy').LocalAccountTokenFilterPolicy
if ([int]$v -eq 1) {
    Write-Host '[OK] Administracion remota con cuentas locales habilitada.' -ForegroundColor Green
    exit 0
}
Write-Host '[ERROR] No se pudo aplicar la politica.' -ForegroundColor Red
exit 1
