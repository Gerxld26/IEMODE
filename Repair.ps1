Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$logPath = 'C:\ProgramData\IQSoft\Logs\IQSoft-IEMode.log'

try {

    Import-Module "$PSScriptRoot\Modules\IEMode.psm1" -Force -DisableNameChecking

    $config = Get-Configuration -Path "$PSScriptRoot\Config.json"
    if (-not [string]::IsNullOrWhiteSpace($config.Logging.Path)) {
        $logPath = $config.Logging.Path
    }

    $Context = [PSCustomObject]@{ Configuration = $config }

    Invoke-Validation -Context $Context
    Sync-SiteList     -Context $Context
    Sync-Policies     -Context $Context
    Restart-Edge

    Write-IELog -Path $logPath -Message 'Reparacion completada correctamente.'
    exit 0

}
catch {

    Write-Host "ERROR: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host "LINE:  $($_.InvocationInfo.ScriptName):$($_.InvocationInfo.ScriptLineNumber)" -ForegroundColor Red
    try { Write-IELog -Path $logPath -Level 'ERROR' -Message $_.Exception.Message } catch { }
    exit 1

}
