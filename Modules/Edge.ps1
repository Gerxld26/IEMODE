Set-StrictMode -Version Latest

function Get-EdgeExecutable {
    $paths = @(
        "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe",
        "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe",
        "$env:LocalAppData\Microsoft\Edge\Application\msedge.exe",
        "C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe",
        "C:\Program Files\Microsoft\Edge\Application\msedge.exe"
    )

    foreach ($p in $paths) {
        if (-not [string]::IsNullOrWhiteSpace($p) -and (Test-Path -LiteralPath $p)) { return $p }
    }

    # FIX v5.1: acceso seguro a la propiedad "(default)" bajo Set-StrictMode
    try {
        $key = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\msedge.exe'
        if (Test-Path -LiteralPath $key) {
            $reg = Get-ItemProperty -LiteralPath $key -ErrorAction SilentlyContinue
            if ($reg -and ($reg.PSObject.Properties.Name -contains '(default)')) {
                $candidate = $reg.'(default)'
                if (-not [string]::IsNullOrWhiteSpace($candidate) -and (Test-Path -LiteralPath $candidate)) {
                    return $candidate
                }
            }
        }
    }
    catch { }

    throw [System.IO.FileNotFoundException]::new('No se encontro Microsoft Edge.')
}

function Stop-Edge {
    Get-Process -Name msedge -ErrorAction SilentlyContinue |
        Stop-Process -Force -ErrorAction SilentlyContinue
}

function Start-Edge {
    <#
        FIX v5.1
        El instalador corre elevado. Start-Process directo lanzaba Edge
        con token de Administrador (Edge lo bloquea / abre otro perfil).
        Se lanza a traves de explorer.exe, que corre en integridad media,
        de modo que Edge arranca con la sesion normal del usuario.
    #>
    $exe = Get-EdgeExecutable
    try {
        Start-Process -FilePath 'explorer.exe' -ArgumentList "`"$exe`"" -ErrorAction Stop
    }
    catch {
        Start-Process -FilePath $exe -ErrorAction SilentlyContinue
    }
}

function Restart-Edge {
    <#
        FIX v5.1: reiniciar el navegador es cosmetico. Si falla NO debe
        tumbar la instalacion (antes cualquier error aqui abortaba todo).
    #>
    param([switch]$NoStart)

    try {
        $running = @(Get-Process -Name msedge -ErrorAction SilentlyContinue)

        if ($running.Count -gt 0) {
            Stop-Edge
            Start-Sleep -Seconds 2
        }

        if (-not $NoStart -and $running.Count -gt 0) {
            Start-Edge
        }
    }
    catch {
        Write-Host "AVISO: no se pudo reiniciar Edge automaticamente ($($_.Exception.Message)). Cierralo y abrelo manualmente." -ForegroundColor Yellow
    }
}

function Get-EdgeVersion {
    return (Get-Item -LiteralPath (Get-EdgeExecutable)).VersionInfo.ProductVersion
}
