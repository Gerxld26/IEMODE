Set-StrictMode -Version Latest

function ConvertTo-XmlSafeText {
    param([string]$Text)
    if ($null -eq $Text) { return '' }
    # FIX v5.1: escapa & < > " ' -> una URL con "&" rompia el XML generado
    return [System.Security.SecurityElement]::Escape($Text)
}

function New-SiteList {
    param($Configuration)

    $version = $Configuration.EnterpriseSiteList.Version

    $writer = New-Object System.Text.StringBuilder
    $null = $writer.AppendLine('<?xml version="1.0" encoding="utf-8"?>')
    $null = $writer.AppendLine("<site-list version=""$version"">")

    foreach ($site in @($Configuration.Sites)) {

        $url = ConvertTo-XmlSafeText -Text $site.Url
        if ([string]::IsNullOrWhiteSpace($url)) { continue }

        $compat = ConvertTo-XmlSafeText -Text $site.CompatMode
        $openIn = ConvertTo-XmlSafeText -Text $site.OpenIn

        if ([string]::IsNullOrWhiteSpace($compat)) { $compat = 'Default' }
        if ([string]::IsNullOrWhiteSpace($openIn)) { $openIn = 'IE11' }

        $null = $writer.AppendLine("    <site url=""$url"">")
        $null = $writer.AppendLine("        <compat-mode>$compat</compat-mode>")
        $null = $writer.AppendLine("        <open-in>$openIn</open-in>")
        $null = $writer.AppendLine("    </site>")
    }

    $null = $writer.AppendLine('</site-list>')
    return $writer.ToString()
}

function Test-Xml {
    param([string]$Xml)
    try {
        $null = [xml]$Xml
        return $true
    }
    catch {
        return $false
    }
}
