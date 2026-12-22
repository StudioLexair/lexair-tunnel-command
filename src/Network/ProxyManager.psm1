# Estado del proxy de Windows, WinHTTP y variables de entorno.
# Esta version solo LEE configuracion. Los cambios requieren autorizacion explicita (ver Commands/Proxy.psm1).

function ConvertFrom-LtcProxyString {
    param([string]$Text)
    $out = @()
    if ([string]::IsNullOrWhiteSpace($Text)) { return $out }
    foreach ($part in @($Text -split ';')) {
        $p = $part.Trim()
        if (-not $p) { continue }
        $scheme = 'http'
        $value = $p
        if ($p -match '^([a-zA-Z0-9]+)=(.+)$') { $scheme = $matches[1].ToLowerInvariant(); $value = $matches[2] }
        $type = $null
        if ($scheme -eq 'http' -or $scheme -eq 'https') { $type = 'HTTP' }
        elseif ($scheme -eq 'socks' -or $scheme -eq 'socks5') { $type = 'SOCKS5' }
        if (-not $type) { continue }
        $ep = ConvertTo-LtcEndpoint -Text $value
        if ($ep) { $out += [pscustomobject]@{ Type = $type; Host = $ep.Host; Port = $ep.Port; Raw = $value } }
    }
    return @($out)
}

function Get-LtcWindowsProxy {
    $key = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
    try {
        $p = Get-ItemProperty -LiteralPath $key -ErrorAction Stop
    } catch {
        return [pscustomobject]@{ Available = $false; Enabled = $false; Server = ''; Override = ''; AutoConfigUrl = ''; Endpoints = @(); Error = $_.Exception.Message }
    }
    $enabled = ([int]$p.ProxyEnable -eq 1)
    $server = [string]$p.ProxyServer
    $eps = @()
    if ($enabled) { $eps = @(ConvertFrom-LtcProxyString -Text $server) }
    return [pscustomobject]@{
        Available     = $true
        Enabled       = $enabled
        Server        = $server
        Override      = [string]$p.ProxyOverride
        AutoConfigUrl = [string]$p.AutoConfigURL
        Endpoints     = $eps
        Error         = $null
    }
}

# Lee WinHTTP con netsh. Patrones en ingles y espanol (la salida depende del idioma de Windows).
function Get-LtcWinHttpProxy {
    try {
        $out = [string]::Join("`n", @(& netsh.exe winhttp show proxy 2>$null))
    } catch {
        return [pscustomobject]@{ Available = $false; Direct = $false; Server = ''; Endpoints = @() }
    }
    if ($out -match '(?i)Direct access|Acceso directo') {
        return [pscustomobject]@{ Available = $true; Direct = $true; Server = ''; Endpoints = @() }
    }
    $server = ''
    if ($out -match '(?im)(?:Proxy Server\(s\)|Servidor\(es\) proxy)\s*:\s*(.+)$') { $server = $matches[1].Trim() }
    return [pscustomobject]@{ Available = $true; Direct = ($server -eq ''); Server = $server; Endpoints = @(ConvertFrom-LtcProxyString -Text $server) }
}

# Variables de entorno para un proceso hijo. El trafico de bucle local nunca pasa por el proxy.
function Get-LtcProxyEnvironment {
    param(
        $HttpEndpoint = $null,
        $SocksEndpoint = $null,
        [string[]]$Bypass = @('localhost', '127.0.0.1', '::1'),
        [switch]$PreferSocks
    )
    $envs = @{}
    if ($HttpEndpoint) {
        $u = 'http://{0}:{1}' -f $HttpEndpoint.Host, $HttpEndpoint.Port
        foreach ($k in @('HTTP_PROXY', 'HTTPS_PROXY', 'http_proxy', 'https_proxy')) { $envs[$k] = $u }
    }
    if ($SocksEndpoint -and $PreferSocks) {
        # socks5h: la resolucion DNS tambien pasa por el proxy.
        $s = 'socks5h://{0}:{1}' -f $SocksEndpoint.Host, $SocksEndpoint.Port
        foreach ($k in @('ALL_PROXY', 'all_proxy')) { $envs[$k] = $s }
    }
    $noProxy = ($Bypass -join ',')
    $envs['NO_PROXY'] = $noProxy
    $envs['no_proxy'] = $noProxy
    return $envs
}

# Describe los cambios que haria "proxy enable". No modifica nada.
function Get-LtcProxyPlan {
    param($Verified)
    $win = Get-LtcWindowsProxy
    $lines = @()
    $lines += 'Copia de seguridad previa: HKCU\...\Internet Settings (ProxyEnable, ProxyServer, ProxyOverride, AutoConfigURL).'
    if ($win.Available) {
        $lines += ('Estado actual: ProxyEnable={0}, ProxyServer="{1}"' -f [int]$win.Enabled, $win.Server)
    } else {
        $lines += 'No se puede leer el proxy de Windows en este sistema.'
    }
    if (-not $Verified) {
        $lines += 'Bloqueado: no hay un proxy de Psiphon validado con salida comprobada.'
        return $lines
    }
    $lines += ('Cambio propuesto: ProxyEnable=1, ProxyServer="{0}:{1}"' -f $Verified.Host, $Verified.Port)
    $lines += 'No se modifica WinHTTP, firewall, politicas ni claves de Claude/FreeLLMAPI/Arena/WSL.'
    $lines += 'Accion real no disponible en v0.2.0: requiere autorizacion explicita del usuario.'
    return $lines
}
