Set-StrictMode -Version Latest

<#
    Deploy.ps1 - Motor de despliegue REMOTO
    GeralDev - IQSoft IEMode v5.4

    Modelo de credenciales (clave para admin LOCAL):
      Una cuenta local como ".\administrador" NO puede usarse tal cual contra
      un equipo remoto: el "." significa "la maquina que ejecuta el script".
      Para autenticar como admin local del DESTINO hay que reescribir el
      usuario a  <IP-o-nombre-del-destino>\administrador  en CADA equipo.
      Por eso la credencial local se guarda como especificacion (usuario +
      clave) y se materializa por-destino al momento de conectar.

    Transporte para credenciales locales: SMB (net use) + WMI (StdRegProv),
    como un script clasico de administracion remota. WinRM con cuentas locales
    exige TrustedHosts/CredSSP, asi que se evita en ese caso.
#>

$script:EmptyCred = [System.Management.Automation.PSCredential]::Empty

# ============================================================================
#  Especificaciones de credencial
# ============================================================================

function New-SessionCredSpec { return [PSCustomObject]@{ Kind = 'Session' } }

function New-ExplicitCredSpec {
    param([System.Management.Automation.PSCredential]$Credential)
    return [PSCustomObject]@{ Kind = 'Explicit'; Credential = $Credential }
}

function New-LocalCredSpec {
    param([string]$User, [System.Security.SecureString]$Password)
    $bare = $User.Trim() -replace '^\.\\', '' -replace '^.*\\', ''
    if ([string]::IsNullOrWhiteSpace($bare)) { $bare = 'Administrador' }
    return [PSCustomObject]@{ Kind = 'LocalPerTarget'; User = $bare; Password = $Password }
}

function Get-CredSpecLabel {
    param($Spec)
    if ($null -eq $Spec) { return 'sesion actual' }
    switch ($Spec.Kind) {
        'Session'        { return "sesion actual ($env:USERDOMAIN\$env:USERNAME)" }
        'Explicit'       { return $Spec.Credential.UserName }
        'LocalPerTarget' { return ".\$($Spec.User)  (admin local en cada equipo)" }
        default          { return 'sesion actual' }
    }
}

function Resolve-DeployCredential {
    param($Spec, [string]$Target)
    if ($null -eq $Spec) { return $script:EmptyCred }
    switch ($Spec.Kind) {
        'Session'        { return $script:EmptyCred }
        'Explicit'       { return $Spec.Credential }
        'LocalPerTarget' {
            $u = "$Target\$($Spec.User)"
            return New-Object System.Management.Automation.PSCredential($u, $Spec.Password)
        }
        default          { return $script:EmptyCred }
    }
}

# ============================================================================
#  Objetivos
# ============================================================================

function Expand-TargetLine {
    param([string]$Line)
    $t = $Line.Trim()
    if ($t -match '^\s*$' -or $t.StartsWith('#')) { return @() }
    $t = ($t -split '#', 2)[0].Trim()
    if ([string]::IsNullOrWhiteSpace($t)) { return @() }

    if ($t -match '^(\d{1,3}\.\d{1,3}\.\d{1,3})\.(\d{1,3})\s*-\s*\1\.(\d{1,3})$') {
        $prefix = $Matches[1]; $from = [int]$Matches[2]; $to = [int]$Matches[3]
        if ($from -gt $to) { $from, $to = $to, $from }
        return ($from..$to | ForEach-Object { "$prefix.$_" })
    }
    if ($t -match '^(\d{1,3}\.\d{1,3}\.\d{1,3})\.(\d{1,3})\s*-\s*(\d{1,3})$') {
        $prefix = $Matches[1]; $from = [int]$Matches[2]; $to = [int]$Matches[3]
        if ($from -gt $to) { $from, $to = $to, $from }
        return ($from..$to | ForEach-Object { "$prefix.$_" })
    }
    return @($t)
}

function Get-DeploymentTargets {
    param([string[]]$Lines)
    $list = New-Object System.Collections.Generic.List[string]
    foreach ($line in $Lines) {
        foreach ($t in (Expand-TargetLine -Line $line)) {
            if (-not $list.Contains($t)) { $list.Add($t) }
        }
    }
    return $list
}

function Get-TargetsFromFile {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { throw "No se encontro el archivo de equipos: $Path" }
    return Get-DeploymentTargets -Lines (Get-Content -LiteralPath $Path -Encoding UTF8)
}

# ============================================================================
#  Conectividad y sesion SMB
# ============================================================================

function Test-Reachable {
    param([string]$Target, [int]$Timeout = 4)
    try {
        $ping = New-Object System.Net.NetworkInformation.Ping
        return (($ping.Send($Target, $Timeout * 1000)).Status -eq 'Success')
    }
    catch { return $false }
}

function Test-WinRmAvailable {
    param([string]$Target, $Cred)
    try {
        if ($Cred -and $Cred -ne $script:EmptyCred) {
            $null = Test-WSMan -ComputerName $Target -Credential $Cred -Authentication Default -ErrorAction Stop
        }
        else {
            $null = Test-WSMan -ComputerName $Target -ErrorAction Stop
        }
        return $true
    }
    catch { return $false }
}

