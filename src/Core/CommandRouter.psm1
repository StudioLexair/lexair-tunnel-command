# Enrutador de comandos: analiza argumentos y llama al manejador adecuado.

$script:LtcValueFlags = @('interval', 'count', 'name', 'label', 'id', 'socks-port', 'port', 'root', 'transport', 'command', 'url', 'http-proxy', 'socks-proxy')

function ConvertTo-LtcArgs {
    param([string[]]$Arguments)
    $pos = New-Object System.Collections.ArrayList
    $flags = @{}
    $list = @($Arguments)
    for ($i = 0; $i -lt $list.Count; $i++) {
        $t = [string]$list[$i]
        if ($t -match '^--([a-zA-Z][\w-]*)=(.*)$') {
            $flags[$matches[1].ToLowerInvariant()] = $matches[2]
            continue
        }
        if ($t -match '^--([a-zA-Z][\w-]*)$') {
            $name = $matches[1].ToLowerInvariant()
            if (($script:LtcValueFlags -contains $name) -and (($i + 1) -lt $list.Count)) {
                $i++
                $flags[$name] = [string]$list[$i]
            } else {
                $flags[$name] = $true
            }
            continue
        }
        if ($t -match '^-([a-zA-Z])$') {
            $flags[$matches[1].ToLowerInvariant()] = $true
            continue
        }
        [void]$pos.Add($t)
    }
    return @{ Positional = @($pos.ToArray()); Flags = $flags }
}

function Write-LtcPending {
    param([string]$Command)
    Write-LtcWarn ("No implementado en esta version: 'ltc $Command'. Consulte docs/ROADMAP.md.")
    return $script:LtcExit.NOT_IMPLEMENTED
}

# Punto unico de despacho. Devuelve el codigo de salida.
function Invoke-LtcCommand {
    param([string[]]$Arguments)
    $p = ConvertTo-LtcArgs -Arguments $Arguments
    $pos = @($p.Positional)
    $flags = $p.Flags
    $cmd = ''
    if ($pos.Count -ge 1) { $cmd = $pos[0].ToLowerInvariant() }
    $sub = ''
    if ($pos.Count -ge 2) { $sub = $pos[1].ToLowerInvariant() }
    $rest = @()
    if ($pos.Count -ge 3) { $rest = @($pos[2..($pos.Count - 1)]) }
    if ($flags.ContainsKey('help')) { $cmd = 'help' }

    switch ($cmd) {
        ''         { if (Test-LtcInteractive) { return (Invoke-LtcMenu) } else { return (Show-LtcHelp) } }
        'help'     { return (Show-LtcHelp) }
        '-h'       { return (Show-LtcHelp) }
        'version'  { return (Invoke-LtcCmdVersion) }
        'status'   { return (Invoke-LtcCmdStatus -Flags $flags) }
        'doctor'   { return (Invoke-LtcCmdDoctor -Flags $flags) }
        'scan'     { return (Invoke-LtcCmdScan -Flags $flags) }
        'monitor'  { return (Invoke-LtcCmdMonitor -Flags $flags) }
        'report'   { return (Invoke-LtcCmdReport) }
        'network'  { return (Invoke-LtcCmdNetwork -Sub $sub -Flags $flags) }
        'proxy'    { return (Invoke-LtcCmdProxy -Sub $sub -Flags $flags) }
        'apps'     { return (Invoke-LtcCmdApps -Sub $sub -Rest $rest -Flags $flags) }
        'launch'   { return (Invoke-LtcCmdLaunch -AppId $sub -Flags $flags) }
        'wsl'      { return (Invoke-LtcCmdWsl -Sub $sub -Flags $flags) }
        'ai'       { return (Invoke-LtcCmdAi -Sub $sub -Rest $rest -Flags $flags) }
        'mcp'      { return (Invoke-LtcCmdMcp -Sub $sub -Rest $rest -Flags $flags) }
        'plugin'   { return (Invoke-LtcCmdPlugin -Sub $sub -Rest $rest -Flags $flags) }
        'server'   { return (Invoke-LtcCmdServer -Sub $sub -Rest $rest -Flags $flags) }
        'secret'   { return (Invoke-LtcCmdSecret -Sub $sub -Rest $rest -Flags $flags) }
        'security' { return (Invoke-LtcCmdSecurity -Sub $sub -Rest $rest -Flags $flags) }
        'backup'   { return (Invoke-LtcCmdBackup -Sub $sub -Rest $rest -Flags $flags) }
        'restore'  { return (Invoke-LtcCmdRestore -Id $sub -Flags $flags) }
        'connect'  { return (Invoke-LtcCmdConnect -AppId $sub -Flags $flags) }
        'capabilities' { return (Invoke-LtcCmdCapabilities) }
        'install'  { return (Invoke-LtcInstall -Yes:$flags.ContainsKey('yes')) }
        'uninstall' { return (Invoke-LtcUninstall -Yes:$flags.ContainsKey('yes') -Purge:$flags.ContainsKey('purge')) }
        default {
            Write-LtcFail ("Comando desconocido: '$cmd'. Use 'ltc help'.")
            return $script:LtcExit.USAGE
        }
    }
}
