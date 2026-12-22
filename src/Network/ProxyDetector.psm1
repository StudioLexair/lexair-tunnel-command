# Deteccion de Psiphon: instalacion, procesos, puertos en escucha y candidatos de proxy.
# Cada candidato se valida con una prueba real. Los puertos de config/settings.json son solo pistas.

function Find-LtcPsiphonInstall {
    param([Parameter(Mandatory = $true)]$Settings)
    $evidence = @()
    foreach ($c in @($Settings.psiphon.installCandidates)) {
        $path = [Environment]::ExpandEnvironmentVariables([string]$c)
        if ($path -and (Test-Path -LiteralPath $path -PathType Leaf)) { $evidence += ('Archivo: ' + $path) }
    }
    $roots = @(
        'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall',
        'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall',
        'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall'
    )
    foreach ($root in $roots) {
        try {
            if (-not (Test-Path -LiteralPath $root)) { continue }
            foreach ($k in @(Get-ChildItem -LiteralPath $root -ErrorAction Stop)) {
                $dn = (Get-ItemProperty -LiteralPath $k.PSPath -ErrorAction SilentlyContinue).DisplayName
                if ($dn -and $dn -match 'psiphon') { $evidence += ('Registro: ' + $dn) }
            }
        } catch {
            Write-LtcLog -Level DEBUG -Message ('Lectura de desinstalacion omitida: ' + $_.Exception.Message)
        }
    }
    return [pscustomobject]@{ Installed = ($evidence.Count -gt 0); Evidence = @($evidence) }
}

function Find-LtcPsiphonProcesses {
    param([Parameter(Mandatory = $true)]$Settings)
    $names = @($Settings.psiphon.processNames)
    $out = @()
    try {
        foreach ($p in @(Get-Process -ErrorAction Stop)) {
            if ($names -contains $p.ProcessName) {
                $path = $null
                try { $path = $p.Path } catch { $path = $null }
                $out += [pscustomobject]@{ Id = $p.Id; Name = $p.ProcessName; Path = $path }
            }
        }
    } catch {
        Write-LtcLog -Level WARNING -Message ('No se pudieron listar procesos: ' + $_.Exception.Message)
    }
    return @($out)
}

# Convierte la salida de "netstat -ano -p TCP" en endpoints en escucha de los PID indicados.
function ConvertFrom-LtcNetstat {
    param([string[]]$Lines, [int[]]$ProcessIds)
    $res = @()
    foreach ($l in $Lines) {
        if ($l -notmatch 'LISTENING') { continue }
        $parts = @($l.Trim() -split '\s+')
        if ($parts.Count -lt 5) { continue }
        $pid2 = 0
        if (-not [int]::TryParse($parts[4], [ref]$pid2)) { continue }
        if ($ProcessIds -notcontains $pid2) { continue }
        $local = $parts[1]
        $idx = $local.LastIndexOf(':')
        if ($idx -lt 0) { continue }
        $port = 0
        if (-not [int]::TryParse($local.Substring($idx + 1), [ref]$port)) { continue }
        $addr = $local.Substring(0, $idx).Trim('[', ']')
        $res += [pscustomobject]@{ Address = $addr; Port = $port; Pid = $pid2 }
    }
    return @($res)
}

function Get-LtcListeningEndpoints {
    param([int[]]$ProcessIds)
    if (-not $ProcessIds -or $ProcessIds.Count -eq 0) { return @() }
    $cmd = Get-Command -Name Get-NetTCPConnection -ErrorAction SilentlyContinue
    if ($cmd) {
        try {
            $conns = @(Get-NetTCPConnection -State Listen -ErrorAction Stop)
            return @($conns | Where-Object { $ProcessIds -contains $_.OwningProcess } | ForEach-Object {
                [pscustomobject]@{ Address = [string]$_.LocalAddress; Port = [int]$_.LocalPort; Pid = [int]$_.OwningProcess }
            })
        } catch {
            Write-LtcLog -Level WARNING -Message ('Get-NetTCPConnection fallo, uso netstat: ' + $_.Exception.Message)
        }
    }
    try {
        $lines = @(& netstat.exe -ano -p TCP 2>$null)
        return (ConvertFrom-LtcNetstat -Lines $lines -ProcessIds $ProcessIds)
    } catch {
        return @()
    }
}

# Solo se sondean destinos de bucle local: nunca interfaces de red externas.
function Get-LtcLoopbackHost {
    param([string]$Address)
    switch ($Address) {
        '127.0.0.1' { return '127.0.0.1' }
        'localhost' { return '127.0.0.1' }
        '0.0.0.0'   { return '127.0.0.1' }
        '::'        { return '127.0.0.1' }
        '::1'       { return '127.0.0.1' }
        '*'         { return '127.0.0.1' }
        default     { return $null }
    }
}

