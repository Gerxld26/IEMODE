Set-StrictMode -Version Latest

$ErrorActionPreference = 'Stop'

Import-Module "$PSScriptRoot\Modules\Configuration.psm1" -Force
Import-Module "$PSScriptRoot\Modules\Logger.psm1" -Force
Import-Module "$PSScriptRoot\Modules\Validation.psm1" -Force
Import-Module "$PSScriptRoot\Modules\SiteList.psm1" -Force
Import-Module "$PSScriptRoot\Modules\Policy.psm1" -Force
Import-Module "$PSScriptRoot\Modules\Edge.psm1" -Force
Import-Module "$PSScriptRoot\Modules\System.psm1" -Force

$config = Get-Configuration `
    -Path "$PSScriptRoot\Config.json"

$Context = [PSCustomObject]@{

    Configuration = $config

}

try {

    Assert-Administrator

    Invoke-Validation `
        -Context $Context

    Sync-SiteList `
        -Context $Context

    Sync-Policies `
        -Context $Context

    Restart-Edge

    Test-Installation `
        -Context $Context

    Write-Log `
        -Path $config.Logging.Path `
        -Message 'Installation completed successfully.'

}
catch {

    Write-Log `
        -Path $config.Logging.Path `
        -Level ERROR `
        -Message $_.Exception.Message

    throw

}