# ============================================================
# IEMode Module - GeralDev
# v5.4 - credenciales admin local por-equipo + registro via WMI
# ============================================================

Set-StrictMode -Version Latest

# El orden importa: dependencias primero
. "$PSScriptRoot\UI.ps1"
. "$PSScriptRoot\Logger.ps1"
. "$PSScriptRoot\FileSystem.ps1"
. "$PSScriptRoot\System.ps1"
. "$PSScriptRoot\Configuration.ps1"
. "$PSScriptRoot\Xml.ps1"
. "$PSScriptRoot\Edge.ps1"
. "$PSScriptRoot\Policy.ps1"
. "$PSScriptRoot\SiteList.ps1"
. "$PSScriptRoot\Validation.ps1"
. "$PSScriptRoot\Actions.ps1"
. "$PSScriptRoot\Deploy.ps1"

Export-ModuleMember -Function @(
    # UI
    'Set-ConsoleWindow'
    'Get-BrandArt'
    'Show-Banner'
    'Show-Watermark'
    'Write-Rule'
    'Write-Section'
    'Write-Step'
    'Write-Ok'
    'Write-Fail'
    'Write-Warn2'
    'Write-Note'
    'Write-Kv'
    'Write-Result'
    'Write-Bar'
    # Logger
    'Write-IELog'
    # FileSystem
    'Ensure-Directory'
    'Get-ParentDirectory'
    'Write-Utf8File'
    'Read-Utf8File'
    'Get-ContentHash'
    # System
    'Assert-Administrator'
    'Test-IsAdministrator'
    'Get-OperatingSystem'
    'Get-PowerShellVersion'
    'Test-RegistryAccess'
    # Configuration
    'Get-Configuration'
    'Test-Configuration'
    # Xml
    'New-SiteList'
    'Test-Xml'
    'ConvertTo-XmlSafeText'
    # Edge
    'Get-EdgeExecutable'
    'Stop-Edge'
    'Start-Edge'
    'Restart-Edge'
    'Get-EdgeVersion'
    # Policy
    'Get-EdgePolicy'
    'Set-EdgePolicy'
    'Remove-EdgePolicy'
    'Get-SiteListUri'
    'Sync-Policies'
    'Remove-EdgePolicies'
    'Test-EdgePolicies'
    # SiteList
    'Sync-SiteList'
    # Validation
    'Invoke-Validation'
    'Test-Installation'
    # Actions (locales)
    'Get-IEModeConfig'
    'Invoke-LocalInstall'
    'Invoke-LocalRepair'
    'Invoke-LocalUninstall'
    'Invoke-LocalValidate'
    # Deploy (remoto)
    'New-SessionCredSpec'
    'New-ExplicitCredSpec'
    'New-LocalCredSpec'
    'Get-CredSpecLabel'
    'Resolve-DeployCredential'
    'Expand-TargetLine'
    'Get-DeploymentTargets'
    'Get-TargetsFromFile'
    'Test-Reachable'
    'Test-WinRmAvailable'
    'Invoke-IEModeDeployment'
    'Invoke-WmiServiceDeploy'
    'Test-WmiAccess'
    'New-DeploymentReport'
    'ConvertTo-HtmlText'
    'Save-CredSpecToDisk'
    'Import-CredSpecFromDisk'
    'Clear-CredSpecFromDisk'
    'Get-EdgeConfigFlag'
)
