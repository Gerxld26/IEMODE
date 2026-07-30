Set-StrictMode -Version Latest

<#
    Actions.ps1 - Acciones LOCALES (este equipo)
    Cada funcion devuelve $true/$false. NUNCA llama a exit: eso permite
    que Start.ps1 las invoque en proceso sin cerrar el menu.
#>

function Get-IEModeConfig {
    param([string]$Root)
    return Get-Configuration -Path (Join-Path $Root 'Config.json')
}

function Invoke-LocalInstall {
    param([string]$Root, [switch]$Quiet)

    $logPath = 'C:\ProgramData\IQSoft\Logs\IQSoft-IEMode.log'
    $total   = 6

    try {
        if (-not $Quiet) { Show-Banner -Subtitle 'Instalacion en este equipo' }

        if (-not $Quiet) { Write-Step 1 $total 'Cargando configuracion' }
        $config = Get-IEModeConfig -Root $Root
        if (-not [string]::IsNullOrWhiteSpace($config.Logging.Path)) { $logPath = $config.Logging.Path }
        $ctx = [PSCustomObject]@{ Configuration = $config }
        if (-not $Quiet) { Write-Ok 'Config.json cargado' ("{0} sitios | lista version {1}" -f @($config.Sites).Count, $config.EnterpriseSiteList.Version) }

        if (-not $Quiet) { Write-Step 2 $total 'Verificando privilegios y entorno' }
        Assert-Administrator
        Invoke-Validation -Context $ctx
        if (-not $Quiet) { Write-Ok 'Entorno valido' ("Edge {0}" -f (Get-EdgeVersion)) }

        if (-not $Quiet) { Write-Step 3 $total 'Generando Enterprise Site List' }
        Sync-SiteList -Context $ctx
        if (-not $Quiet) { Write-Ok 'sites.xml sincronizado' $config.Edge.SiteListPath }

        if (-not $Quiet) { Write-Step 4 $total 'Aplicando directivas de Edge' }
        Sync-Policies -Context $ctx
        if (-not $Quiet) { Write-Ok 'Directivas escritas en HKLM' $config.Edge.PolicyPath }

        if (-not $Quiet) { Write-Step 5 $total 'Reiniciando Microsoft Edge' }
        Restart-Edge
        if (-not $Quiet) { Write-Ok 'Edge notificado' 'Recargara la lista al abrir' }

        if (-not $Quiet) { Write-Step 6 $total 'Verificando resultado' }
        Test-Installation -Context $ctx
        if (-not $Quiet) { Write-Ok 'Verificacion superada' ("{0} sitios activos en modo IE" -f @($config.Sites).Count) }

        Write-IELog -Path $logPath -Message 'Instalacion completada correctamente.'

        if (-not $Quiet) {
            Write-Result $true 'INSTALACION COMPLETADA' @(
                ''
                'Los sitios de IQSoft se abriran en modo IE automaticamente.'
                'Esta configuracion NO caduca.'
                ''
                'Comprobacion en Edge: edge://compat/enterprise'
            )
        }
        return $true
    }
    catch {
        if (-not $Quiet) {
            Write-Result $false 'LA INSTALACION FALLO' @(
                ''
                ("Motivo : {0}" -f $_.Exception.Message)
                ("Origen : {0}:{1}" -f $_.InvocationInfo.ScriptName, $_.InvocationInfo.ScriptLineNumber)
                ("Log    : {0}" -f $logPath)
            )
        }
        else { Write-Host "ERROR: $($_.Exception.Message)" -ForegroundColor Red }
        try { Write-IELog -Path $logPath -Level 'ERROR' -Message $_.Exception.Message } catch { }
        return $false
    }
}

