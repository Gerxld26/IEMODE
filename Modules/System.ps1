Set-StrictMode -Version Latest

function Assert-Administrator {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw [System.Security.SecurityException]::new('Administrator privileges are required.')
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
        if (-not (Test-Path $Path)) {
            New-Item -Path $Path -Force | Out-Null
        }
        return $true
    }
    catch {
        return $false
    }
}
