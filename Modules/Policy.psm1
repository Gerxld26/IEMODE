Set-StrictMode -Version Latest

function Get-EdgePolicy {

    [CmdletBinding()]
    param(

        [Parameter(Mandatory)]
        [string]
        $Path,

        [Parameter(Mandatory)]
        [string]
        $Name

    )

    if (!(Test-Path -LiteralPath $Path)) {
        return $null
    }

    $properties = Get-ItemProperty -LiteralPath $Path

    if ($properties.PSObject.Properties.Name -notcontains $Name) {
        return $null
    }

    return $properties.$Name

}

function Set-EdgePolicy {

    [CmdletBinding()]
    param(

        [Parameter(Mandatory)]
        [string]
        $Path,

        [Parameter(Mandatory)]
        [string]
        $Name,

        [Parameter(Mandatory)]
        [ValidateSet(
            'String',
            'ExpandString',
            'DWord',
            'QWord'
        )]
        [string]
        $Type,

        [Parameter(Mandatory)]
        $Value

    )

    if (!(Test-Path -LiteralPath $Path)) {

        New-Item `
            -Path $Path `
            -Force | Out-Null

    }

    New-ItemProperty `
        -Path $Path `
        -Name $Name `
        -PropertyType $Type `
        -Value $Value `
        -Force | Out-Null

}

function Remove-EdgePolicy {

    [CmdletBinding()]
    param(

        [Parameter(Mandatory)]
        [string]
        $Path,

        [Parameter(Mandatory)]
        [string]
        $Name

    )

    if (!(Test-Path -LiteralPath $Path)) {
        return
    }

    if ((Get-ItemProperty $Path).PSObject.Properties.Name -contains $Name) {

        Remove-ItemProperty `
            -Path $Path `
            -Name $Name

    }

}

function Sync-Policies {

    [CmdletBinding()]
    param(

        [Parameter(Mandatory)]
        $Configuration

    )

    $policyPath = $Configuration.Edge.PolicyPath

    Set-EdgePolicy `
        -Path $policyPath `
        -Name 'InternetExplorerIntegrationLevel' `
        -Type DWord `
        -Value $Configuration.Edge.IntegrationLevel

    Set-EdgePolicy `
        -Path $policyPath `
        -Name 'InternetExplorerIntegrationSiteList' `
        -Type String `
        -Value ('file:///' + ($Configuration.Edge.SiteListPath -replace '\\','/'))

}

function Remove-EdgePolicies {

    [CmdletBinding()]
    param(

        [Parameter(Mandatory)]
        $Configuration

    )

    $policyPath = $Configuration.Edge.PolicyPath

    Remove-EdgePolicy `
        -Path $policyPath `
        -Name 'InternetExplorerIntegrationLevel'

    Remove-EdgePolicy `
        -Path $policyPath `
        -Name 'InternetExplorerIntegrationSiteList'

}

function Test-EdgePolicies {

    [CmdletBinding()]
    param(

        [Parameter(Mandatory)]
        $Configuration

    )

    $policyPath = $Configuration.Edge.PolicyPath

    $level = Get-EdgePolicy `
        -Path $policyPath `
        -Name 'InternetExplorerIntegrationLevel'

    $siteList = Get-EdgePolicy `
        -Path $policyPath `
        -Name 'InternetExplorerIntegrationSiteList'

    return (
        $level -eq $Configuration.Edge.IntegrationLevel -and
        $siteList -eq ('file:///' + ($Configuration.Edge.SiteListPath -replace '\\','/'))
    )

}

Export-ModuleMember `
-Function `
Get-EdgePolicy, `
Set-EdgePolicy, `
Sync-Policies, `
Remove-EdgePolicies, `
Test-EdgePolicies