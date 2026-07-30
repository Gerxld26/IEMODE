#Requires -Version 5.1
<#
.SYNOPSIS
    Punto de entrada unico de IQSoft IEMode.
.DESCRIPTION
    GeralDev - IQSoft IEMode v5.3
    Menu interactivo: este equipo, un equipo remoto, o despliegue masivo.
.NOTES
    Nada de param() aqui: este script no recibe argumentos.
#>

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module "$PSScriptRoot\Modules\IEMode.psm1" -Force -DisableNameChecking

$script:Root       = $PSScriptRoot
$script:CredSpec = New-SessionCredSpec

# Cargar credencial guardada (cifrada con DPAPI) si existe
$loaded = Import-CredSpecFromDisk -Root $script:Root
if ($loaded) { $script:CredSpec = $loaded }

# ============================================================================
#  Utilidades de menu
# ============================================================================

function Read-MenuChoice {
    param([string]$Prompt = '  Opcion')
    Write-Host ''
    Write-Host ("{0}: " -f $Prompt) -ForegroundColor Cyan -NoNewline
    return (Read-Host).Trim()
}

function Wait-Enter {
    Write-Host ''
    Write-Host '  Presiona ENTER para volver al menu...' -ForegroundColor DarkGray -NoNewline
    $null = Read-Host
}

function Get-CredentialLabel {
    return (Get-CredSpecLabel -Spec $script:CredSpec)
}

function Set-DeployCredential {
    Show-Banner -Subtitle 'Credenciales para despliegue remoto'
    Write-Note 'Se usaran para conectarse a los equipos remotos.'
    Write-Note 'Deben ser administrador en los equipos destino.'
    Write-Note 'Se pueden guardar cifradas en este equipo (DPAPI).'
    Write-Host ''
    Write-Kv 'Actualmente' (Get-CredentialLabel)
    Write-Host ''
    Write-Host '  [1] Admin LOCAL en cada equipo   (ej: .\administrador)' -ForegroundColor White
    Write-Host '      Recomendado si NO usas dominio o tu usuario de dominio' -ForegroundColor DarkGray
    Write-Host '      no es administrador de los equipos.' -ForegroundColor DarkGray
    Write-Host ''
    Write-Host '  [2] Usuario de dominio / explicito  (ej: CLINICA\admin.ti)' -ForegroundColor White
    Write-Host '  [3] Mi sesion actual' -ForegroundColor White
    Write-Host '  [4] Olvidar credencial guardada en este equipo' -ForegroundColor White
    Write-Host '  [0] Cancelar' -ForegroundColor DarkGray

    switch (Read-MenuChoice) {
        '1' {
            Write-Host ''
            Write-Host '  Usuario local [Administrador]: ' -ForegroundColor Cyan -NoNewline
            $u = (Read-Host).Trim()
            if ([string]::IsNullOrWhiteSpace($u)) { $u = 'Administrador' }
            Write-Host '  Contrasena: ' -ForegroundColor Cyan -NoNewline
            $sec = Read-Host -AsSecureString
            if ($sec -and $sec.Length -gt 0) {
                $script:CredSpec = New-LocalCredSpec -User $u -Password $sec
                Write-Ok 'Credencial local configurada' (Get-CredSpecLabel -Spec $script:CredSpec)
                Write-Note ("En cada equipo se usara  <IP>\{0}  automaticamente." -f $script:CredSpec.User)
                Save-DeployCredentialPrompt
            }
            else { Write-Warn2 'No se ingreso contrasena' }
        }
        '2' {
            try {
                $c = Get-Credential -Message 'Usuario de dominio (ej. CLINICA\admin.ti)'
                if ($c) {
                    $script:CredSpec = New-ExplicitCredSpec -Credential $c
                    Write-Ok 'Credencial configurada' $c.UserName
                    Save-DeployCredentialPrompt
                }
            }
            catch { Write-Warn2 'No se ingresaron credenciales' }
        }
        '3' {
            $script:CredSpec = New-SessionCredSpec
            Clear-CredSpecFromDisk -Root $script:Root
            Write-Ok 'Se usara la sesion actual' "$env:USERDOMAIN\$env:USERNAME"
        }
        '4' {
            Clear-CredSpecFromDisk -Root $script:Root
            $script:CredSpec = New-SessionCredSpec
            Write-Ok 'Credencial guardada eliminada' 'Se volvio a la sesion actual.'
        }
    }
    Wait-Enter
}

