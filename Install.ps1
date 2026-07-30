<#
.SYNOPSIS
    Aplica IE Mode en Microsoft Edge por directiva, en ESTE equipo.
.PARAMETER Quiet
    Sin banner ni pausas. Para tareas programadas y despliegue.
.NOTES
    REGLA DE POWERSHELL: param() debe ser la PRIMERA instruccion ejecutable
    del script. Solo pueden precederlo comentarios. Poner Set-StrictMode
    antes provoca "Atributo 'CmdletBinding' inesperado".
#>
[CmdletBinding()]
param([switch]$Quiet)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module "$PSScriptRoot\Modules\IEMode.psm1" -Force -DisableNameChecking

if (-not $Quiet) { Set-ConsoleWindow -Width 110 -Height 42 -Title 'GeralDev - IQSoft IEMode - Instalacion' }

$ok = Invoke-LocalInstall -Root $PSScriptRoot -Quiet:$Quiet
if (-not $Quiet) { Show-Watermark }

exit $(if ($ok) { 0 } else { 1 })
