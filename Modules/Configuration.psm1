Set-StrictMode -Version Latest

function Get-Configuration {

    [CmdletBinding()]
    param(

        [Parameter(Mandatory)]
        [string]
        $Path

    )

    if (!(Test-Path -LiteralPath $Path)) {

        throw [System.IO.FileNotFoundException]::new(
            'Configuration file not found.',
            $Path
        )

    }

    try {

        $configuration = Get-Content `
            -LiteralPath $Path `
            -Raw `
            -Encoding UTF8 |
            ConvertFrom-Json

    }
    catch {

        throw [System.FormatException]::new(
            'Invalid configuration file.',
            $_.Exception
        )

    }

    Test-Configuration `
        -Configuration $configuration

    return $configuration

}

function Test-Configuration {

    [CmdletBinding()]
    param(

        [Parameter(Mandatory)]
        $Configuration

    )

    if ($null -eq $Configuration.Application) {

        throw [System.InvalidOperationException]::new(
            'Application section is missing.'
        )

    }

    if ($null -eq $Configuration.Edge) {

        throw [System.InvalidOperationException]::new(
            'Edge section is missing.'
        )

    }

    if ($null -eq $Configuration.Logging) {

        throw [System.InvalidOperationException]::new(
            'Logging section is missing.'
        )

    }

    if ($null -eq $Configuration.Sites) {

        throw [System.InvalidOperationException]::new(
            'Sites section is missing.'
        )

    }

    if ([string]::IsNullOrWhiteSpace($Configuration.Edge.PolicyPath)) {

        throw [System.ArgumentException]::new(
            'Edge.PolicyPath is required.'
        )

    }

    if ([string]::IsNullOrWhiteSpace($Configuration.Edge.SiteListPath)) {

        throw [System.ArgumentException]::new(
            'Edge.SiteListPath is required.'
        )

    }

    if ([string]::IsNullOrWhiteSpace($Configuration.Logging.Path)) {

        throw [System.ArgumentException]::new(
            'Logging.Path is required.'
        )

    }

    if ($Configuration.Sites.Count -eq 0) {

        throw [System.InvalidOperationException]::new(
            'No sites configured.'
        )

    }

}

Export-ModuleMember -Function Get-Configuration