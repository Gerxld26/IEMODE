Set-StrictMode -Version Latest

function Assert-Administrator {

    [CmdletBinding()]
    param()

    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()

    $principal = New-Object Security.Principal.WindowsPrincipal($identity)

    if (-not $principal.IsInRole(
        [Security.Principal.WindowsBuiltInRole]::Administrator
    )) {

        throw [System.Security.SecurityException]::new(
            'Administrator privileges are required.'
        )

    }

}

function Get-OperatingSystem {

    [CmdletBinding()]
    param()

    return Get-CimInstance Win32_OperatingSystem

}

function Get-PowerShellVersion {

    [CmdletBinding()]
    param()

    return $PSVersionTable.PSVersion

}

function Test-RegistryAccess {

    [CmdletBinding()]
    param(

        [Parameter(Mandatory)]
        [string]
        $Path

    )

    try {

        if (!(Test-Path $Path)) {

            New-Item `
                -Path $Path `
                -Force | Out-Null

        }

        return $true

    }

    catch {

        return $false

    }

}

Export-ModuleMember `
-Function `
Assert-Administrator, `
Get-OperatingSystem, `
Get-PowerShellVersion, `
Test-RegistryAccess