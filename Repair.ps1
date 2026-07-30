<#
.SYNOPSIS
    Reaplica la directiva de IE Mode en ESTE equipo.
.PARAMETER Quiet
    Sin banner ni pausas. Ideal para tarea programada al inicio.
#>
[CmdletBinding()]
param([switch]$Quiet)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module "$PSScriptRoot\Modules\IEMode.psm1" -Force -DisableNameChecking

if (-not $Quiet) { Set-ConsoleWindow -Width 110 -Height 42 -Title 'GeralDev - IQSoft IEMode - Reparacion' }

$ok = Invoke-LocalRepair -Root $PSScriptRoot -Quiet:$Quiet
if (-not $Quiet) { Show-Watermark }

exit $(if ($ok) { 0 } else { 1 })