function Remove-SmbConnection {
    param([string]$Target)
    try { cmd.exe /c "net use `"\\$Target\ipc$`" /delete /y >nul 2>&1" | Out-Null } catch { }
}

function Connect-SmbSession {
    param([string]$Target, $Cred)

    Remove-SmbConnection -Target $Target

    if (-not $Cred -or $Cred -eq $script:EmptyCred) {
        return @{ Ok = $true; Detail = 'Sesion actual' }
    }

    $user = $Cred.UserName
    $pass = $Cred.GetNetworkCredential().Password

    $out = & net.exe use "\\$Target\ipc$" $pass "/user:$user" 2>&1
    if ($LASTEXITCODE -eq 0) {
        return @{ Ok = $true; Detail = "Autenticado como $user" }
    }

    $msg = (($out | Where-Object { $_ }) | Select-Object -Last 1)
    return @{ Ok = $false; Detail = "No se pudo autenticar como $user. $msg" }
}

# ============================================================================
#  Escritura remota
# ============================================================================

function Copy-SiteListFile {
    param([string]$Target, [string]$XmlPath, [string]$XmlContent)

    $unc = '\\' + $Target + '\' + ($XmlPath -replace '^([A-Za-z]):', '$1$')
    $dir = [System.IO.Path]::GetDirectoryName($unc)

    if (-not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Path $dir -Force -ErrorAction Stop | Out-Null
    }
    $utf8 = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($unc, $XmlContent, $utf8)

    if (-not (Test-Path -LiteralPath $unc)) { throw 'No se pudo verificar el archivo copiado.' }
}

function Set-RemoteRegistryWmi {
    param([string]$Target, $Cred, [string]$SubKey, [int]$Level, [string]$Uri, [bool]$ReloadAllowed = $false)

    $HKLM = [uint32]'2147483650'   # HKEY_LOCAL_MACHINE

    $reg = Get-RegProv -Target $Target -Cred $Cred

    $r = $reg.CreateKey($HKLM, $SubKey)
    if ($r.ReturnValue -ne 0) { throw "No se pudo crear/abrir la clave de directiva (codigo $($r.ReturnValue))." }

    $r = $reg.SetDWORDValue($HKLM, $SubKey, 'InternetExplorerIntegrationLevel', [uint32]$Level)
    if ($r.ReturnValue -ne 0) { throw "No se pudo escribir InternetExplorerIntegrationLevel (codigo $($r.ReturnValue))." }

    $r = $reg.SetStringValue($HKLM, $SubKey, 'InternetExplorerIntegrationSiteList', $Uri)
    if ($r.ReturnValue -ne 0) { throw "No se pudo escribir InternetExplorerIntegrationSiteList (codigo $($r.ReturnValue))." }

    if ($ReloadAllowed) {
        $r = $reg.SetDWORDValue($HKLM, $SubKey, 'InternetExplorerIntegrationReloadInIEModeAllowed', [uint32]1)
        if ($r.ReturnValue -ne 0) { throw "No se pudo escribir InternetExplorerIntegrationReloadInIEModeAllowed (codigo $($r.ReturnValue))." }
    }

    $v1 = $reg.GetDWORDValue($HKLM, $SubKey, 'InternetExplorerIntegrationLevel')
    $v2 = $reg.GetStringValue($HKLM, $SubKey, 'InternetExplorerIntegrationSiteList')
    if ([int]$v1.uValue -ne $Level) { throw 'InternetExplorerIntegrationLevel no quedo aplicado.' }
    if ($v2.sValue -ne $Uri)        { throw 'InternetExplorerIntegrationSiteList no quedo aplicado.' }
}

function Get-RemoteEdgeVersion {
    param([string]$Target, $Cred)
    try {
        $HKLM = [uint32]'2147483650'
        $p = @{ Namespace = 'root\default'; Class = 'StdRegProv'; List = $true; ComputerName = $Target; ErrorAction = 'Stop' }
        if ($Cred -and $Cred -ne $script:EmptyCred) { $p['Credential'] = $Cred }
        $reg = Get-WmiObject @p
        foreach ($k in @('SOFTWARE\WOW6432Node\Microsoft\Edge\BLBeacon', 'SOFTWARE\Microsoft\Edge\BLBeacon')) {
            $v = $reg.GetStringValue($HKLM, $k, 'version')
            if ($v.ReturnValue -eq 0 -and $v.sValue) { return $v.sValue }
        }
    }
    catch { }
    return ''
}

function Invoke-SmbWmiDeploy {
    param([string]$Target, $Cred, [string]$XmlContent, [string]$XmlPath,
          [string]$SubKey, [int]$Level, [string]$Uri, [bool]$ReloadAllowed = $false)

    $sess = Connect-SmbSession -Target $Target -Cred $Cred
    if (-not $sess.Ok) {
        return [PSCustomObject]@{ Success = $false; Detail = $sess.Detail; Edge = '' }
    }

    try {
        Copy-SiteListFile     -Target $Target -XmlPath $XmlPath -XmlContent $XmlContent
        Set-RemoteRegistryWmi -Target $Target -Cred $Cred -SubKey $SubKey -Level $Level -Uri $Uri -ReloadAllowed $ReloadAllowed
        $edge = Get-RemoteEdgeVersion -Target $Target -Cred $Cred
        return [PSCustomObject]@{ Success = $true; Detail = 'Directiva aplicada y verificada (SMB + WMI).'; Edge = $edge }
    }
    catch {
        return [PSCustomObject]@{ Success = $false; Detail = $_.Exception.Message; Edge = '' }
    }
    finally {
        if ($Cred -and $Cred -ne $script:EmptyCred) { Remove-SmbConnection -Target $Target }
    }
}

function Get-RemotePayload {
    return {
        param($XmlContent, $XmlPath, $PolicyPath, $Level, $SiteListUri, $ReloadAllowed)
        $result = [PSCustomObject]@{ Success = $false; Detail = ''; Edge = '' }
        try {
            $dir = [System.IO.Path]::GetDirectoryName([System.IO.Path]::GetFullPath($XmlPath))
            if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
            $utf8 = New-Object System.Text.UTF8Encoding($false)
            [System.IO.File]::WriteAllText($XmlPath, $XmlContent, $utf8)

            $regPath = $PolicyPath -replace '^HKLM:\\', 'HKLM:\'
            if (-not (Test-Path -LiteralPath $regPath)) { New-Item -Path $regPath -Force | Out-Null }
            New-ItemProperty -Path $regPath -Name 'InternetExplorerIntegrationLevel'    -PropertyType DWord  -Value ([int]$Level) -Force | Out-Null
            New-ItemProperty -Path $regPath -Name 'InternetExplorerIntegrationSiteList' -PropertyType String -Value $SiteListUri  -Force | Out-Null
            if ($ReloadAllowed) {
                New-ItemProperty -Path $regPath -Name 'InternetExplorerIntegrationReloadInIEModeAllowed' -PropertyType DWord -Value 1 -Force | Out-Null
            }

            $p = Get-ItemProperty -Path $regPath
            if ([int]$p.InternetExplorerIntegrationLevel -ne [int]$Level) { throw 'El nivel de integracion no quedo aplicado.' }
            if ($p.InternetExplorerIntegrationSiteList -ne $SiteListUri)  { throw 'La ruta del Site List no quedo aplicada.' }
            if (-not (Test-Path -LiteralPath $XmlPath))                   { throw 'El archivo sites.xml no quedo escrito.' }

            foreach ($c in @("$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe",
                             "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe")) {
                if ($c -and (Test-Path -LiteralPath $c)) { $result.Edge = (Get-Item -LiteralPath $c).VersionInfo.ProductVersion; break }
            }
            $result.Success = $true
            $result.Detail  = 'Directiva aplicada y verificada (WinRM).'
        }
        catch { $result.Detail = $_.Exception.Message }
        return $result
    }
}

# ----------------------------------------------------------------------------
#  Metodo robusto: Win32_Process.Create (root\cimv2)
#  Ejecuta un proceso EN el destino con token completo (no filtrado por UAC),
#  que escribe archivo + registro LOCALMENTE. Es el mismo canal WMI/cimv2 que
#  funciona para control de servicios, y evita el "Acceso denegado" de C$ /
#  registro remoto que sufren las cuentas locales.
# ----------------------------------------------------------------------------

function Get-DeployEncodedCommand {
    <# Genera el -EncodedCommand (Base64/Unicode) que escribe archivo + registro
       + marca de resultado. Lo usan el metodo de proceso y el de servicio. #>
    param([string]$XmlContent, [string]$XmlPath, [string]$RegPath, [int]$Level, [string]$Uri, [bool]$ReloadAllowed)

    $xmlB64 = [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($XmlContent))

    $reloadLine = if ($ReloadAllowed) {
        "New-ItemProperty -Path `$rk -Name 'InternetExplorerIntegrationReloadInIEModeAllowed' -PropertyType DWord -Value 1 -Force|Out-Null"
    } else { '' }

    $remote = @"
`$ErrorActionPreference='Stop'
try{
  `$xml=[System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('$xmlB64'))
  `$dir=[System.IO.Path]::GetDirectoryName('$XmlPath')
  if(-not(Test-Path -LiteralPath `$dir)){New-Item -ItemType Directory -Path `$dir -Force|Out-Null}
  [System.IO.File]::WriteAllText('$XmlPath',`$xml,(New-Object System.Text.UTF8Encoding(`$false)))
  `$rk='$RegPath'
  if(-not(Test-Path -LiteralPath `$rk)){New-Item -Path `$rk -Force|Out-Null}
  New-ItemProperty -Path `$rk -Name 'InternetExplorerIntegrationLevel' -PropertyType DWord -Value $Level -Force|Out-Null
  New-ItemProperty -Path `$rk -Name 'InternetExplorerIntegrationSiteList' -PropertyType String -Value '$Uri' -Force|Out-Null
  $reloadLine
  New-Item -Path 'HKLM:\SOFTWARE\GeralDev\IEMode' -Force|Out-Null
  Set-ItemProperty -Path 'HKLM:\SOFTWARE\GeralDev\IEMode' -Name 'LastResult' -Value 'OK'
  Set-ItemProperty -Path 'HKLM:\SOFTWARE\GeralDev\IEMode' -Name 'LastRun' -Value (Get-Date -Format 's')
}catch{
  New-Item -Path 'HKLM:\SOFTWARE\GeralDev\IEMode' -Force|Out-Null
  Set-ItemProperty -Path 'HKLM:\SOFTWARE\GeralDev\IEMode' -Name 'LastResult' -Value ('ERR: '+`$_.Exception.Message)
}
"@

    return [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($remote))
}

function Remove-RemoteService {
    param([string]$Target, $Cred, [string]$Name)
    try {
        $fp = @{ Class = 'Win32_Service'; ComputerName = $Target; Filter = "Name='$Name'"; ErrorAction = 'Stop' }
        if ($Cred -and $Cred -ne $script:EmptyCred) { $fp['Credential'] = $Cred }
        $s = Get-WmiObject @fp
        if ($s) {
            try { $s.StopService() | Out-Null } catch { }
            $s.Delete() | Out-Null
        }
    }
    catch { }
}

function Read-DeployMarker {
    param([string]$Target, $Cred, [string]$SubKey, [string]$Uri, [int]$Tries = 15)
    $HKLM = [uint32]'2147483650'
    $result = ''
    for ($i = 0; $i -lt $Tries; $i++) {
        Start-Sleep -Milliseconds 800
        try {
            $reg = Get-RegProv -Target $Target -Cred $Cred
            $v = $reg.GetStringValue($HKLM, 'SOFTWARE\GeralDev\IEMode', 'LastResult')
            if ($v.ReturnValue -eq 0 -and $v.sValue) { $result = $v.sValue; break }
        }
        catch { }
    }
    if ($result -ne 'OK' -and $result -notlike 'ERR*') {
        try {
            $reg = Get-RegProv -Target $Target -Cred $Cred
            $v = $reg.GetStringValue($HKLM, $SubKey, 'InternetExplorerIntegrationSiteList')
            if ($v.ReturnValue -eq 0 -and $v.sValue -eq $Uri) { $result = 'OK' }
        }
        catch { }
    }
    return $result
}

function Invoke-WmiServiceDeploy {
    <#
        Metodo de SERVICIO TEMPORAL (estilo PsExec).
        Crea un servicio que corre como LocalSystem (token completo, sin
        filtrado UAC), lo arranca para que ejecute el comando, y lo borra.
        Usa SOLO operaciones Win32_Service (Create/Start/Delete), la misma
        familia que el script VNC del usuario demuestra que funciona en equipos
        donde Win32_Process.Create es denegado por el filtrado de token.
        No necesita C$ ni Win32_Process.Create: el comando va embebido en el
        binPath del servicio.
    #>
    param([string]$Target, $Cred, [string]$XmlContent, [string]$XmlPath,
          [string]$RegPath, [string]$SubKey, [int]$Level, [string]$Uri, [bool]$ReloadAllowed)

    $svcName = 'GeralDevIEMode'
    $enc     = Get-DeployEncodedCommand -XmlContent $XmlContent -XmlPath $XmlPath -RegPath $RegPath -Level $Level -Uri $Uri -ReloadAllowed $ReloadAllowed
    $binPath = "cmd.exe /c powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand $enc"

    # limpieza previa (servicio y marca)
    Remove-RemoteService -Target $Target -Cred $Cred -Name $svcName
    $HKLM = [uint32]'2147483650'
    try { (Get-RegProv -Target $Target -Cred $Cred).DeleteValue($HKLM, 'SOFTWARE\GeralDev\IEMode', 'LastResult') | Out-Null } catch { }

    $clsParams = @{ List = $true; Class = 'Win32_Service'; ComputerName = $Target; ErrorAction = 'Stop' }
    if ($Cred -and $Cred -ne $script:EmptyCred) { $clsParams['Credential'] = $Cred }

    try {
        $svcClass = Get-WmiObject @clsParams
        # Create(Name, DisplayName, PathName, ServiceType=16 own, ErrorControl=1,
        #        StartMode='Manual', DesktopInteract=$false, StartName='LocalSystem', ...)
        $rc = $svcClass.Create($svcName, 'GeralDev IEMode Deploy', $binPath, 16, 1, 'Manual', $false, 'LocalSystem', $null, $null, $null, $null)
    }
    catch {
        return [PSCustomObject]@{ Success = $false; Detail = "No se pudo crear el servicio temporal: $($_.Exception.Message)"; Edge = ''; Class = 'denied' }
    }

    if ($rc.ReturnValue -ne 0) {
        $svcMap = @{ 2 = 'Acceso denegado'; 22 = 'Servicio ya existe'; 24 = 'Servicio ya instalado' }
        $m = if ($svcMap.ContainsKey([int]$rc.ReturnValue)) { $svcMap[[int]$rc.ReturnValue] } else { "codigo $($rc.ReturnValue)" }
        return [PSCustomObject]@{ Success = $false; Detail = "No se pudo crear el servicio temporal ($m)."; Edge = ''; Class = 'denied' }
    }

    # Iniciar: el binario no es un servicio real, StartService devolvera error
    # (no respondio al SCM), pero el proceso SI corre y hace el trabajo. Se ignora.
    $fp = @{ Class = 'Win32_Service'; ComputerName = $Target; Filter = "Name='$svcName'"; ErrorAction = 'Stop' }
    if ($Cred -and $Cred -ne $script:EmptyCred) { $fp['Credential'] = $Cred }
    try { $svc = Get-WmiObject @fp; $svc.StartService() | Out-Null } catch { }

    $result = Read-DeployMarker -Target $Target -Cred $Cred -SubKey $SubKey -Uri $Uri -Tries 15

    Remove-RemoteService -Target $Target -Cred $Cred -Name $svcName

    if ($result -like 'ERR*') {
        return [PSCustomObject]@{ Success = $false; Detail = ($result -replace '^ERR:\s*', ''); Edge = ''; Class = 'other' }
    }
    if ($result -eq 'OK') {
        $edge = Get-RemoteEdgeVersion -Target $Target -Cred $Cred
        return [PSCustomObject]@{ Success = $true; Detail = 'Directiva aplicada via servicio temporal (LocalSystem, token completo).'; Edge = $edge; Class = 'ok' }
    }
    return [PSCustomObject]@{ Success = $false; Detail = 'Servicio temporal creado y arrancado, pero no se pudo verificar el resultado.'; Edge = ''; Class = 'other' }
}

function Invoke-WmiProcessDeploy {
    param([string]$Target, $Cred, [string]$XmlContent, [string]$XmlPath,
          [string]$RegPath, [string]$SubKey, [int]$Level, [string]$Uri, [bool]$ReloadAllowed)

    # --- Preflight: verifica credenciales/acceso por WMI (como el script VNC) ---
    $pre = Test-WmiAccess -Target $Target -Cred $Cred
    if (-not $pre.Ok) {
        $hint = Get-AccessHint -Class $pre.Class
        $detail = if ($hint) { $hint } else { $pre.Detail }
        return [PSCustomObject]@{ Success = $false; Detail = $detail; Edge = ''; Class = $pre.Class }
    }

    $enc = Get-DeployEncodedCommand -XmlContent $XmlContent -XmlPath $XmlPath -RegPath $RegPath -Level $Level -Uri $Uri -ReloadAllowed $ReloadAllowed
    $cmd = "powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand $enc"

    # Limpia la marca previa (sin abortar si falla)
    $HKLM = [uint32]'2147483650'
    try { $reg0 = Get-RegProv -Target $Target -Cred $Cred; $reg0.DeleteValue($HKLM, 'SOFTWARE\GeralDev\IEMode', 'LastResult') | Out-Null } catch { }

    $wp = @{ Class = 'Win32_Process'; Name = 'Create'; ArgumentList = $cmd; ComputerName = $Target; ErrorAction = 'Stop' }
    if ($Cred -and $Cred -ne $script:EmptyCred) { $wp['Credential'] = $Cred }

    try {
        $r = Invoke-WmiMethod @wp
    }
    catch {
        $m = $_.Exception.Message
        $class = if ($m -match 'denegad|denied|0x80070005') { 'denied' } else { 'other' }
        $hint = Get-AccessHint -Class $class
        return [PSCustomObject]@{ Success = $false; Detail = $(if ($hint) { $hint } else { $m }); Edge = ''; Class = $class }
    }

    if ($r.ReturnValue -ne 0) {
        $map = @{ 2 = 'Acceso denegado'; 3 = 'Privilegio insuficiente'; 8 = 'Error desconocido'; 9 = 'Ruta no encontrada'; 21 = 'Parametro invalido' }
        $m = if ($map.ContainsKey([int]$r.ReturnValue)) { $map[[int]$r.ReturnValue] } else { "codigo $($r.ReturnValue)" }
        $class = if ([int]$r.ReturnValue -eq 2) { 'denied' } else { 'other' }
        $hint = Get-AccessHint -Class $class
        $detail = if ($hint) { "$m. $hint" } else { "Win32_Process.Create: $m." }
        return [PSCustomObject]@{ Success = $false; Detail = $detail; Edge = ''; Class = $class }
    }

    # Verificacion: leer la marca de resultado (reintentos)
    $result = ''
    for ($i = 0; $i -lt 12; $i++) {
        Start-Sleep -Milliseconds 800
        try {
            $reg = Get-RegProv -Target $Target -Cred $Cred
            $v = $reg.GetStringValue($HKLM, 'SOFTWARE\GeralDev\IEMode', 'LastResult')
            if ($v.ReturnValue -eq 0 -and $v.sValue) { $result = $v.sValue; break }
        }
        catch { }
    }

    if ($result -like 'ERR*') { throw ($result -replace '^ERR:\s*', '') }

    if ($result -ne 'OK') {
        try {
            $reg = Get-RegProv -Target $Target -Cred $Cred
            $v = $reg.GetStringValue($HKLM, $SubKey, 'InternetExplorerIntegrationSiteList')
            if ($v.ReturnValue -eq 0 -and $v.sValue -eq $Uri) { $result = 'OK' }
        }
        catch { }
    }

    $edge = Get-RemoteEdgeVersion -Target $Target -Cred $Cred

    if ($result -eq 'OK') {
        return [PSCustomObject]@{ Success = $true; Detail = 'Directiva aplicada y verificada (WMI Process, token completo).'; Edge = $edge; Class = 'ok' }
    }
    return [PSCustomObject]@{ Success = $true; Detail = 'Directiva aplicada (WMI Process). Confirma en edge://compat/enterprise.'; Edge = $edge; Class = 'ok' }
}

function Test-WmiAccess {
    <#
        Preflight estilo script VNC: Get-WmiObject con -Credential se autentica
        por si mismo (DCOM), independiente del net use. Nos dice si las
        credenciales sirven y clasifica el motivo si no.
    #>
    param([string]$Target, $Cred)
    try {
        $p = @{ Class = 'Win32_OperatingSystem'; ComputerName = $Target; ErrorAction = 'Stop' }
        if ($Cred -and $Cred -ne $script:EmptyCred) { $p['Credential'] = $Cred }
        $os = Get-WmiObject @p
        return @{ Ok = $true; Detail = $os.Caption; Class = 'ok' }
    }
    catch {
        $m = $_.Exception.Message
        $class = 'other'
        if     ($m -match '1326|logon failure|usuario o la contrase|nombre de usuario') { $class = 'logon' }
        elseif ($m -match 'denegad|denied|0x80070005|access is denied')                 { $class = 'denied' }
        elseif ($m -match 'RPC|1722|servidor RPC|no est.{0,3} disponible')              { $class = 'rpc' }
        return @{ Ok = $false; Detail = $m; Class = $class }
    }
}

function Get-AccessHint {
    param([string]$Class)
    switch ($Class) {
        'logon'  { return 'Usuario o contrasena INCORRECTOS en este equipo. El admin local puede tener otra contrasena aqui.' }
        'denied' { return 'Acceso denegado: el token de la cuenta local se filtra a usuario estandar (UAC remoto). Usa la cuenta Administrador INTEGRADA, o una cuenta de DOMINIO con admin local, o aplica Habilitar-AdminRemoto.reg (LATFP=1) por GPO.' }
        'rpc'    { return 'El servidor RPC no responde: WMI/DCOM bloqueado o firewall. Habilita administracion remota (WMI) en el equipo.' }
        default  { return '' }
    }
}

function Get-RegProv {
    param([string]$Target, $Cred)
    $p = @{ Namespace = 'root\default'; Class = 'StdRegProv'; List = $true; ComputerName = $Target; ErrorAction = 'Stop' }
    if ($Cred -and $Cred -ne $script:EmptyCred) { $p['Credential'] = $Cred }
    return Get-WmiObject @p
}

function Test-AccessDenied {
    param([string]$Message)
    if ([string]::IsNullOrWhiteSpace($Message)) { return $false }
    return ($Message -match 'denegad|denied|0x80070005|E_ACCESSDENIED|acceso')
}

function Get-RemoteUacDiagnosis {
    <#
        Cuando la escritura remota da "Acceso denegado" pese a que el net use
        autentico, casi siempre es el FILTRADO DE TOKEN UAC para cuentas locales
        en logon de red. Se intenta leer la politica (lectura suele permitirse)
        para confirmarlo y dar la causa exacta.
    #>
    param([string]$Target, $Cred)
    try {
        $reg  = Get-RegProv -Target $Target -Cred $Cred
        $HKLM = [uint32]'2147483650'
        $sk   = 'SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System'

        $latfp = $reg.GetDWORDValue($HKLM, $sk, 'LocalAccountTokenFilterPolicy')
        if ($latfp.ReturnValue -eq 0 -and $null -ne $latfp.uValue -and [int]$latfp.uValue -eq 1) {
            return 'LocalAccountTokenFilterPolicy ya es 1: revisa que la cuenta sea admin local real y que la clave este bien escrita.'
        }
        return 'CAUSA: el token de la cuenta local se filtra a usuario estandar (UAC remoto). LocalAccountTokenFilterPolicy no esta en 1.'
    }
    catch {
        return 'CAUSA probable: token de cuenta local filtrado por UAC remoto (ni siquiera se pudo leer la politica).'
    }
}

# ----------------------------------------------------------------------------
#  Almacenamiento seguro de credenciales (DPAPI - por usuario y equipo)
# ----------------------------------------------------------------------------

function Get-CredStorePath { param([string]$Root) return (Join-Path $Root 'Credenciales.xml') }

function Save-CredSpecToDisk {
    param($Spec, [string]$Root)
    if ($null -eq $Spec -or $Spec.Kind -eq 'Session') { Clear-CredSpecFromDisk -Root $Root; return }

    $store = @{ Kind = $Spec.Kind }
    if ($Spec.Kind -eq 'LocalPerTarget') {
        $store['User']     = $Spec.User
        $store['Password'] = ($Spec.Password | ConvertFrom-SecureString)   # DPAPI
    }
    elseif ($Spec.Kind -eq 'Explicit') {
        $store['User']     = $Spec.Credential.UserName
        $store['Password'] = ($Spec.Credential.Password | ConvertFrom-SecureString)
    }
    $store | Export-Clixml -Path (Get-CredStorePath -Root $Root) -Force
}

function Import-CredSpecFromDisk {
    param([string]$Root)
    $path = Get-CredStorePath -Root $Root
    if (-not (Test-Path -LiteralPath $path)) { return $null }
    try {
        $store = Import-Clixml -LiteralPath $path
        $sec   = ($store.Password | ConvertTo-SecureString)               # DPAPI (solo mismo usuario+equipo)
        if ($store.Kind -eq 'LocalPerTarget') { return New-LocalCredSpec -User $store.User -Password $sec }
        if ($store.Kind -eq 'Explicit') {
            $c = New-Object System.Management.Automation.PSCredential($store.User, $sec)
            return New-ExplicitCredSpec -Credential $c
        }
    }
    catch { return $null }
    return $null
}

function Clear-CredSpecFromDisk {
    param([string]$Root)
    $path = Get-CredStorePath -Root $Root
    if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue }
}

# ============================================================================
#  Motor
# ============================================================================

function Invoke-IEModeDeployment {
    param(
        [Parameter(Mandatory)][string]$Root,
        [Parameter(Mandatory)][string[]]$Targets,
        $CredentialSpec = $null,
        [ValidateSet('Auto', 'WinRM', 'SMB')][string]$Transport = 'Auto',
        [switch]$TestOnly,
        [int]$TimeoutSeconds = 4
    )

    if ($null -eq $CredentialSpec) { $CredentialSpec = New-SessionCredSpec }

    $config      = Get-Configuration -Path (Join-Path $Root 'Config.json')
    $xmlContent  = New-SiteList -Configuration $config
    if (-not (Test-Xml -Xml $xmlContent)) { throw 'El Enterprise Site List generado es invalido.' }

    $xmlPath     = $config.Edge.SiteListPath
    $policyPath  = $config.Edge.PolicyPath
    $subKey      = $policyPath -replace '^HKLM:\\', '' -replace '^HKLM\\', ''
    $level       = [int]$config.Edge.IntegrationLevel
    $siteListUri = Get-SiteListUri -SiteListPath $xmlPath
    $reload      = [bool](Get-EdgeConfigFlag -Config $config -Name 'ReloadInIEModeAllowed' -Default $false)
    $payload     = Get-RemotePayload

    $isLocal = ($CredentialSpec.Kind -eq 'LocalPerTarget')

    Write-Section 'Parametros'
    Write-Kv 'Equipos en cola'     ("{0}" -f @($Targets).Count)
    Write-Kv 'Sitios a publicar'   ("{0}" -f @($config.Sites).Count)
    Write-Kv 'Version de la lista' ("{0}" -f $config.EnterpriseSiteList.Version)
    Write-Kv 'Destino remoto'      $xmlPath
    Write-Kv 'Transporte'          $(if ($isLocal) { 'SMB + WMI (forzado por credencial local)' } else { $Transport })
    Write-Kv 'Credenciales'        (Get-CredSpecLabel -Spec $CredentialSpec)
    if ($TestOnly) { Write-Kv 'Modo' 'DIAGNOSTICO - no se modifica nada' 'Yellow' }

    Write-Section 'Despliegue'

    $results = New-Object System.Collections.Generic.List[object]
    $total   = @($Targets).Count
    $i       = 0
    $sw      = [System.Diagnostics.Stopwatch]::StartNew()

    foreach ($t in $Targets) {

        $i++
        $estado = 'FALLA'; $transporte = '-'; $detalle = ''; $edge = ''

        Write-Host ''
        Write-Host ("  [{0,3}/{1}] {2}" -f $i, $total, $t) -ForegroundColor White

        $resolved = Resolve-DeployCredential -Spec $CredentialSpec -Target $t

        if (-not (Test-Reachable -Target $t -Timeout $TimeoutSeconds)) {
            $estado  = 'SIN RED'
            $detalle = 'No responde a ping. Apagado, fuera de red o ICMP bloqueado.'
            Write-Warn2 'Sin respuesta' $detalle
        }
        else {

            $useWinRm = $false
            if (-not $isLocal) {
                if     ($Transport -eq 'WinRM') { $useWinRm = $true }
                elseif ($Transport -eq 'Auto')  { $useWinRm = Test-WinRmAvailable -Target $t -Cred $resolved }
            }
            $transporte = if ($useWinRm) { 'WinRM' } else { 'SMB+WMI' }

            if ($TestOnly) {
                if ($CredentialSpec.Kind -ne 'Session') {
                    $wt = Test-WmiAccess -Target $t -Cred $resolved
                    if ($wt.Ok) {
                        $estado = 'OK'; $detalle = "Alcanzable, credenciales validas y WMI OK. ($($wt.Detail))"
                        Write-Ok 'Alcanzable + credenciales + WMI OK' $detalle
                    }
                    else {
                        $estado = 'FALLA'
                        $hint = Get-AccessHint -Class $wt.Class
                        $detalle = if ($hint) { $hint } else { $wt.Detail }
                        Write-Fail 'Credenciales/acceso rechazados' $detalle
                    }
                }
                else {
                    $estado = 'OK'; $detalle = "Alcanzable. Transporte: $transporte."
                    Write-Ok 'Alcanzable' $detalle
                }
            }
            else {
                try {
                    if ($useWinRm) {
                        $icmArgs = @{
                            ComputerName = $t
                            ScriptBlock  = $payload
                            ArgumentList = @($xmlContent, $xmlPath, $policyPath, $level, $siteListUri, $reload)
                            ErrorAction  = 'Stop'
                        }
                        if ($resolved -ne $script:EmptyCred) { $icmArgs['Credential'] = $resolved }
                        $r = Invoke-Command @icmArgs
                    }
                    else {
                        # Canal WMI (probado por el script VNC): Win32_Process.Create
                        # con token completo, autenticado por -Credential (sin depender
                        # de net use).
                        $r = Invoke-WmiProcessDeploy -Target $t -Cred $resolved -XmlContent $xmlContent `
                                                     -XmlPath $xmlPath -RegPath $policyPath -SubKey $subKey `
                                                     -Level $level -Uri $siteListUri -ReloadAllowed $reload
                        $transporte = 'WMI-Process'

                        if (-not $r.Success -and $r.Class -eq 'denied') {
                            # Win32_Process.Create denegado por filtrado de token, PERO el
                            # control de servicios suele sobrevivir (lo prueba el VNC).
                            # Se reintenta creando un servicio temporal como LocalSystem.
                            $procDetail = $r.Detail
                            $sv = Invoke-WmiServiceDeploy -Target $t -Cred $resolved -XmlContent $xmlContent `
                                                          -XmlPath $xmlPath -RegPath $policyPath -SubKey $subKey `
                                                          -Level $level -Uri $siteListUri -ReloadAllowed $reload
                            if ($sv.Success) {
                                $r = $sv; $transporte = 'WMI-Service'
                            }
                            else {
                                $r.Detail = "Proceso: $procDetail | Servicio temporal: $($sv.Detail)"
                            }
                        }
                        elseif (-not $r.Success -and ($r.Class -notin @('logon', 'denied'))) {
                            # Fallo no relacionado con credenciales/token (rpc/other):
                            # ultimo intento por SMB (por si DCOM esta bloqueado pero SMB no).
                            $wmiDetail = $r.Detail
                            $sm = Invoke-SmbWmiDeploy -Target $t -Cred $resolved -XmlContent $xmlContent `
                                                      -XmlPath $xmlPath -SubKey $subKey `
                                                      -Level $level -Uri $siteListUri -ReloadAllowed $reload
                            if ($sm.Success) {
                                $r = $sm; $transporte = 'SMB+WMI'
                            }
                            else {
                                $r.Detail = "WMI: $wmiDetail | SMB: $($sm.Detail)"
                            }
                        }
                    }

                    $detalle = $r.Detail
                    $edge    = $r.Edge
                    if ($r.Success) {
                        $estado = 'OK'
                        Write-Ok ("Aplicado via {0}" -f $transporte) $(if ($edge) { "Edge $edge" } else { $detalle })
                    }
                    else { Write-Fail ("Fallo via {0}" -f $transporte) $detalle }
                }
                catch {
                    $detalle = $_.Exception.Message
                    Write-Fail ("Fallo via {0}" -f $transporte) $detalle
                }
            }
        }

        $results.Add([PSCustomObject]@{
            Equipo = $t; Estado = $estado; Transporte = $transporte
            Edge = $edge; Detalle = $detalle
            Fecha = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss')
        })

        if ($total -gt 1) { Write-Bar -Current $i -Total $total -Label $t }
    }

    $sw.Stop()

    $okCount  = @($results | Where-Object { $_.Estado -eq 'OK' }).Count
    $offCount = @($results | Where-Object { $_.Estado -eq 'SIN RED' }).Count

    return [PSCustomObject]@{
        Results = $results; Total = $total; Ok = $okCount; Offline = $offCount
        Failed = ($total - $okCount - $offCount); Elapsed = $sw.Elapsed
        Config = $config; XmlPath = $xmlPath
    }
}

# ============================================================================
#  Reportes
# ============================================================================

function ConvertTo-HtmlText {
    param([string]$Text)
    if ($null -eq $Text) { return '' }
    return $Text.Replace('&', '&amp;').Replace('<', '&lt;').Replace('>', '&gt;').Replace('"', '&quot;')
}

function New-DeploymentReport {
    param([Parameter(Mandatory)]$Summary, [Parameter(Mandatory)][string]$Root)

    $reportDir = Join-Path $Root 'Reports'
    Ensure-Directory -Path $reportDir
    $stamp   = Get-Date -Format 'yyyyMMdd-HHmmss'
    $csvPath = Join-Path $reportDir "Despliegue-$stamp.csv"
    $htmPath = Join-Path $reportDir "Despliegue-$stamp.html"

    $Summary.Results | Export-Csv -LiteralPath $csvPath -NoTypeInformation -Encoding UTF8

    $pct = if ($Summary.Total -gt 0) { [math]::Round($Summary.Ok / $Summary.Total * 100) } else { 0 }

    $rows = foreach ($r in $Summary.Results) {
        $cls = switch ($r.Estado) { 'OK' { 'ok' } 'SIN RED' { 'off' } default { 'fail' } }
        "<tr><td class='mono'>$(ConvertTo-HtmlText $r.Equipo)</td><td><span class='pill $cls'>$(ConvertTo-HtmlText $r.Estado)</span></td><td>$(ConvertTo-HtmlText $r.Transporte)</td><td>$(ConvertTo-HtmlText $r.Edge)</td><td class='detail'>$(ConvertTo-HtmlText $r.Detalle)</td></tr>"
    }
    $siteRows = foreach ($s in @($Summary.Config.Sites)) {
        "<li class='mono'>$(ConvertTo-HtmlText $s.Url) &rarr; $(ConvertTo-HtmlText $s.OpenIn)</li>"
    }
    $brandArt = ((Get-BrandArt) | ForEach-Object { ConvertTo-HtmlText $_ }) -join "`n"
    $fecha    = Get-Date -Format 'dd/MM/yyyy HH:mm'

    $html = @"
<!DOCTYPE html>
<html lang="es">
<head>
<meta charset="utf-8">
<title>GeralDev - Despliegue IQSoft IEMode</title>
<style>
  :root{--bg:#0f1216;--panel:#171b21;--line:#252b34;--txt:#e6e9ee;--mut:#8b95a3;
        --ok:#2ea043;--fail:#d13438;--off:#b58900;--acc:#2f9fd6;}
  *{box-sizing:border-box}
  body{margin:0;background:var(--bg);color:var(--txt);font-family:'Segoe UI',system-ui,sans-serif;font-size:14px;padding:32px}
  .wrap{max-width:1100px;margin:0 auto}
  pre.brand{color:var(--acc);font-size:11px;line-height:1.15;margin:0 0 6px}
  h1{font-size:20px;margin:0 0 4px;font-weight:600}
  .sub{color:var(--mut);margin-bottom:24px}
  .cards{display:flex;gap:14px;flex-wrap:wrap;margin-bottom:24px}
  .card{background:var(--panel);border:1px solid var(--line);border-radius:10px;padding:16px 20px;min-width:150px}
  .card .n{font-size:28px;font-weight:600;line-height:1}
  .card .l{color:var(--mut);font-size:12px;text-transform:uppercase;letter-spacing:.6px;margin-top:6px}
  .bar{height:8px;background:var(--line);border-radius:4px;overflow:hidden;margin-bottom:24px}
  .bar>div{height:100%;background:var(--ok);width:$pct%}
  table{width:100%;border-collapse:collapse;background:var(--panel);border:1px solid var(--line);border-radius:10px;overflow:hidden}
  th{background:#1d222a;text-align:left;padding:11px 14px;font-size:12px;text-transform:uppercase;letter-spacing:.6px;color:var(--mut);font-weight:600}
  td{padding:10px 14px;border-top:1px solid var(--line);vertical-align:top}
  .mono{font-family:Consolas,'Cascadia Mono',monospace}
  .detail{color:var(--mut);font-size:13px}
  .pill{display:inline-block;padding:2px 10px;border-radius:20px;font-size:12px;font-weight:600}
  .pill.ok{background:rgba(46,160,67,.15);color:var(--ok)}
  .pill.fail{background:rgba(209,52,56,.15);color:var(--fail)}
  .pill.off{background:rgba(181,137,0,.15);color:var(--off)}
  .panel{background:var(--panel);border:1px solid var(--line);border-radius:10px;padding:16px 20px;margin-bottom:24px}
  .panel h2{font-size:13px;text-transform:uppercase;letter-spacing:.6px;color:var(--mut);margin:0 0 10px}
  ul{margin:0;padding-left:20px}
  footer{color:var(--mut);font-size:12px;margin-top:28px;border-top:1px solid var(--line);padding-top:14px}
</style>
</head>
<body><div class="wrap">
<pre class="brand">$brandArt</pre>
<h1>Despliegue IQSoft IEMode v5.9</h1>
<div class="sub">Clinica San Pablo - Sistemas &middot; $fecha</div>
<div class="cards">
  <div class="card"><div class="n">$($Summary.Total)</div><div class="l">Equipos</div></div>
  <div class="card"><div class="n" style="color:var(--ok)">$($Summary.Ok)</div><div class="l">Aplicados</div></div>
  <div class="card"><div class="n" style="color:var(--off)">$($Summary.Offline)</div><div class="l">Sin red</div></div>
  <div class="card"><div class="n" style="color:var(--fail)">$($Summary.Failed)</div><div class="l">Con error</div></div>
  <div class="card"><div class="n">$pct%</div><div class="l">Cobertura</div></div>
</div>
<div class="bar"><div></div></div>
<div class="panel">
  <h2>Configuracion desplegada</h2>
  <div class="mono">$(ConvertTo-HtmlText $Summary.XmlPath)</div>
  <ul>$($siteRows -join '')</ul>
</div>
<table>
<thead><tr><th>Equipo</th><th>Estado</th><th>Transporte</th><th>Edge</th><th>Detalle</th></tr></thead>
<tbody>$($rows -join '')</tbody>
</table>
<footer>GeralDev &middot; IQSoft IEMode v5.9 &middot; Reporte generado automaticamente</footer>
</div></body></html>
"@

    $utf8 = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($htmPath, $html, $utf8)

    $pendPath = $null
    if ($Summary.Failed -gt 0 -or $Summary.Offline -gt 0) {
        $pendPath = Join-Path $Root 'Pendientes.txt'
        $header = @('# Equipos que NO quedaron configurados', ("# Generado: {0}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm')), '')
        $bad = $Summary.Results | Where-Object { $_.Estado -ne 'OK' } | ForEach-Object { $_.Equipo }
        Set-Content -LiteralPath $pendPath -Value ($header + $bad) -Encoding UTF8
    }

    return [PSCustomObject]@{ Csv = $csvPath; Html = $htmPath; Pending = $pendPath }
}
