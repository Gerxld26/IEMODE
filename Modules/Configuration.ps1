Set-StrictMode -Version Latest

function Get-Configuration {
    param([string]$Path)

    if (-not (Test-Path -LiteralPath $Path)) {
        throw [System.IO.FileNotFoundException]::new('Configuration file not found.', $Path)
    }

    try {
        $configuration = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
    }
    catch {
        throw [System.FormatException]::new('Invalid configuration file.', $_.Exception)
    }

    Test-Configuration -Configuration $configuration
    return $configuration
}

function Test-Configuration {
    param($Configuration)

    if ($null -eq $Configuration.Application) { throw 'Application section is missing.' }
    if ($null -eq $Configuration.Edge) { throw 'Edge section is missing.' }
    if ($null -eq $Configuration.Logging) { throw 'Logging section is missing.' }
    if ($null -eq $Configuration.Sites) { throw 'Sites section is missing.' }
    if ([string]::IsNullOrWhiteSpace($Configuration.Edge.PolicyPath)) { throw 'Edge.PolicyPath is required.' }
    if ([string]::IsNullOrWhiteSpace($Configuration.Edge.SiteListPath)) { throw 'Edge.SiteListPath is required.' }
    if ([string]::IsNullOrWhiteSpace($Configuration.Logging.Path)) { throw 'Logging.Path is required.' }
    # FIX v5.1: @() evita fallo cuando Sites trae un solo elemento
    if (@($Configuration.Sites).Count -eq 0) { throw 'No hay sitios configurados.' }
}
