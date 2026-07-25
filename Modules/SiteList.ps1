Set-StrictMode -Version Latest

function Sync-SiteList {
    param($Context)
    $cfg = $Context.Configuration

    $xml = New-SiteList -Configuration $cfg

    if (-not (Test-Xml -Xml $xml)) {
        throw [System.FormatException]::new('El Enterprise Site List generado es invalido.')
    }

    $newHash = Get-ContentHash -Content $xml
    $path = $cfg.Edge.SiteListPath

    if (Test-Path -LiteralPath $path) {
        $oldHash = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash
        if ($oldHash -eq $newHash) {
            Write-IELog -Path $cfg.Logging.Path -Message 'Enterprise Site List already synchronized.'
            return
        }
    }

    Write-Utf8File -Path $path -Content $xml
    Write-IELog -Path $cfg.Logging.Path -Message 'Enterprise Site List updated.'
}
