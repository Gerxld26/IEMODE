Set-StrictMode -Version Latest

function Sync-SiteList {

    [CmdletBinding()]
    param(

        [Parameter(Mandatory)]
        $Context

    )

    $configuration = $Context.Configuration

    $xml = New-SiteList `
        -Configuration $configuration

    if (!(Test-Xml -Xml $xml)) {

        throw [System.FormatException]::new(
            'Generated Enterprise Site List is invalid.'
        )

    }

    $newHash = Get-ContentHash `
        -Content $xml

    $path = $configuration.Edge.SiteListPath

    if (Test-Path -LiteralPath $path) {

        $oldHash = (
            Get-FileHash `
                -LiteralPath $path `
                -Algorithm SHA256
        ).Hash

        if ($oldHash -eq $newHash) {

            Write-Log `
                -Path $configuration.Logging.Path `
                -Message 'Enterprise Site List already synchronized.'

            return

        }

    }

    Write-Utf8File `
        -Path $path `
        -Content $xml

    Write-Log `
        -Path $configuration.Logging.Path `
        -Message 'Enterprise Site List updated.'

}

Export-ModuleMember `
-Function Sync-SiteList