#requires -Version 5.1
<#
.SYNOPSIS
  LEXAIR TUNNEL COMMAND (LTC): punto de entrada del programa.
.EXAMPLE
  ltc status
  ltc proxy test --json
#>
[CmdletBinding()]
param(
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$LtcArgs
)

$script:LtcEntry = $PSCommandPath

#@LTC-LOAD-BEGIN
# En el repositorio los modulos se cargan desde src/ (lista en src/Modules.psd1).
# El build de dist/ltc.ps1 sustituye este bloque por el contenido de los modulos.
$ltcModules = Import-PowerShellDataFile -LiteralPath (Join-Path $PSScriptRoot 'src/Modules.psd1')
foreach ($ltcRel in $ltcModules.Load) {
    # Se carga el texto como bloque en el ambito del script (equivalente a dot-sourcing, portable).
    $ltcFile = Join-Path $PSScriptRoot (Join-Path 'src' $ltcRel)
    . ([scriptblock]::Create([System.IO.File]::ReadAllText($ltcFile, [System.Text.Encoding]::UTF8)))
}
#@LTC-LOAD-END

$ltcExitCode = 1
$ltcArgList = @()
if ($LtcArgs) { $ltcArgList = @($LtcArgs) }
try {
    Initialize-LtcRuntime -ScriptRoot $PSScriptRoot
    $ltcExitCode = [int](@(Invoke-LtcCommand -Arguments $ltcArgList) | Select-Object -Last 1)
} catch {
    Write-LtcFail ('Error inesperado: ' + $_.Exception.Message)
    Write-LtcLog -Level ERROR -Message ('Excepcion no controlada: ' + $_.Exception.ToString())
    $ltcExitCode = 1
}
exit $ltcExitCode
