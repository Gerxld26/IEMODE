Set-StrictMode -Version Latest

function Get-EdgeExecutable {

    [CmdletBinding()]
    param()

    $paths = @(

        "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe",

        "$env:ProgramFiles(x86)\Microsoft\Edge\Application\msedge.exe"

    )

    foreach ($path in $paths) {

        if (Test-Path $path) {

            return $path

        }

    }

    throw [System.IO.FileNotFoundException]::new(
        'Microsoft Edge not found.'
    )

}

function Stop-Edge {

    [CmdletBinding()]
    param()

    Get-Process `
        -Name msedge `
        -ErrorAction SilentlyContinue |
        Stop-Process `
        -Force `
        -ErrorAction Stop

}

function Start-Edge {

    [CmdletBinding()]
    param()

    Start-Process `
        -FilePath (Get-EdgeExecutable)

}

function Restart-Edge {

    [CmdletBinding()]
    param()

    Stop-Edge

    Start-Sleep -Seconds 2

    Start-Edge

}

function Get-EdgeVersion {

    [CmdletBinding()]
    param()

    return (
        Get-Item (Get-EdgeExecutable)
    ).VersionInfo.ProductVersion

}

Export-ModuleMember `
-Function `
Get-EdgeExecutable, `
Stop-Edge, `
Start-Edge, `
Restart-Edge, `
Get-EdgeVersion