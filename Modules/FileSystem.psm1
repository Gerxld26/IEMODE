Set-StrictMode -Version Latest

function Ensure-Directory {

    [CmdletBinding()]
    param(

        [Parameter(Mandatory)]
        [string]
        $Path

    )

    if (!(Test-Path -LiteralPath $Path)) {

        New-Item `
            -ItemType Directory `
            -Path $Path `
            -Force | Out-Null

    }

}

function Write-Utf8File {

    [CmdletBinding()]
    param(

        [Parameter(Mandatory)]
        [string]
        $Path,

        [Parameter(Mandatory)]
        [string]
        $Content

    )

    Ensure-Directory `
        -Path (Split-Path -LiteralPath $Path -Parent)

    [System.IO.File]::WriteAllText(

        $Path,

        $Content,

        [System.Text.UTF8Encoding]::new($false)

    )

}

function Read-Utf8File {

    [CmdletBinding()]
    param(

        [Parameter(Mandatory)]
        [string]
        $Path

    )

    return [System.IO.File]::ReadAllText(

        $Path,

        [System.Text.UTF8Encoding]::new($false)

    )

}

function Get-ContentHash {

    [CmdletBinding()]
    param(

        [Parameter(Mandatory)]
        [string]
        $Content

    )

    $sha = [System.Security.Cryptography.SHA256]::Create()

    try {

        $bytes = [System.Text.Encoding]::UTF8.GetBytes($Content)

        return (

            [System.BitConverter]::ToString(

                $sha.ComputeHash($bytes)

            )

        ).Replace('-', '')

    }

    finally {

        $sha.Dispose()

    }

}

Export-ModuleMember `
-Function `
Ensure-Directory, `
Write-Utf8File, `
Read-Utf8File, `
Get-ContentHash