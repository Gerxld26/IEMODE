Set-StrictMode -Version Latest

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

    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -Path $Path -Force | Out-Null
    }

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
    # FIX v5.1: se normaliza la ruta antes de armar el file:/// URI
    $full = [System.IO.Path]::GetFullPath($SiteListPath)
    return 'file:///' + ($full -replace '\\', '/')
}

function Sync-Policies {
    param($Context)
    $cfg = $Context.Configuration
    $pp  = $cfg.Edge.PolicyPath

    $siteListUri = Get-SiteListUri -SiteListPath $cfg.Edge.SiteListPath

    Set-EdgePolicy -Path $pp -Name 'InternetExplorerIntegrationLevel' -Type 'DWord' -Value ([int]$cfg.Edge.IntegrationLevel)
    Set-EdgePolicy -Path $pp -Name 'InternetExplorerIntegrationSiteList' -Type 'String' -Value $siteListUri

    Write-IELog -Path $cfg.Logging.Path -Message 'Politicas de Edge sincronizadas.'
}

function Remove-EdgePolicies {
    param($Configuration)
    $pp = $Configuration.Edge.PolicyPath

    Remove-EdgePolicy -Path $pp -Name 'InternetExplorerIntegrationLevel'
    Remove-EdgePolicy -Path $pp -Name 'InternetExplorerIntegrationSiteList'
}

function Test-EdgePolicies {
    param($Context)
    $cfg = $Context.Configuration
    $pp  = $cfg.Edge.PolicyPath

    $expectedUri = Get-SiteListUri -SiteListPath $cfg.Edge.SiteListPath

    $level    = Get-EdgePolicy -Path $pp -Name 'InternetExplorerIntegrationLevel'
    $siteList = Get-EdgePolicy -Path $pp -Name 'InternetExplorerIntegrationSiteList'

    if ($null -eq $level -or $null -eq $siteList) { return $false }

    return (([int]$level -eq [int]$cfg.Edge.IntegrationLevel) -and ($siteList -eq $expectedUri))
}
