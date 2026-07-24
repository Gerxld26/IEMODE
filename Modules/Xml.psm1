Set-StrictMode -Version Latest

function New-SiteList {

    [CmdletBinding()]
    param(

        [Parameter(Mandatory)]
        $Configuration

    )

    $writer = New-Object System.Text.StringBuilder

    $null = $writer.AppendLine('<?xml version="1.0" encoding="utf-8"?>')

    $null = $writer.AppendLine(
        "<site-list version=""$($Configuration.EnterpriseSiteList.Version)"">"
    )

    foreach ($site in $Configuration.Sites) {

        $null = $writer.AppendLine(
            "    <site url=""$($site.Url)"">"
        )

        $null = $writer.AppendLine(
            "        <compat-mode>$($site.CompatMode)</compat-mode>"
        )

        $null = $writer.AppendLine(
            "        <open-in>$($site.OpenIn)</open-in>"
        )

        $null = $writer.AppendLine(
            "    </site>"
        )

    }

    $null = $writer.AppendLine('</site-list>')

    return $writer.ToString()

}

function Test-Xml {

    [CmdletBinding()]
    param(

        [Parameter(Mandatory)]
        [string]
        $Xml

    )

    try {

        $null = [xml]$Xml

        return $true

    }

    catch {

        return $false

    }

}

Export-ModuleMember `
-Function `
New-SiteList, `
Test-Xml