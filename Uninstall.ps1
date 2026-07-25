Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$logPath = 'C:\ProgramData\IQSoft\Logs\IQSoft-IEMode.log'

try {

    Import-Module "$PSScriptRoot\Modules\IEMode.psm1" -Force -DisableNameChecking

    $config = Get-Configuration -Path "$PSScriptRoot\Config.json"
    if (-not [string]::IsNullOrWhiteSpace($config.Logging.Path)) {
        $logPath = $config.Logging.Path
    }

    Assert-Administrator
    Remove-EdgePolicies -Configuration $config

    if (Test-Path -LiteralPath $config.Edge.SiteListPath) {
        Remove-Item -LiteralPath $config.Edge.SiteListPath -Force
    }

    Write-IELog -Path $logPath -Message 'Desinstalacion completada correctamente.'
    exit 0

}
catch {

    Write-Host "ERROR: $($_.Exception.Message)" -ForegroundColor Red
    try { Write-IELog -Path $logPath -Level 'ERROR' -Message $_.Exception.Message } catch { }
    exit 1

}
