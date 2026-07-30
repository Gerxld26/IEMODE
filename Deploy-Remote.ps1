<#
.SYNOPSIS
    Aplica la directiva de IE Mode en equipos remotos (uno, varios o lista).
.DESCRIPTION
    GeralDev - IQSoft IEMode v5.3
    Wrapper de linea de comandos sobre el motor Invoke-IEModeDeployment.
    Para uso interactivo prefiere Start.ps1 o IEMode.bat.
.PARAMETER Target
    Uno o varios equipos: IP, nombre o rango (192.168.10.20-45).
    Tiene prioridad sobre -TargetsFile.
.PARAMETER TargetsFile
    Archivo con un equipo por linea. Por defecto .\Targets.txt
.PARAMETER Credential
    Credencial de dominio/explicita (ej. CLINICA\admin.ti). Se usa tal cual.
.PARAMETER LocalAdmin
    Usa un admin LOCAL en cada equipo (pide la contrasena una vez). El usuario
    se reescribe por-destino como <IP>\<LocalUser>. Ideal sin dominio.
.PARAMETER LocalUser
    Nombre del admin local. Por defecto 'Administrador'.
.PARAMETER Transport
    Auto (por defecto), WinRM o SMB.
.PARAMETER TestOnly
    Solo diagnostica alcance y transporte. No modifica nada.
.EXAMPLE
    .\Deploy-Remote.ps1 -Target 192.168.10.25
    .\Deploy-Remote.ps1 -Target 192.168.10.20-45 -TestOnly
    .\Deploy-Remote.ps1 -LocalAdmin
    .\Deploy-Remote.ps1 -Target 172.16.74.56 -LocalAdmin -LocalUser Administrador
    .\Deploy-Remote.ps1 -Credential (Get-Credential CLINICA\admin.ti)
    .\Deploy-Remote.ps1 -TargetsFile .\Pendientes.txt
#>
[CmdletBinding()]
param(
    [string[]]$Target,

    [string]$TargetsFile,

    [System.Management.Automation.PSCredential]
    [System.Management.Automation.Credential()]
    $Credential = [System.Management.Automation.PSCredential]::Empty,

    [switch]$LocalAdmin,

    [string]$LocalUser = 'Administrador',

    [ValidateSet('Auto', 'WinRM', 'SMB')]
    [string]$Transport = 'Auto',

    [switch]$TestOnly,

    [int]$TimeoutSeconds = 4
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module "$PSScriptRoot\Modules\IEMode.psm1" -Force -DisableNameChecking

Set-ConsoleWindow -Width 118 -Height 44 -Title 'GeralDev - Despliegue IQSoft IEMode'
Show-Banner -Subtitle 'Despliegue remoto de la directiva IE Mode'

try {

    if ($Target) {
        $targets = Get-DeploymentTargets -Lines $Target
    }
    else {
        if (-not $TargetsFile) { $TargetsFile = Join-Path $PSScriptRoot 'Targets.txt' }
        $targets = Get-TargetsFromFile -Path $TargetsFile
    }

    if (@($targets).Count -eq 0) {
        throw 'No hay equipos validos. Revisa Targets.txt o usa -Target.'
    }

    # Construir la especificacion de credencial
    if ($LocalAdmin) {
        Write-Host ("  Contrasena para admin local '.\{0}' en cada equipo: " -f $LocalUser) -ForegroundColor Cyan -NoNewline
        $sec = Read-Host -AsSecureString
        $credSpec = New-LocalCredSpec -User $LocalUser -Password $sec
    }
    elseif ($Credential -ne [System.Management.Automation.PSCredential]::Empty) {
        $credSpec = New-ExplicitCredSpec -Credential $Credential
    }
    else {
        $credSpec = New-SessionCredSpec
    }

    $summary = Invoke-IEModeDeployment -Root $PSScriptRoot -Targets $targets `
                                       -CredentialSpec $credSpec -Transport $Transport `
                                       -TestOnly:$TestOnly -TimeoutSeconds $TimeoutSeconds

    Write-Section 'Reportes'
    $rep = New-DeploymentReport -Summary $summary -Root $PSScriptRoot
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
        $lines += 'Reintenta los pendientes con:'
        $lines += ('  .\Deploy-Remote.ps1 -TargetsFile "{0}"' -f $rep.Pending)
    }

    $allOk = ($summary.Failed -eq 0 -and $summary.Offline -eq 0)
    Write-Result $allOk $(if ($allOk) { 'DESPLIEGUE COMPLETO' } else { 'DESPLIEGUE PARCIAL' }) $lines
    Show-Watermark

    exit $(if ($allOk) { 0 } else { 2 })

}
catch {

    Write-Result $false 'EL DESPLIEGUE NO PUDO INICIAR' @(
        ''
        ("Motivo : {0}" -f $_.Exception.Message)
        ("Origen : {0}:{1}" -f $_.InvocationInfo.ScriptName, $_.InvocationInfo.ScriptLineNumber)
    )
    Show-Watermark
    exit 1

}
