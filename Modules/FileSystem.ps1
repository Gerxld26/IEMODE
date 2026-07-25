Set-StrictMode -Version Latest

<#
    FIX v5.1
    Split-Path -LiteralPath ... -Parent lanza AmbiguousParameterSet en
    Windows PowerShell 5.1 (LiteralPath y Parent pertenecen a parameter sets
    distintos). Se reemplaza por [System.IO.Path]::GetDirectoryName(), que es
    puramente sintactico, no toca disco y funciona igual en PS 5.1 y PS 7.
#>

function Get-ParentDirectory {
    param([Parameter(Mandatory)][string]$Path)

    if ([string]::IsNullOrWhiteSpace($Path)) { return $null }

    try {
        $full = [System.IO.Path]::GetFullPath($Path)
    }
    catch {
        $full = $Path
    }

    $parent = [System.IO.Path]::GetDirectoryName($full)
    if ([string]::IsNullOrWhiteSpace($parent)) { return $null }
    return $parent
}

function Ensure-Directory {
    param([string]$Path)

    if ([string]::IsNullOrWhiteSpace($Path)) { return }

    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -ItemType Directory -Path $Path -Force | Out-Null
    }
}

function Write-Utf8File {
    param([Parameter(Mandatory)][string]$Path, [string]$Content)

    $parent = Get-ParentDirectory -Path $Path
    if ($parent) { Ensure-Directory -Path $parent }

    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($Path, $Content, $utf8NoBom)
}

function Read-Utf8File {
    param([Parameter(Mandatory)][string]$Path)

    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    return [System.IO.File]::ReadAllText($Path, $utf8NoBom)
}

function Get-ContentHash {
    param([string]$Content)

    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($Content)
        return ([System.BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-', '')
    }
    finally {
        $sha.Dispose()
    }
}
