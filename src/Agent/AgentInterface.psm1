# Interfaz para agentes: configuracion y conexion sin preguntas, con salida JSON y codigos de salida estables.
# Nada de esto cambia el sistema: solo escribe archivos de LTC (data/, config/*.local.json) y lanza la app elegida.

$script:LtcLoopbackHosts = @('127.0.0.1', 'localhost')

function Set-LtcManualProxy {
    param([string]$HttpProxy, [string]$SocksProxy)
    $errs = @()
    $manual = [ordered]@{ http = $null; socks = $null }
    foreach ($pair in @(@('http', $HttpProxy), @('socks', $SocksProxy))) {
        $text = [string]$pair[1]
        if (-not $text) { continue }
        $ep = ConvertTo-LtcEndpoint -Text $text
        if (-not $ep) { $errs += "endpoint no valido para $($pair[0]): use host:puerto"; continue }
        if ($script:LtcLoopbackHosts -notcontains $ep.Host) { $errs += "$($pair[0]): solo se acepta 127.0.0.1 o localhost (proxy local de Psiphon)"; continue }
        $manual[$pair[0]] = ('{0}:{1}' -f $ep.Host, $ep.Port)
    }
    if ($errs.Count -gt 0) { return $errs }
    if (-not $manual.http -and -not $manual.socks) { return @('indique --http-proxy, --socks-proxy o ambos') }
    $file = Get-LtcPath 'data/settings.local.json'
    $dir = Split-Path -Parent $file
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $json = ConvertTo-Json -InputObject ([ordered]@{ schemaVersion = 1; psiphon = [ordered]@{ manualProxy = $manual } }) -Depth 6
    [System.IO.File]::WriteAllText($file, $json, (New-Object System.Text.UTF8Encoding($false)))
    return @()
}

function Clear-LtcManualProxy {
    $file = Get-LtcPath 'data/settings.local.json'
    if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file -Force }
}

function Set-LtcAppPath {
    param([string]$Id, [string]$Exe)
    $def = Find-LtcAppDefinition -Id $Id
    if (-not $def) { return @("aplicacion desconocida: '$Id'") }
    if (-not $Exe -or -not (Test-Path -LiteralPath $Exe -PathType Leaf)) { return @('el ejecutable indicado no existe') }
    $localPath = Get-LtcPath 'config/applications.local.json'
    $others = @()
    if (Test-Path -LiteralPath $localPath -PathType Leaf) {
        $others = @((Read-LtcJsonFile -Path $localPath).apps | Where-Object { $_.id -ne $Id })
    }
    # Copia completa de la definicion (las entradas locales sustituyen a la base).
    $copy = ConvertTo-Json -InputObject $def -Depth 8 | ConvertFrom-Json
    $copy | Add-Member -NotePropertyName paths -NotePropertyValue @((Resolve-Path -LiteralPath $Exe).ProviderPath) -Force
    $json = ConvertTo-Json -InputObject ([ordered]@{ apps = @($others) + @($copy) }) -Depth 8
    [System.IO.File]::WriteAllText($localPath, $json, (New-Object System.Text.UTF8Encoding($false)))
    return @()
}

function Get-LtcConnectStatus {
    param([int]$Code, [bool]$DryRun, [bool]$Socks)
    if ($Code -eq 0 -and $DryRun) { return 'DRY_RUN' }
    if ($Code -eq 0) { return 'LAUNCHED' }
    if ($Code -eq 4 -and $Socks) { return 'SOCKS_NOT_VERIFIED' }
    if ($Code -eq 4) { return 'PROXY_NOT_VERIFIED' }
    return 'ERROR'
}

function New-LtcConnectReport {
    param([string]$AppId, [int]$Code, [bool]$DryRun, [bool]$Socks, $Run)
    $http = $null; $sx = $null; $names = @(); $pid_ = $null
    if ($Run) {
        if ($Run.Http) { $http = $Run.Http.Endpoint }
        if ($Run.Socks) { $sx = $Run.Socks.Endpoint }
        $names = @($Run.EnvNames); $pid_ = $Run.Pid
    }
    return [pscustomobject]@{
        schemaVersion = 1; command = 'connect'; app = $AppId
        status = (Get-LtcConnectStatus -Code $Code -DryRun $DryRun -Socks $Socks); exitCode = $Code
        dryRun = $DryRun; pid = $pid_
        proxy = [pscustomobject]@{ http = $http; socks = $sx }
        envNames = $names
        trafficVerified = $false
        note = 'Configuracion aplicada al proceso. LTC no verifica el trafico de la aplicacion; compruebelo desde la propia app.'
    }
}

