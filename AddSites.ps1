Set-StrictMode -Version Latest

<#
.SYNOPSIS
    Agrega URLs a la lista de sitios para IE Mode en Edge.

.DESCRIPTION
    Permite agregar uno o mas sitios al Config.json para que se abran
    en modo Internet Explorer dentro de Microsoft Edge.

.PARAMETER Urls
    Una o mas URLs a agregar (sin http/https).
    Ejemplo: "intranet.empresa.com", "erp.empresa.com/legacy"

.PARAMETER CompatMode
    Modo de compatibilidad: Default, IE5, IE7, IE8, IE9, IE10, IE11
    Por defecto: Default

.PARAMETER Apply
    Si se especifica, ejecuta Install.ps1 automaticamente despues de agregar.

.EXAMPLE
    .\AddSites.ps1 -Urls "portal.empresa.com","erp.empresa.com/app"
    .\AddSites.ps1 -Urls "legacy.sistema.com" -CompatMode IE11 -Apply
#>

[CmdletBinding()]
param(

    [Parameter(Mandatory, Position = 0)]
    [string[]]
    $Urls,

    [ValidateSet('Default','IE5','IE7','IE8','IE9','IE10','IE11')]
    [string]
    $CompatMode = 'Default',

    [switch]
    $Apply

)

$ErrorActionPreference = 'Stop'

$configPath = Join-Path $PSScriptRoot 'Config.json'

if (!(Test-Path -LiteralPath $configPath)) {
    Write-Error "Config.json not found at: $configPath"
    return
}

$config = Get-Content -LiteralPath $configPath -Raw -Encoding UTF8 | ConvertFrom-Json

# Ensure Sites is a mutable list
$sitesList = [System.Collections.ArrayList]@()

foreach ($existing in $config.Sites) {
    $null = $sitesList.Add($existing)
}

$added = 0
$skipped = 0

foreach ($url in $Urls) {

    $cleanUrl = $url.Trim() -replace '^https?://','' -replace '/$',''

    if ([string]::IsNullOrWhiteSpace($cleanUrl)) {
        continue
    }

    # Check for duplicates
    $duplicate = $sitesList | Where-Object { $_.Url -eq $cleanUrl }

    if ($duplicate) {
        Write-Warning "URL already exists, skipping: $cleanUrl"
        $skipped++
        continue
    }

    $site = [PSCustomObject]@{
        Url        = $cleanUrl
        CompatMode = $CompatMode
        OpenIn     = 'IE11'
    }

    $null = $sitesList.Add($site)
    Write-Host "[+] Added: $cleanUrl (CompatMode: $CompatMode)" -ForegroundColor Green
    $added++

}

# Replace Sites array
$config.Sites = $sitesList.ToArray()

# Update version
$config.EnterpriseSiteList.Version = $config.EnterpriseSiteList.Version + 1

# Save
$json = $config | ConvertTo-Json -Depth 10

[System.IO.File]::WriteAllText(
    $configPath,
    $json,
    [System.Text.UTF8Encoding]::new($false)
)

Write-Host ""
Write-Host "Result: $added added, $skipped skipped. Total sites: $($config.Sites.Count)" -ForegroundColor Cyan
Write-Host "Site list version: $($config.EnterpriseSiteList.Version)" -ForegroundColor Cyan

if ($Apply) {

    Write-Host ""
    Write-Host "Applying changes..." -ForegroundColor Yellow
    & "$PSScriptRoot\Install.ps1"

}
else {

    Write-Host ""
    Write-Host "Run .\Install.ps1 as Administrator to apply changes." -ForegroundColor Yellow

}
