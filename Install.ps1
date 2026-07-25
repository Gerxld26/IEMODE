Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

<#
    FIX v5.1
    - Get-Configuration se movio DENTRO del try. Antes, si Config.json
      faltaba o era invalido, el error salia crudo y $config quedaba
      indefinido, rompiendo el bloque catch bajo Set-StrictMode.
    - $logPath tiene un valor por defecto para poder registrar fallos
      ocurridos antes de leer la configuracion.
#>

$logPath = 'C:\ProgramData\IQSoft\Logs\IQSoft-IEMode.log'
$config  = $null

try {

    Import-Module "$PSScriptRoot\Modules\IEMode.psm1" -Force -DisableNameChecking

    $config = Get-Configuration -Path "$PSScriptRoot\Config.json"
    if (-not [string]::IsNullOrWhiteSpace($config.Logging.Path)) {
        $logPath = $config.Logging.Path
    }

    $Context = [PSCustomObject]@{ Configuration = $config }

    Assert-Administrator
    Invoke-Validation   -Context $Context
    Sync-SiteList       -Context $Context
    Sync-Policies       -Context $Context
    Restart-Edge
    Test-Installation   -Context $Context

    Write-IELog -Path $logPath -Message 'Instalacion completada correctamente.'
    exit 0

}
catch {

    Write-Host ""
    Write-Host "ERROR: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host "LINE:  $($_.InvocationInfo.ScriptName):$($_.InvocationInfo.ScriptLineNumber)" -ForegroundColor Red
    Write-Host ""

    try { Write-IELog -Path $logPath -Level 'ERROR' -Message $_.Exception.Message } catch { }

    exit 1

}
