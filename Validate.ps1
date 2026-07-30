<#
.SYNOPSIS
    Diagnostico de la configuracion de IE Mode en ESTE equipo.
.DESCRIPTION
    La lista de edge://settings/defaultBrowser es la lista MANUAL del usuario
    y caduca a los 30 dias. Este paquete usa la Enterprise Site List por
    directiva, que no caduca y no se muestra en esa pantalla.
    La comprobacion real esta en edge://compat/enterprise.
#>
[CmdletBinding()]
param([switch]$Quiet)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module "$PSScriptRoot\Modules\IEMode.psm1" -Force -DisableNameChecking

if (-not $Quiet) { Set-ConsoleWindow -Width 110 -Height 42 -Title 'GeralDev - IQSoft IEMode - Diagnostico' }

$ok = Invoke-LocalValidate -Root $PSScriptRoot -Quiet:$Quiet
if (-not $Quiet) { Show-Watermark }

exit $(if ($ok) { 0 } else { 1 })