function Save-DeployCredentialPrompt {
    Write-Host ''
    Write-Host '  Guardar esta credencial en este equipo para no volver a pedirla? [S/N]: ' -ForegroundColor Cyan -NoNewline
    if ((Read-Host).Trim().ToUpper() -eq 'S') {
        try {
            Save-CredSpecToDisk -Spec $script:CredSpec -Root $script:Root
            Write-Ok 'Credencial guardada (cifrada con DPAPI)' 'Solo este usuario, en este equipo, puede descifrarla.'
        }
        catch { Write-Warn2 'No se pudo guardar la credencial' $_.Exception.Message }
    }
}

# ============================================================================
#  Flujos remotos
# ============================================================================

function Invoke-RemoteFlow {
    param(
        [Parameter(Mandatory)][string[]]$Targets,
        [string]$Subtitle,
        [switch]$TestOnly
    )

    Show-Banner -Subtitle $Subtitle

    try {
        $summary = Invoke-IEModeDeployment -Root $script:Root -Targets $Targets `
                                           -CredentialSpec $script:CredSpec -TestOnly:$TestOnly

        Write-Section 'Reportes'
        $rep = New-DeploymentReport -Summary $summary -Root $script:Root
        Write-Ok 'CSV generado'  $rep.Csv
        Write-Ok 'HTML generado' $rep.Html

        $lines = @(
            ''
            ("Equipos procesados : {0}" -f $summary.Total)
            ("Aplicados          : {0}" -f $summary.Ok)
            ("Sin red            : {0}" -f $summary.Offline)
            ("Con error          : {0}" -f $summary.Failed)
            ("Tiempo total       : {0:mm\:ss}" -f $summary.Elapsed)
            ''
            ("Reporte: {0}" -f $rep.Html)
        )

        if ($rep.Pending) {
            $lines += ''
            $lines += 'Se genero Pendientes.txt con los equipos que faltaron.'
            $lines += 'Usa la opcion [3] apuntando a ese archivo para reintentar.'
        }

        $allOk = ($summary.Failed -eq 0 -and $summary.Offline -eq 0)
        Write-Result $allOk $(if ($allOk) { 'DESPLIEGUE COMPLETO' } else { 'DESPLIEGUE PARCIAL' }) $lines

        if ($rep.Html -and -not $TestOnly) {
            Write-Host ''
            Write-Host '  Abrir el reporte HTML ahora? [S/N]: ' -ForegroundColor Cyan -NoNewline
            if ((Read-Host).Trim().ToUpper() -eq 'S') { Start-Process $rep.Html }
        }
    }
    catch {
        Write-Result $false 'EL DESPLIEGUE NO PUDO INICIAR' @('', ("Motivo : {0}" -f $_.Exception.Message))
    }

    Wait-Enter
}

function Invoke-SingleTargetFlow {
    param([switch]$TestOnly)

    Show-Banner -Subtitle 'Aplicar en un equipo remoto'

    Write-Note 'Escribe la IP o el nombre del equipo.'
    Write-Note 'Tambien acepta un rango: 192.168.10.20-45'
    Write-Host ''
    Write-Kv 'Credenciales' (Get-CredentialLabel)
    Write-Host ''
    Write-Host '  Equipo (vacio = cancelar): ' -ForegroundColor Cyan -NoNewline
    $entry = (Read-Host).Trim()

    if ([string]::IsNullOrWhiteSpace($entry)) { return }

    $targets = Get-DeploymentTargets -Lines @($entry)
    if (@($targets).Count -eq 0) {
        Write-Fail 'Entrada no valida' $entry
        Wait-Enter
        return
    }

    if (@($targets).Count -gt 1) {
        Write-Host ''
        Write-Warn2 ("El rango se expande a {0} equipos" -f @($targets).Count)
        Write-Host '  Continuar? [S/N]: ' -ForegroundColor Cyan -NoNewline
        if ((Read-Host).Trim().ToUpper() -ne 'S') { return }
    }

    Invoke-RemoteFlow -Targets $targets -Subtitle 'Aplicar en equipo remoto' -TestOnly:$TestOnly
}

function Invoke-MassFlow {
    param([switch]$TestOnly)

    $default = Join-Path $script:Root 'Targets.txt'
    $pending = Join-Path $script:Root 'Pendientes.txt'

    Show-Banner -Subtitle $(if ($TestOnly) { 'Probar alcance de equipos' } else { 'Despliegue masivo' })

    Write-Host '  Archivo de equipos:' -ForegroundColor White
    Write-Host ''
    Write-Host '   [1] Targets.txt      (lista principal)' -ForegroundColor White
    if (Test-Path -LiteralPath $pending) {
        Write-Host '   [2] Pendientes.txt   (los que fallaron la ultima vez)' -ForegroundColor Yellow
    }
    Write-Host '   [3] Otra ruta' -ForegroundColor White
    Write-Host '   [0] Cancelar' -ForegroundColor DarkGray

    $file = switch (Read-MenuChoice) {
        '1'     { $default }
        '2'     { if (Test-Path -LiteralPath $pending) { $pending } else { $null } }
        '3'     {
                  Write-Host '  Ruta completa: ' -ForegroundColor Cyan -NoNewline
                  (Read-Host).Trim().Trim('"')
                }
        default { $null }
    }

    if (-not $file) { return }

    try {
        $targets = Get-TargetsFromFile -Path $file
    }
    catch {
        Write-Fail 'No se pudo leer el archivo' $_.Exception.Message
        Wait-Enter
        return
    }

    $count = @($targets).Count
    if ($count -eq 0) {
        Write-Fail 'Sin equipos validos' "$file esta vacio o solo tiene comentarios."
        Write-Note 'Edita Targets.txt y agrega las IPs de los equipos.'
        Wait-Enter
        return
    }

    Write-Host ''
    Write-Ok ("{0} equipos detectados" -f $count) $file
    Write-Host ''
    foreach ($t in ($targets | Select-Object -First 10)) { Write-Host ("       {0}" -f $t) -ForegroundColor DarkGray }
    if ($count -gt 10) { Write-Host ("       ... y {0} mas" -f ($count - 10)) -ForegroundColor DarkGray }

    if (-not $TestOnly) {
        Write-Host ''
        Write-Warn2 'Se modificara el registro de todos estos equipos.'
        Write-Host '  Confirmar despliegue? [S/N]: ' -ForegroundColor Cyan -NoNewline
        if ((Read-Host).Trim().ToUpper() -ne 'S') { return }
    }

    Invoke-RemoteFlow -Targets $targets -Subtitle $(if ($TestOnly) { 'Prueba de alcance' } else { 'Despliegue masivo' }) -TestOnly:$TestOnly
}

# ============================================================================
#  Gestion de sitios
# ============================================================================

function Invoke-SitesFlow {

    $configPath = Join-Path $script:Root 'Config.json'

    while ($true) {

        Show-Banner -Subtitle 'Sitios configurados para IE Mode'

        $config = Get-Configuration -Path $configPath
        $sites  = @($config.Sites)

        Write-Section ('Sitios actuales ({0}) - lista version {1}' -f $sites.Count, $config.EnterpriseSiteList.Version)
        $i = 0
        foreach ($s in $sites) {
            $i++
            Write-Host ("    [{0}]  {1,-45} {2}" -f $i, $s.Url, $s.OpenIn) -ForegroundColor White
        }

        Write-Host ''
        Write-Note 'Una entrada host:puerto cubre TODAS sus rutas (/forms, /pls, etc).'
        Write-Host ''
        Write-Host '   [A] Agregar sitio' -ForegroundColor White
        Write-Host '   [Q] Quitar sitio' -ForegroundColor White
        Write-Host '   [0] Volver' -ForegroundColor DarkGray

        $op = (Read-MenuChoice).ToUpper()

        if ($op -eq 'A') {
            Write-Host '  URL (sin http://, ej: sistema.clinica.com:7778): ' -ForegroundColor Cyan -NoNewline
            $url = (Read-Host).Trim()
            if (-not [string]::IsNullOrWhiteSpace($url)) {
                $url = $url -replace '^https?://', '' -replace '/+$', ''
                if ($sites | Where-Object { $_.Url -eq $url }) {
                    Write-Warn2 'Ese sitio ya estaba en la lista' $url
                }
                else {
                    $newList = @($sites) + [PSCustomObject]@{ Url = $url; CompatMode = 'Default'; OpenIn = 'IE11' }
                    Save-SiteConfig -Path $configPath -Config $config -Sites $newList
                    Write-Ok 'Sitio agregado' $url
                }
                Wait-Enter
            }
        }
        elseif ($op -eq 'Q') {
            Write-Host '  Numero del sitio a quitar: ' -ForegroundColor Cyan -NoNewline
            $n = (Read-Host).Trim()
            if ($n -match '^\d+$' -and [int]$n -ge 1 -and [int]$n -le $sites.Count) {
                $target = $sites[[int]$n - 1]
                if ($sites.Count -le 1) {
                    Write-Warn2 'No puedes quedarte sin sitios' 'Agrega otro antes de quitar este.'
                }
                else {
                    $newList = @($sites | Where-Object { $_.Url -ne $target.Url })
                    Save-SiteConfig -Path $configPath -Config $config -Sites $newList
                    Write-Ok 'Sitio eliminado' $target.Url
                }
            }
            else { Write-Fail 'Numero no valido' $n }
            Wait-Enter
        }
        else { return }
    }
}

function Save-SiteConfig {
    param([string]$Path, $Config, $Sites)

    $Config.Sites = @($Sites)
    $Config.EnterpriseSiteList.Version = [int]$Config.EnterpriseSiteList.Version + 1
    ($Config | ConvertTo-Json -Depth 10) | Set-Content -LiteralPath $Path -Encoding UTF8

    Write-Note ("Version de la lista incrementada a {0}." -f $Config.EnterpriseSiteList.Version)
    Write-Note 'Aplica los cambios con la opcion [1] o vuelve a desplegar en masa.'
}

# ============================================================================
#  Menu principal
# ============================================================================

function Show-Menu {

    Show-Banner -Subtitle 'Configurador de IE Mode para Microsoft Edge'

    $admin = $false
    try { $admin = Test-IsAdministrator } catch { }

    Write-Kv 'Equipo'       $env:COMPUTERNAME
    Write-Kv 'Sesion'       "$env:USERDOMAIN\$env:USERNAME"
    Write-Kv 'Elevado'      $(if ($admin) { 'Si' }   else { 'NO - las acciones locales fallaran' }) $(if ($admin) { 'Green' } else { 'Red' })
    Write-Kv 'Credenciales' (Get-CredentialLabel)

    Write-Section 'Aplicar la directiva'
    Write-Host '   [1]  Este equipo                      (instalacion local)'      -ForegroundColor White
    Write-Host '   [2]  Un equipo remoto                 (IP, nombre o rango)'     -ForegroundColor White
    Write-Host '   [3]  Despliegue masivo                (lista Targets.txt)'      -ForegroundColor White

    Write-Section 'Verificar'
    Write-Host '   [4]  Diagnosticar este equipo'                                  -ForegroundColor White
    Write-Host '   [5]  Probar alcance de equipos remotos (no modifica nada)'      -ForegroundColor White

    Write-Section 'Mantenimiento'
    Write-Host '   [6]  Gestionar sitios (ver / agregar / quitar)'                 -ForegroundColor White
    Write-Host '   [7]  Reparar este equipo'                                       -ForegroundColor White
    Write-Host '   [8]  Desinstalar de este equipo'                                -ForegroundColor White
    Write-Host '   [9]  Credenciales de despliegue remoto'                         -ForegroundColor White

    Write-Host ''
    Write-Host '   [0]  Salir'                                                     -ForegroundColor DarkGray

    Show-Watermark
}

# ============================================================================
#  Bucle principal
# ============================================================================

Set-ConsoleWindow -Width 118 -Height 46 -Title 'GeralDev - IQSoft IEMode v5.3'

while ($true) {

    Show-Menu

    switch (Read-MenuChoice) {

        '1' { Invoke-LocalInstall   -Root $script:Root | Out-Null; Wait-Enter }
        '2' { Invoke-SingleTargetFlow }
        '3' { Invoke-MassFlow }
        '4' { Invoke-LocalValidate  -Root $script:Root | Out-Null; Wait-Enter }
        '5' { Invoke-MassFlow -TestOnly }
        '6' { Invoke-SitesFlow }
        '7' { Invoke-LocalRepair    -Root $script:Root | Out-Null; Wait-Enter }

        '8' {
              Show-Banner -Subtitle 'Desinstalar de este equipo'
              Write-Warn2 'Esto revierte la configuracion.' 'Los sitios volveran a caducar cada 30 dias.'
              Write-Host ''
              Write-Host '  Confirmar? [S/N]: ' -ForegroundColor Cyan -NoNewline
              if ((Read-Host).Trim().ToUpper() -eq 'S') {
                  Invoke-LocalUninstall -Root $script:Root | Out-Null
              }
              Wait-Enter
            }

        '9' { Set-DeployCredential }

        '0' {
              Show-Banner -Subtitle 'Hasta luego'
              Show-Watermark
              exit 0
            }

        default {
              Write-Host ''
              Write-Fail 'Opcion no valida'
              Start-Sleep -Milliseconds 900
            }
    }
}