function Invoke-LtcCmdConnect {
    param([string]$AppId, $Flags)
    if (-not $AppId) { Write-LtcFail 'Uso: ltc connect <id> [--socks] [--dry-run] [--json]'; return $script:LtcExit.USAGE }
    $json = $Flags.ContainsKey('json'); $socks = $Flags.ContainsKey('socks'); $dry = $Flags.ContainsKey('dry-run')
    $script:LtcLastRun = $null
    $script:LtcQuiet = $json
    try {
        $code = Start-LtcApplication -AppId $AppId -Socks:$socks -DryRun:$dry
    } finally {
        $script:LtcQuiet = $false
    }
    if ($json) {
        Write-LtcJson -Object (New-LtcConnectReport -AppId $AppId -Code $code -DryRun $dry -Socks $socks -Run $script:LtcLastRun)
    }
    return $code
}

function Invoke-LtcCmdProxyManual {
    param([string]$Action, $Flags)
    if ($Action -eq 'clear-manual') { Clear-LtcManualProxy; Write-LtcOk 'Proxy manual eliminado. Se usara la deteccion automatica.'; return $script:LtcExit.OK }
    $errs = @(Set-LtcManualProxy -HttpProxy ([string]$Flags['http-proxy']) -SocksProxy ([string]$Flags['socks-proxy']))
    if ($errs.Count -gt 0) { foreach ($e in $errs) { Write-LtcFail $e }; return $script:LtcExit.USAGE }
    Write-LtcOk 'Proxy manual guardado en data\settings.local.json. Pruebe con: ltc proxy test'
    return $script:LtcExit.OK
}

function Invoke-LtcCmdAppSetPath {
    param($Rest)
    $r = @($Rest)
    if ($r.Count -lt 2) { Write-LtcFail 'Uso: ltc apps set-path <id> <ruta-al-ejecutable>'; return $script:LtcExit.USAGE }
    $errs = @(Set-LtcAppPath -Id ([string]$r[0]) -Exe ([string]$r[1]))
    if ($errs.Count -gt 0) { foreach ($e in $errs) { Write-LtcFail $e }; return $script:LtcExit.USAGE }
    Write-LtcOk "Ruta de '$($r[0])' guardada en config\applications.local.json."
    return $script:LtcExit.OK
}

function Invoke-LtcCmdCapabilities {
    $obj = [pscustomobject]@{
        schemaVersion = 1; tool = 'ltc'; version = (Get-LtcVersion)
        agentMode = [pscustomobject]@{ nonInteractive = $true; jsonFlag = '--json'; stdoutIsJsonOnly = $true; messagesTo = 'stderr' }
        commands = @(
            'status --json', 'doctor --json', 'proxy test --json', 'proxy discover --json',
            'proxy set-manual --http-proxy <127.0.0.1:puerto> [--socks-proxy <127.0.0.1:puerto>]',
            'proxy clear-manual', 'apps list --json', 'apps set-path <id> <ruta-exe>',
            'connect <id> [--socks] [--dry-run] --json', 'secret set <nombre> --stdin',
            'ai providers --json', 'ai test [id] --json', 'backup create [etiqueta]', 'restore <id> --dry-run', 'capabilities --json'
        )
        exitCodes = $script:LtcExit
        safety = @(
            'connect y launch solo lanzan con proxy validado (codigo 4 si no lo hay)',
            'proxy enable|disable solo con --dry-run; no hay cambios de sistema en esta version',
            'los secretos se leen por stdin y se guardan con DPAPI; nunca se imprimen',
            'proxy manual solo acepta 127.0.0.1 o localhost',
            'trafficVerified es siempre false en connect'
        )
    }
    Write-LtcJson -Object $obj
    return $script:LtcExit.OK
}
