Set-StrictMode -Version Latest

<#
    UI.ps1 - Capa de presentacion de consola
    GeralDev - IQSoft IEMode v5.2
    Solo ASCII de 7 bits para que se vea igual en cualquier codepage/fuente.
#>

$script:UI = @{
    Width    = 78
    Brand    = 'GeralDev'
    Product  = 'IQSoft IEMode'
    Version  = 'v5.2'
    Client   = 'Clinica San Pablo - Sistemas'
    Accent   = 'Cyan'
    Muted    = 'DarkGray'
    Ok       = 'Green'
    Fail     = 'Red'
    Warn     = 'Yellow'
    Step     = 'White'
}

function Set-ConsoleWindow {
    param(
        [int]$Width  = 110,
        [int]$Height = 42,
        [string]$Title = 'GeralDev - IQSoft IEMode'
    )
    try {
        $raw = $Host.UI.RawUI
        $raw.WindowTitle = $Title

        $maxW = $raw.MaxPhysicalWindowSize.Width
        $maxH = $raw.MaxPhysicalWindowSize.Height
        if ($Width  -gt $maxW) { $Width  = $maxW }
        if ($Height -gt $maxH) { $Height = $maxH }

        # El buffer debe crecer antes que la ventana, y encogerse despues.
        $buf = $raw.BufferSize
        if ($buf.Width -lt $Width) {
            $raw.BufferSize = New-Object System.Management.Automation.Host.Size($Width, 9999)
        }

        $raw.WindowSize = New-Object System.Management.Automation.Host.Size($Width, $Height)
        $raw.BufferSize = New-Object System.Management.Automation.Host.Size($Width, 9999)

        $script:UI.Width = $Width - 4
    }
    catch {
        # ISE, VSCode o Terminal: no se puede redimensionar. Se ignora.
    }
}

function Get-BrandArt {
    return @(
        '  ____                     _  ____               '
        ' / ___|  ___  _ __   __ _ | ||  _ \   ___        '
        '| |  _  / _ \| ''__| / _` || || | | | / _ \__   __'
        '| |_| ||  __/| |   | (_| || || |_| ||  __/\ \ / /'
        ' \____| \___||_|    \__,_||_||____/  \___| \_/   '
    )
}

function Write-Rule {
    param([string]$Char = '=', [string]$Color = 'DarkGray')
    Write-Host ('  ' + ($Char * $script:UI.Width)) -ForegroundColor $Color
}

function Show-Banner {
    param([string]$Subtitle = 'Configurador de IE Mode para Microsoft Edge')

    Clear-Host
    Write-Host ''
    foreach ($line in (Get-BrandArt)) {
        Write-Host ('   ' + $line) -ForegroundColor $script:UI.Accent
    }
    Write-Host ''
    Write-Host ('   {0} {1}   |   {2}' -f $script:UI.Product, $script:UI.Version, $script:UI.Client) -ForegroundColor White
    Write-Host ('   {0}' -f $Subtitle) -ForegroundColor $script:UI.Muted
    Write-Host ''
    Write-Rule '='
    Write-Host ''
}

function Show-Watermark {
    Write-Host ''
    Write-Rule '-'
    Write-Host ('  {0}  ~  {1} {2}  ~  {3}' -f $script:UI.Brand, $script:UI.Product, $script:UI.Version, (Get-Date -Format 'yyyy-MM-dd HH:mm')) -ForegroundColor $script:UI.Muted
    Write-Host ''
}

function Write-Section {
    param([string]$Title)
    Write-Host ''
    Write-Host ("  [ {0} ]" -f $Title.ToUpper()) -ForegroundColor $script:UI.Accent
    Write-Rule '-'
}

function Write-Step {
    param([int]$Number, [int]$Total, [string]$Text)
    Write-Host ''
    Write-Host ("  ({0}/{1}) {2}" -f $Number, $Total, $Text) -ForegroundColor $script:UI.Step
}

function Write-Ok {
    param([string]$Text, [string]$Detail = '')
    Write-Host ('    [ OK ]  ' + $Text) -ForegroundColor $script:UI.Ok
    if ($Detail) { Write-Host ('             ' + $Detail) -ForegroundColor $script:UI.Muted }
}

function Write-Fail {
    param([string]$Text, [string]$Detail = '')
    Write-Host ('    [FALLA]  ' + $Text) -ForegroundColor $script:UI.Fail
    if ($Detail) { Write-Host ('             ' + $Detail) -ForegroundColor $script:UI.Muted }
}

function Write-Warn2 {
    param([string]$Text, [string]$Detail = '')
    Write-Host ('    [AVISO]  ' + $Text) -ForegroundColor $script:UI.Warn
    if ($Detail) { Write-Host ('             ' + $Detail) -ForegroundColor $script:UI.Muted }
}

function Write-Note {
    param([string]$Text)
    Write-Host ('    .  ' + $Text) -ForegroundColor $script:UI.Muted
}

function Write-Kv {
    param([string]$Key, [string]$Value, [string]$Color = 'White')
    Write-Host ('    {0,-28} : ' -f $Key) -ForegroundColor $script:UI.Muted -NoNewline
    Write-Host $Value -ForegroundColor $Color
}

function Write-Result {
    param([bool]$Success, [string]$Title, [string[]]$Lines = @())

    Write-Host ''
    Write-Rule '='
    if ($Success) {
        Write-Host ('   RESULTADO: ' + $Title) -ForegroundColor $script:UI.Ok
    }
    else {
        Write-Host ('   RESULTADO: ' + $Title) -ForegroundColor $script:UI.Fail
    }
    Write-Rule '='
    foreach ($l in $Lines) { Write-Host ('   ' + $l) -ForegroundColor $script:UI.Muted }
}

function Write-Bar {
    <# Barra de progreso ASCII para despliegue masivo #>
    param([int]$Current, [int]$Total, [string]$Label = '')

    if ($Total -le 0) { return }
    $w    = 40
    $pct  = [math]::Round(($Current / $Total) * 100)
    $fill = [math]::Floor(($Current / $Total) * $w)
    $bar  = ('#' * $fill) + ('.' * ($w - $fill))

    $line = ("  [{0}] {1,3}%  {2}/{3}  {4}" -f $bar, $pct, $Current, $Total, $Label)
    Write-Host ($line.PadRight($script:UI.Width)) -ForegroundColor $script:UI.Accent
}