# Reune candidatos. Orden de prioridad: manual > Windows/WinHTTP > puertos de Psiphon > pistas de configuracion.
function Get-LtcProxyCandidates {
    param([Parameter(Mandatory = $true)]$Settings, $Listening = @(), $WindowsProxy = $null)
    $list = New-Object System.Collections.ArrayList
    $seen = @{}
    $add = {
        param($EpHost, $Port, $Type, $Source)
        $key = '{0}:{1}' -f $EpHost, $Port
        if ($seen.ContainsKey($key)) { return }
        $seen[$key] = $true
        [void]$list.Add([pscustomobject]@{ Host = $EpHost; Port = [int]$Port; Type = $Type; Source = $Source })
    }
    $manual = $Settings.psiphon.manualProxy
    if ($manual -and $manual.http) {
        $ep = ConvertTo-LtcEndpoint -Text ([string]$manual.http)
        if ($ep) { & $add $ep.Host $ep.Port 'HTTP' 'manual' }
    }
    if ($manual -and $manual.socks) {
        $ep = ConvertTo-LtcEndpoint -Text ([string]$manual.socks)
        if ($ep) { & $add $ep.Host $ep.Port 'SOCKS5' 'manual' }
    }
    if ($WindowsProxy -and $WindowsProxy.Available -and $WindowsProxy.Enabled) {
        foreach ($e in @($WindowsProxy.Endpoints)) { & $add $e.Host $e.Port $e.Type 'windows-proxy' }
    }
    foreach ($l in @($Listening)) {
        $h = Get-LtcLoopbackHost -Address ([string]$l.Address)
        if ($h) { & $add $h $l.Port 'AUTO' 'listening-port' }
    }
    foreach ($name in @('http', 'socks')) {
        $port = $Settings.psiphon.hintPorts.$name
        if ($port) {
            $t = 'HTTP'
            if ($name -eq 'socks') { $t = 'SOCKS5' }
            & $add '127.0.0.1' $port $t 'hint'
        }
    }
    return @($list.ToArray())
}

# Ejecuta la prueba adecuada. Tipo AUTO: prueba HTTP y, si no hay respuesta HTTP valida, prueba SOCKS5.
function Invoke-LtcProxyProbe {
    param([Parameter(Mandatory = $true)]$Candidate, [Parameter(Mandatory = $true)]$Settings)
    $probe = @{
        targetHost = $Settings.proxyTest.targetHost
        targetPort = $Settings.proxyTest.targetPort
        targetPath = $Settings.proxyTest.targetPath
        timeoutMs  = $Settings.proxyTest.timeoutMs
    }
    $probe = [pscustomobject]$probe
    if ($Candidate.Type -eq 'HTTP') { return (Test-LtcHttpProxy -ProxyHost $Candidate.Host -Port $Candidate.Port -Probe $probe) }
    if ($Candidate.Type -eq 'SOCKS5') { return (Test-LtcSocks5Proxy -ProxyHost $Candidate.Host -Port $Candidate.Port -Probe $probe) }
    $http = Test-LtcHttpProxy -ProxyHost $Candidate.Host -Port $Candidate.Port -Probe $probe
    if ($http.Verified -or $http.Classification -notin @('CONNECT_REFUSED', 'CONNECT_TIMEOUT', 'NO_HTTP_RESPONSE', 'NO_RESPONSE')) {
        return $http
    }
    if (-not $http.Connected) { return $http }
    $socks = Test-LtcSocks5Proxy -ProxyHost $Candidate.Host -Port $Candidate.Port -Probe $probe
    # Solo se devuelve SOCKS5 si el proxy habla SOCKS5 (aunque sea para rechazar). Si no, prevalece la prueba HTTP.
    if ($socks.Verified -or ($socks.Classification -like 'SOCKS_*' -and $socks.Classification -ne 'SOCKS_NO_VALID_REPLY')) { return $socks }
    return $http
}

# Traduce las pruebas a un estado. Nunca afirma "desconectado" sin evidencia.
function Resolve-LtcPsiphonState {
    param([bool]$Installed, [bool]$Running, $Results = @())
    $res = @($Results)
    if (@($res | Where-Object { $_.Verified }).Count -gt 0) { return 'TUNEL_VERIFICADO' }
    if (@($res | Where-Object { $_.Classification -eq 'PROXY_AUTH_REQUIRED' }).Count -gt 0) { return 'PROXY_REQUIERE_AUTENTICACION' }
    if (@($res | Where-Object { $_.Classification -eq 'HTTP_401_SERVER_AUTH' }).Count -gt 0) { return 'SERVIDOR_RECHAZO_401' }
    if (@($res | Where-Object { $_.Classification -eq 'HTTP_403_REJECTED' }).Count -gt 0) { return 'SOLICITUD_RECHAZADA_403' }
    if (@($res | Where-Object { $_.Connected }).Count -gt 0) { return 'PROXY_ACCESIBLE_SIN_SALIDA' }
    if ($Running) { return 'TUNEL_NO_CONFIRMADO' }
    if ($Installed) { return 'INSTALADO_NO_EJECUTANDOSE' }
    return 'NO_DETECTADO'
}

function Get-LtcPsiphonReport {
    param([Parameter(Mandatory = $true)]$Settings)
    $install = Find-LtcPsiphonInstall -Settings $Settings
    $procs = @(Find-LtcPsiphonProcesses -Settings $Settings)
    $pids = @($procs | ForEach-Object { [int]$_.Id })
    $listening = @(Get-LtcListeningEndpoints -ProcessIds $pids)
    $winProxy = Get-LtcWindowsProxy
    $candidates = @(Get-LtcProxyCandidates -Settings $Settings -Listening $listening -WindowsProxy $winProxy)
    $results = @()
    foreach ($c in $candidates) {
        $results += (Invoke-LtcProxyProbe -Candidate $c -Settings $Settings)
    }
    $running = ($procs.Count -gt 0)
    $state = Resolve-LtcPsiphonState -Installed ($install.Installed -or $running) -Running $running -Results $results
    $verified = @($results | Where-Object { $_.Verified }) | Select-Object -First 1
    return [pscustomobject]@{
        State           = $state
        Installed       = [bool]($install.Installed -or $running)
        InstallEvidence = $install.Evidence
        Running         = $running
        Processes       = $procs
        ListeningPorts  = $listening
        Candidates      = $candidates
        Results         = $results
        Verified        = $verified
    }
}
