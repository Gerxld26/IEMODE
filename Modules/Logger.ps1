Set-StrictMode -Version Latest

<#
    FIX v5.1
    1. Split-Path -LiteralPath ... -Parent (AmbiguousParameterSet en PS 5.1)
       reemplazado por [System.IO.Path]::GetDirectoryName().
       Ese error se disparaba DENTRO del try, por eso aparecia
       "Could not write to log file" en cada linea de log.
    2. Si la ruta de log no es escribible se cae a %TEMP% en vez de perder el log.
    3. El aviso de fallo se emite una sola vez por sesion, no en cada linea.
#>

$script:IELogFallbackPath = $null
$script:IELogWarned = $false

function Write-IELog {
    param(
        [string]$Path,
        [string]$Message,
        [ValidateSet('INFO', 'WARNING', 'ERROR')]
        [string]$Level = 'INFO'
    )

    $timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $line = "$timestamp [$Level] $Message"

    switch ($Level) {
        'ERROR'   { Write-Host $line -ForegroundColor Red }
        'WARNING' { Write-Host $line -ForegroundColor Yellow }
        default   { Write-Host $line -ForegroundColor Gray }
    }

    if ([string]::IsNullOrWhiteSpace($Path)) { return }

    if (Write-IELogLine -Path $Path -Line $line) { return }

    # Fallback: %TEMP%
    if (-not $script:IELogFallbackPath) {
        $script:IELogFallbackPath = Join-Path $env:TEMP 'IQSoft-IEMode.log'
    }

    if (Write-IELogLine -Path $script:IELogFallbackPath -Line $line) {
        if (-not $script:IELogWarned) {
            Write-Host "WARNING: sin acceso a '$Path'. Log redirigido a: $($script:IELogFallbackPath)" -ForegroundColor Yellow
            $script:IELogWarned = $true
        }
        return
    }

    if (-not $script:IELogWarned) {
        Write-Host "WARNING: no se pudo escribir el archivo de log: $Path" -ForegroundColor Yellow
        $script:IELogWarned = $true
    }
}

function Write-IELogLine {
    param([string]$Path, [string]$Line)

    try {
        $dir = [System.IO.Path]::GetDirectoryName([System.IO.Path]::GetFullPath($Path))

        if (-not [string]::IsNullOrWhiteSpace($dir) -and -not (Test-Path -LiteralPath $dir)) {
            New-Item -ItemType Directory -Path $dir -Force -ErrorAction Stop | Out-Null
        }

        $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
        [System.IO.File]::AppendAllText($Path, "$Line`r`n", $utf8NoBom)
        return $true
    }
    catch {
        return $false
    }
}
