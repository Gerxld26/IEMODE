Set-StrictMode -Version Latest

$ErrorActionPreference = 'Stop'

Import-Module "$PSScriptRoot\Modules\Configuration.psm1" -Force
Import-Module "$PSScriptRoot\Modules\Logger.psm1" -Force
Import-Module "$PSScriptRoot\Modules\Policy.psm1" -Force

$config = Get-Configuration -Path "$PSScriptRoot\Config.json"

try {

    Remove-EdgePolicies -Configuration $config

    if (Test-Path $config.Edge.SiteListPath) {

        Remove-Item `
            -LiteralPath $config.Edge.SiteListPath `
            -Force

    }

    Write-Log `
        -Path $config.Logging.Path `
        -Message 'Uninstallation completed successfully.'

}
catch {

    Write-Log `
        -Path $config.Logging.Path `
        -Level ERROR `
        -Message $_.Exception.Message

    throw

}