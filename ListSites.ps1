Set-StrictMode -Version Latest

<#
.SYNOPSIS
    Lista todos los sitios configurados para IE Mode.

.EXAMPLE
    .\ListSites.ps1
#>

$ErrorActionPreference = 'Stop'

$configPath = Join-Path $PSScriptRoot 'Config.json'

if (!(Test-Path -LiteralPath $configPath)) {
    Write-Error "Config.json not found at: $configPath"
    return
}

$config = Get-Content -LiteralPath $configPath -Raw -Encoding UTF8 | ConvertFrom-Json

Write-Host ""
Write-Host "IQSoft IEMode - Sites Configuration" -ForegroundColor Cyan
Write-Host "Version: $($config.EnterpriseSiteList.Version)" -ForegroundColor Cyan
Write-Host "Site list path: $($config.Edge.SiteListPath)" -ForegroundColor Cyan
Write-Host ("=" * 70) -ForegroundColor DarkGray
Write-Host ""

if ($config.Sites.Count -eq 0) {
    Write-Host "No sites configured." -ForegroundColor Yellow
    Write-Host "Use .\AddSites.ps1 -Urls 'your.site.com' to add sites." -ForegroundColor Yellow
    return
}

$index = 1

foreach ($site in $config.Sites) {

    Write-Host ("{0,3}. {1}" -f $index, $site.Url) -ForegroundColor White
    Write-Host ("     CompatMode: {0}  |  OpenIn: {1}" -f $site.CompatMode, $site.OpenIn) -ForegroundColor DarkGray
    $index++

}

Write-Host ""
Write-Host "Total: $($config.Sites.Count) sites" -ForegroundColor Green
