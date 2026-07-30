Set-StrictMode -Version Latest

function Get-EdgeConfigFlag {
    param($Config, [string]$Name, $Default = $false)
    if ($Config.Edge.PSObject.Properties.Name -contains $Name) { return $Config.Edge.$Name }
    return $Default
}

function Get-EdgePolicy {
    param([string]$Path, [string]$Name)
    if (-not (Test-Path -LiteralPath $Path)) { return $null }
    $props = Get-ItemProperty -LiteralPath $Path -ErrorAction SilentlyContinue
    if ($null -eq $props) { return $null }
    if ($props.PSObject.Properties.Name -notcontains $Name) { return $null }
    return $props.$Name
}

function Set-EdgePolicy {
    param([string]$Path, [string]$Name, [string]$Type, $Value)
    if (-not (Test-Path -LiteralPath $Path)) { New-Item -Path $Path -Force | Out-Null }
    New-ItemProperty -Path $Path -Name $Name -PropertyType $Type -Value $Value -Force | Out-Null
}

function Remove-EdgePolicy {
    param([string]$Path, [string]$Name)
    if (-not (Test-Path -LiteralPath $Path)) { return }
    $props = Get-ItemProperty -LiteralPath $Path -ErrorAction SilentlyContinue
    if ($props -and ($props.PSObject.Properties.Name -contains $Name)) {
        Remove-ItemProperty -LiteralPath $Path -Name $Name -ErrorAction SilentlyContinue
    }
}

function Get-SiteListUri {
    param([string]$SiteListPath)
    $full = [System.IO.Path]::GetFullPath($SiteListPath)
    return 'file:///' + ($full -replace '\\', '/')
}

function Sync-Policies {
    param($Context)
    $cfg = $Context.Configuration
    $pp  = $cfg.Edge.PolicyPath

    $siteListUri = Get-SiteListUri -SiteListPath $cfg.Edge.SiteListPath

    Set-EdgePolicy -Path $pp -Name 'InternetExplorerIntegrationLevel'    -Type 'DWord'  -Value ([int]$cfg.Edge.IntegrationLevel)
    Set-EdgePolicy -Path $pp -Name 'InternetExplorerIntegrationSiteList' -Type 'String' -Value $siteListUri

    # "Permitir que los sitios se vuelvan a cargar en modo IE" -> fija el
    # desplegable en "Permitir" y lo bloquea (gestionado por directiva).
    if (Get-EdgeConfigFlag -Config $cfg -Name 'ReloadInIEModeAllowed' -Default $false) {
        Set-EdgePolicy -Path $pp -Name 'InternetExplorerIntegrationReloadInIEModeAllowed' -Type 'DWord' -Value 1
    }

    Write-IELog -Path $cfg.Logging.Path -Message 'Politicas de Edge sincronizadas.'
}

function Remove-EdgePolicies {
    param($Configuration)
    $pp = $Configuration.Edge.PolicyPath
    Remove-EdgePolicy -Path $pp -Name 'InternetExplorerIntegrationLevel'
    Remove-EdgePolicy -Path $pp -Name 'InternetExplorerIntegrationSiteList'
    Remove-EdgePolicy -Path $pp -Name 'InternetExplorerIntegrationReloadInIEModeAllowed'
}

function Test-EdgePolicies {
    param($Context)
    $cfg = $Context.Configuration
    $pp  = $cfg.Edge.PolicyPath

    $expectedUri = Get-SiteListUri -SiteListPath $cfg.Edge.SiteListPath
    $level    = Get-EdgePolicy -Path $pp -Name 'InternetExplorerIntegrationLevel'
    $siteList = Get-EdgePolicy -Path $pp -Name 'InternetExplorerIntegrationSiteList'

    if ($null -eq $level -or $null -eq $siteList) { return $false }
    if ([int]$level -ne [int]$cfg.Edge.IntegrationLevel) { return $false }
    if ($siteList -ne $expectedUri) { return $false }

    if (Get-EdgeConfigFlag -Config $cfg -Name 'ReloadInIEModeAllowed' -Default $false) {
        $reload = Get-EdgePolicy -Path $pp -Name 'InternetExplorerIntegrationReloadInIEModeAllowed'
        if ($null -eq $reload -or [int]$reload -ne 1) { return $false }
    }

    return $true
}