function Invoke-LocalRepair {
    param([string]$Root, [switch]$Quiet)

    $logPath = 'C:\ProgramData\IQSoft\Logs\IQSoft-IEMode.log'

    try {
        if (-not $Quiet) { Show-Banner -Subtitle 'Reparacion de este equipo' }

        $config = Get-IEModeConfig -Root $Root
        if (-not [string]::IsNullOrWhiteSpace($config.Logging.Path)) { $logPath = $config.Logging.Path }
        $ctx = [PSCustomObject]@{ Configuration = $config }

        if (-not $Quiet) { Write-Step 1 4 'Validando entorno' }
        Invoke-Validation -Context $ctx
        if (-not $Quiet) { Write-Ok 'Entorno valido' }

        if (-not $Quiet) { Write-Step 2 4 'Regenerando Enterprise Site List' }
        Sync-SiteList -Context $ctx
        if (-not $Quiet) { Write-Ok 'sites.xml sincronizado' }

        if (-not $Quiet) { Write-Step 3 4 'Reaplicando directivas' }
        Sync-Policies -Context $ctx
        if (-not $Quiet) { Write-Ok 'Directivas reescritas' }

        if (-not $Quiet) { Write-Step 4 4 'Reiniciando Edge' }
        Restart-Edge
        if (-not $Quiet) { Write-Ok 'Edge notificado' }

        Write-IELog -Path $logPath -Message 'Reparacion completada correctamente.'
        if (-not $Quiet) { Write-Result $true 'REPARACION COMPLETADA' @('', 'Verifica con la opcion de diagnostico.') }
        return $true
    }
    catch {
        if (-not $Quiet) { Write-Result $false 'LA REPARACION FALLO' @('', ("Motivo : {0}" -f $_.Exception.Message)) }
        else { Write-Host "ERROR: $($_.Exception.Message)" -ForegroundColor Red }
        try { Write-IELog -Path $logPath -Level 'ERROR' -Message $_.Exception.Message } catch { }
        return $false
    }
}

function Invoke-LocalUninstall {
    param([string]$Root, [switch]$Quiet)

    $logPath = 'C:\ProgramData\IQSoft\Logs\IQSoft-IEMode.log'

    try {
        if (-not $Quiet) { Show-Banner -Subtitle 'Desinstalacion de este equipo' }

        $config = Get-IEModeConfig -Root $Root
        if (-not [string]::IsNullOrWhiteSpace($config.Logging.Path)) { $logPath = $config.Logging.Path }

        if (-not $Quiet) { Write-Step 1 2 'Retirando directivas' }
        Assert-Administrator
        Remove-EdgePolicies -Configuration $config
        if (-not $Quiet) { Write-Ok 'Directivas eliminadas' $config.Edge.PolicyPath }

        if (-not $Quiet) { Write-Step 2 2 'Eliminando Enterprise Site List' }
        if (Test-Path -LiteralPath $config.Edge.SiteListPath) {
            Remove-Item -LiteralPath $config.Edge.SiteListPath -Force
            if (-not $Quiet) { Write-Ok 'Archivo eliminado' $config.Edge.SiteListPath }
        }
        elseif (-not $Quiet) { Write-Note 'El archivo ya no existia.' }

        Write-IELog -Path $logPath -Message 'Desinstalacion completada correctamente.'
        if (-not $Quiet) {
            Write-Result $true 'DESINSTALACION COMPLETADA' @(
                ''
                'Los sitios volveran a depender de la lista manual de Edge,'
                'que caduca a los 30 dias.'
            )
        }
        return $true
    }
    catch {
        if (-not $Quiet) { Write-Result $false 'LA DESINSTALACION FALLO' @('', ("Motivo : {0}" -f $_.Exception.Message)) }
        else { Write-Host "ERROR: $($_.Exception.Message)" -ForegroundColor Red }
        try { Write-IELog -Path $logPath -Level 'ERROR' -Message $_.Exception.Message } catch { }
        return $false
    }
}

