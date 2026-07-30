Set-StrictMode -Version Latest

function Test-IsAdministrator {
    $identity  = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Assert-Administrator {
    if (-not (Test-IsAdministrator)) {
        throw [System.Security.SecurityException]::new('Se requieren privilegios de Administrador.')
    }
}

function Get-OperatingSystem {
    return Get-CimInstance Win32_OperatingSystem
}

function Get-PowerShellVersion {
    return $PSVersionTable.PSVersion
}

function Test-RegistryAccess {
    param([string]$Path)
    try {
        if (-not (Test-Path -LiteralPath $Path)) {
            New-Item -Path $Path -Force | Out-Null
        }
        return $true
    }
    catch {
        return $false
    }
}
