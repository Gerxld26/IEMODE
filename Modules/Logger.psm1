Set-StrictMode -Version Latest

function New-LogEntry {

    [CmdletBinding()]
    param(

        [Parameter(Mandatory)]
        [string]
        $Level,

        [Parameter(Mandatory)]
        [string]
        $Message

    )

    return '{0} [{1}] {2}' -f (
        Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    ),
    $Level,
    $Message

}

function Write-Log {

    [CmdletBinding()]
    param(

        [Parameter(Mandatory)]
        [string]
        $Path,

        [Parameter(Mandatory)]
        [string]
        $Message,

        [ValidateSet(
            'INFO',
            'WARNING',
            'ERROR'
        )]
        [string]
        $Level = 'INFO'

    )

    if ([string]::IsNullOrWhiteSpace($Path)) {

        throw [System.ArgumentNullException]::new(
            'Path'
        )

    }

    $directory = Split-Path `
        -LiteralPath $Path `
        -Parent

    if (!(Test-Path -LiteralPath $directory)) {

        New-Item `
            -ItemType Directory `
            -Path $directory `
            -Force | Out-Null

    }

    $line = New-LogEntry `
        -Level $Level `
        -Message $Message

    [System.IO.File]::AppendAllText(

        $Path,

        "$line`r`n",

        [System.Text.UTF8Encoding]::new($false)

    )

}

Export-ModuleMember -Function Write-Log