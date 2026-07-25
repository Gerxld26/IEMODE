Set-StrictMode -Version Latest

<#
.SYNOPSIS
    Elimina URLs de la lista de sitios IE Mode.

.PARAMETER Urls
    Una o mas URLs a eliminar.

.PARAMETER Apply
    Si se especifica, ejecuta Install.ps1 automaticamente.

.EXAMPLE
    .\RemoveSites.ps1 -Urls "legacy.empresa.com"
    .\RemoveSites.ps1 -Urls "portal.empresa.com","erp.empresa.com" -Apply
#>

[CmdletBinding()]
param(

    [Parameter(Mandatory, Position = 0)]
    [string[]]
    $Urls,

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

$sitesList = [System.Collections.ArrayList]@()

foreach ($existing in $config.Sites) {
    $null = $sitesList.Add($existing)
}

$removed = 0

foreach ($url in $Urls) {

    $cleanUrl = $url.Trim() -replace '^https?://','' -replace '/$',''

    $match = $sitesList | Where-Object { $_.Url -eq $cleanUrl }

    if ($match) {
        $sitesList.Remove($match)
        Write-Host "[-] Removed: $cleanUrl" -ForegroundColor Red
        $removed++
    }
    else {
        Write-Warning "URL not found: $cleanUrl"
    }

}

$config.Sites = $sitesList.ToArray()
$config.EnterpriseSiteList.Version = $config.EnterpriseSiteList.Version + 1

$json = $config | ConvertTo-Json -Depth 10

[System.IO.File]::WriteAllText(
    $configPath,
    $json,
    [System.Text.UTF8Encoding]::new($false)
)

Write-Host ""
Write-Host "Result: $removed removed. Total sites: $($config.Sites.Count)" -ForegroundColor Cyan

if ($Apply) {
    Write-Host ""
    Write-Host "Applying changes..." -ForegroundColor Yellow
    & "$PSScriptRoot\Install.ps1"
}
else {
    Write-Host ""
    Write-Host "Run .\Install.ps1 as Administrator to apply changes." -ForegroundColor Yellow
}
