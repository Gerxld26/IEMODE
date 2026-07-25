Set-StrictMode -Version Latest

function Invoke-Validation {
    param($Context)
    $cfg = $Context.Configuration

    Assert-Administrator

    $os = Get-OperatingSystem
    if ($os.ProductType -ne 1) { throw 'Sistema operativo no soportado (se requiere Windows cliente).' }

    $ver = [Version]$os.Version
    if ($ver.Major -lt 10) { throw 'Se requiere Windows 10 o superior.' }

    $null = Get-EdgeExecutable

    if (-not (Test-RegistryAccess -Path $cfg.Edge.PolicyPath)) {
        throw 'No se puede acceder al registro de politicas de Edge.'
    }

    # FIX v5.1: se usa Get-ParentDirectory (no Split-Path) para evitar
    # el AmbiguousParameterSet y rutas con caracteres comodin ([ ] etc.)
    $xmlDir = Get-ParentDirectory -Path $cfg.Edge.SiteListPath
    if ($xmlDir) { Ensure-Directory -Path $xmlDir }

    $logDir = Get-ParentDirectory -Path $cfg.Logging.Path
    if ($logDir) { Ensure-Directory -Path $logDir }

    Write-IELog -Path $cfg.Logging.Path -Message 'Validacion de entorno completada.'
}

function Test-Installation {
    param($Context)
    $cfg = $Context.Configuration
    $errors = @()

    # FIX v5.1: @() fuerza array aunque Sites tenga un solo elemento
    $expectedCount = @($cfg.Sites).Count

    if (-not (Test-Path -LiteralPath $cfg.Edge.SiteListPath)) {
        $errors += 'No se creo el archivo Enterprise Site List.'
    }
    else {
        $content = Get-Content -LiteralPath $cfg.Edge.SiteListPath -Raw -Encoding UTF8
        if (-not (Test-Xml -Xml $content)) {
            $errors += 'El Site List contiene XML invalido.'
        }
        else {
            $xml = [xml]$content
            $siteNodes = @($xml.SelectNodes('//site'))
            if ($siteNodes.Count -ne $expectedCount) {
                $errors += "Se esperaban $expectedCount sitios, se encontraron $($siteNodes.Count)."
            }
        }
    }

    if (-not (Test-EdgePolicies -Context $Context)) {
        $errors += 'Las politicas de Edge no quedaron configuradas correctamente.'
    }

    if ($errors.Count -gt 0) {
        $msg = 'Verificacion fallida: ' + ($errors -join ' | ')
        Write-IELog -Path $cfg.Logging.Path -Level 'WARNING' -Message $msg
        throw $msg
    }

    Write-IELog -Path $cfg.Logging.Path -Message "Verificado: $expectedCount sitios configurados."
}