function Invoke-LocalValidate {
    param([string]$Root, [switch]$Quiet)

    try {
        if (-not $Quiet) { Show-Banner -Subtitle 'Diagnostico de este equipo' }

        $config  = Get-IEModeConfig -Root $Root
        $pp      = $config.Edge.PolicyPath
        $xmlPath = $config.Edge.SiteListPath
        $ok      = $true

        Write-Section 'Entorno'
        Write-Kv 'Equipo'     $env:COMPUTERNAME
        Write-Kv 'Usuario'    "$env:USERDOMAIN\$env:USERNAME"
        Write-Kv 'PowerShell' ("{0}" -f $PSVersionTable.PSVersion)

        try   { Write-Ok 'Microsoft Edge detectado' ("{0}  -  {1}" -f (Get-EdgeVersion), (Get-EdgeExecutable)) }
        catch { Write-Fail 'Microsoft Edge detectado' $_.Exception.Message; $ok = $false }

        Write-Section 'Directivas de Edge (HKLM)'

        $level = Get-EdgePolicy -Path $pp -Name 'InternetExplorerIntegrationLevel'
        if ($null -ne $level -and [int]$level -eq [int]$config.Edge.IntegrationLevel) {
            Write-Ok 'InternetExplorerIntegrationLevel' ("{0}  (1 = IE Mode)" -f $level)
        }
        else {
            Write-Fail 'InternetExplorerIntegrationLevel' ("Actual: {0} | esperado: {1}" -f $level, $config.Edge.IntegrationLevel)
            $ok = $false
        }

        $expectedUri = Get-SiteListUri -SiteListPath $xmlPath
        $siteListUri = Get-EdgePolicy -Path $pp -Name 'InternetExplorerIntegrationSiteList'
        if ($siteListUri -eq $expectedUri) { Write-Ok 'InternetExplorerIntegrationSiteList' $siteListUri }
        else {
            Write-Fail 'InternetExplorerIntegrationSiteList' ("Actual: {0} | esperado: {1}" -f $siteListUri, $expectedUri)
            $ok = $false
        }

        if (Get-EdgeConfigFlag -Config $config -Name 'ReloadInIEModeAllowed' -Default $false) {
            $reload = Get-EdgePolicy -Path $pp -Name 'InternetExplorerIntegrationReloadInIEModeAllowed'
            if ($null -ne $reload -and [int]$reload -eq 1) {
                Write-Ok 'Recarga en modo IE (Permitir)' 'Desplegable fijado en "Permitir" por directiva.'
            }
            else {
                Write-Fail 'Recarga en modo IE (Permitir)' ("Actual: {0} | esperado: 1" -f $reload)
                $ok = $false
            }
        }

        Write-Section 'Enterprise Site List'

        if (Test-Path -LiteralPath $xmlPath) {
            $content = Get-Content -LiteralPath $xmlPath -Raw -Encoding UTF8
            if (Test-Xml -Xml $content) {
                $xml   = [xml]$content
                $nodes = @($xml.SelectNodes('//site'))
                Write-Ok 'Archivo valido' ("version={0}  |  {1} sitios  |  {2}" -f $xml.'site-list'.version, $nodes.Count, $xmlPath)
                Write-Host ''
                foreach ($n in $nodes) {
                    Write-Host ("       *://{0}/    ->  {1}" -f $n.url, $n.'open-in') -ForegroundColor White
                }
            }
            else { Write-Fail 'Archivo valido' "XML mal formado: $xmlPath"; $ok = $false }
        }
        else { Write-Fail 'Archivo presente' "No existe: $xmlPath"; $ok = $false }

        if ($ok) {
            Write-Result $true 'CONFIGURACION APLICADA CORRECTAMENTE' @(
                ''
                'Confirmacion visual en Edge:'
                '  1. edge://compat/enterprise -> Tipo de lista debe decir "Empresa".'
                '  2. edge://policy            -> las 2 directivas en estado OK.'
                '  3. Abre IQSoft              -> icono de IE en la barra de direcciones.'
                ''
                'La lista de edge://settings/defaultBrowser (la que caduca a 30 dias)'
                'es otra lista. Ya puedes vaciarla.'
            )
        }
        else {
            Write-Result $false 'HAY ELEMENTOS SIN APLICAR' @('', 'Usa la opcion de Reparar para reaplicar todo.')
        }

        return $ok
    }
    catch {
        Write-Result $false 'EL DIAGNOSTICO FALLO' @('', ("Motivo : {0}" -f $_.Exception.Message))
        return $false
    }
}
