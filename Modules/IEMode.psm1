# ============================================================
# IEMode Module - GeralDev
# v5.1 - correcciones de compatibilidad Windows PowerShell 5.1
# ============================================================

Set-StrictMode -Version Latest

# El orden importa: dependencias primero
. "$PSScriptRoot\Logger.ps1"
. "$PSScriptRoot\FileSystem.ps1"
. "$PSScriptRoot\System.ps1"
. "$PSScriptRoot\Configuration.ps1"
. "$PSScriptRoot\Xml.ps1"
. "$PSScriptRoot\Edge.ps1"
. "$PSScriptRoot\Policy.ps1"
. "$PSScriptRoot\SiteList.ps1"
. "$PSScriptRoot\Validation.ps1"

Export-ModuleMember -Function @(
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
)
