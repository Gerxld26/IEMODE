Set-StrictMode -Version Latest

function Invoke-Validation {

    [CmdletBinding()]
    param(

        [Parameter(Mandatory)]
        $Context

    )

    Assert-Administrator

    $os = Get-OperatingSystem

    if ($os.ProductType -ne 1) {

        throw [System.PlatformNotSupportedException]::new(
            'Unsupported operating system.'
        )

    }

    $version = [Version]$os.Version

    if ($version.Major -lt 10) {

        throw [System.PlatformNotSupportedException]::new(
            'Windows 10 or later is required.'
        )

    }

    $null = Get-EdgeExecutable

    if (!(Test-RegistryAccess -Path $Context.Configuration.Edge.PolicyPath)) {

        throw [System.UnauthorizedAccessException]::new(
            'Unable to access Edge policy registry.'
        )

    }

    $xmlDirectory = Split-Path `
        $Context.Configuration.Edge.SiteListPath `
        -Parent

    if (!(Test-Path $xmlDirectory)) {

        New-Item `
            -ItemType Directory `
            -Path $xmlDirectory `
            -Force | Out-Null

    }

    $logDirectory = Split-Path `
        $Context.Configuration.Logging.Path `
        -Parent

    if (!(Test-Path $logDirectory)) {

        New-Item `
            -ItemType Directory `
            -Path $logDirectory `
            -Force | Out-Null

    }

    Write-Log `
        -Path $Context.Configuration.Logging.Path `
        -Message 'Environment validation completed.'

}

Export-ModuleMember `
-Function Invoke-Validation