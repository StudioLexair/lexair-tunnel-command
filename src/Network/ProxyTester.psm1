# Pruebas reales de proxy HTTP y SOCKS5. Solo via el proxy indicado: nunca usa conexion directa como alternativa.
# Clasificacion: 204 del destino de comprobacion = salida verificada. Cualquier otra cosa no lo es.

function Get-LtcHttpStatusMeaning {
    param([Parameter(Mandatory = $true)][int]$Status)
    $code = 'UNKNOWN_STATUS'
    $msg = "Codigo HTTP $Status no reconocido."
    switch ($Status) {
        200 { $code = 'RESPONSE_UNVERIFIED'; $msg = '200 recibido: no se puede confirmar que proceda del destino (puede ser una pagina del proxy).' }
        204 { $code = 'OK_VERIFIED'; $msg = '204 del destino de comprobacion a traves del proxy.' }
        301 { $code = 'REDIRECTED'; $msg = 'Redireccion 301: no se considera verificacion.' }
        302 { $code = 'REDIRECTED'; $msg = 'Redireccion 302: no se considera verificacion.' }
        307 { $code = 'REDIRECTED'; $msg = 'Redireccion 307: no se considera verificacion.' }
        308 { $code = 'REDIRECTED'; $msg = 'Redireccion 308: no se considera verificacion.' }
        400 { $code = 'HTTP_400'; $msg = '400: peticion no valida para el servidor.' }
        401 { $code = 'HTTP_401_SERVER_AUTH'; $msg = '401: el servidor respondio y rechazo la autenticacion. No indica fallo del tunel.' }
        403 { $code = 'HTTP_403_REJECTED'; $msg = '403: el destino rechazo la peticion. No demuestra que Psiphon este desconectado.' }
        407 { $code = 'PROXY_AUTH_REQUIRED'; $msg = '407: el proxy exige autenticacion o hay intermediacion. Analizar por separado.' }
        429 { $code = 'RATE_LIMITED'; $msg = '429: limite de peticiones alcanzado.' }
        500 { $code = 'HTTP_500'; $msg = '500: error interno del servidor.' }
        502 { $code = 'HTTP_502_BAD_GATEWAY'; $msg = '502: puerta de enlace incorrecta; puede indicar fallo del proxy o del tunel.' }
        503 { $code = 'HTTP_503_UNAVAILABLE'; $msg = '503: servicio no disponible temporalmente.' }
    }
    if ($code -eq 'UNKNOWN_STATUS') {
        if ($Status -ge 300 -and $Status -lt 400) { $code = 'REDIRECTED'; $msg = "Redireccion $Status." }
        elseif ($Status -ge 500 -and $Status -le 599) { $code = 'HTTP_5XX'; $msg = "Error de servidor $Status." }
    }
    return [pscustomobject]@{ Code = $code; Status = $Status; Message = $msg }
}

function New-LtcProbeResult {
    param([string]$Type, [string]$EndpointHost, [int]$Port)
    return [pscustomobject]@{
        Type           = $Type
        Endpoint       = ('{0}:{1}' -f $EndpointHost, $Port)
        Host           = $EndpointHost
        Port           = $Port
        Connected      = $false
        Classification = 'NOT_TESTED'
        Status         = $null
        Verified       = $false
        Message        = ''
    }
}

function Read-LtcLine {
    param($Stream, [int]$Max = 2048)
    $sb = New-Object System.Text.StringBuilder
    while ($sb.Length -lt $Max) {
        $b = $Stream.ReadByte()
        if ($b -lt 0 -or $b -eq 10) { break }
        [void]$sb.Append([char]$b)
    }
    return $sb.ToString().TrimEnd([char]13)
}

function Read-LtcExact {
    param($Stream, [int]$Count)
    $buf = New-Object byte[] $Count
    $off = 0
    while ($off -lt $Count) {
        $n = $Stream.Read($buf, $off, $Count - $off)
        if ($n -le 0) { throw 'Conexion cerrada por el proxy.' }
        $off += $n
    }
    return ,$buf
}

# Interpreta la linea de estado HTTP y completa el resultado.
function Set-LtcStatusLineResult {
    param($Result, [string]$StatusLine)
    if ([string]::IsNullOrEmpty($StatusLine) -or $StatusLine -notmatch '^HTTP/\d(\.\d)?\s+(\d{3})') {
        $Result.Classification = 'NO_HTTP_RESPONSE'
        $Result.Message = 'El puerto respondio pero no con HTTP valido.'
        return $Result
    }
    $status = [int]$matches[2]
    $meaning = Get-LtcHttpStatusMeaning -Status $status
    $Result.Status = $status
    $Result.Classification = $meaning.Code
    $Result.Message = $meaning.Message
    $Result.Verified = ($meaning.Code -eq 'OK_VERIFIED')
    return $Result
}

function Set-LtcTransportFailure {
    param($Result, $Exception)
    if ($Exception -is [System.TimeoutException]) {
        $Result.Classification = 'CONNECT_TIMEOUT'
        $Result.Message = 'Tiempo agotado al conectar con el puerto.'
    } elseif (-not $Result.Connected) {
        $Result.Classification = 'CONNECT_REFUSED'
        $Result.Message = 'Puerto cerrado o sin escucha en 127.0.0.1 / host indicado.'
    } else {
        $Result.Classification = 'NO_RESPONSE'
        $Result.Message = 'Conectado, pero sin respuesta valida dentro del tiempo: ' + $Exception.Message
    }
    return $Result
}

# Prueba un proxy HTTP enviando una peticion absoluta al destino de comprobacion.
function Test-LtcHttpProxy {
    param(
        [Parameter(Mandatory = $true)][string]$ProxyHost,
        [Parameter(Mandatory = $true)][int]$Port,
        [Parameter(Mandatory = $true)]$Probe
    )
    $r = New-LtcProbeResult -Type 'HTTP' -EndpointHost $ProxyHost -Port $Port
    $client = $null
    try {
        $client = Open-LtcTcpClient -TargetHost $ProxyHost -Port $Port -TimeoutMs ([int]$Probe.timeoutMs)
        $r.Connected = $true
        $stream = $client.GetStream()
        $req = "GET http://$($Probe.targetHost):$($Probe.targetPort)$($Probe.targetPath) HTTP/1.1`r`n" +
               "Host: $($Probe.targetHost)`r`n" +
               "User-Agent: LTC/$(Get-LtcVersion)`r`n" +
               "Connection: close`r`n`r`n"
        $bytes = [System.Text.Encoding]::ASCII.GetBytes($req)
        $stream.Write($bytes, 0, $bytes.Length)
        $stream.Flush()
        $line = Read-LtcLine -Stream $stream
        return (Set-LtcStatusLineResult -Result $r -StatusLine $line)
    } catch {
        return (Set-LtcTransportFailure -Result $r -Exception $_.Exception)
    } finally {
        if ($client) { $client.Close() }
    }
}

$script:LtcSocksReplyNames = @{
    1 = 'SOCKS_GENERAL_FAILURE'; 2 = 'SOCKS_NOT_ALLOWED'; 3 = 'SOCKS_NETWORK_UNREACHABLE'
    4 = 'SOCKS_HOST_UNREACHABLE'; 5 = 'SOCKS_CONNECTION_REFUSED'; 6 = 'SOCKS_TTL_EXPIRED'
    7 = 'SOCKS_COMMAND_NOT_SUPPORTED'; 8 = 'SOCKS_ADDRESS_NOT_SUPPORTED'
}

# Lee la direccion BND.ADDR/BND.PORT de la respuesta CONNECT para dejar el flujo limpio.
function Read-LtcSocksBoundAddress {
    param($Stream, [int]$Atyp)
    switch ($Atyp) {
        1 { $null = Read-LtcExact -Stream $Stream -Count 6 }
        4 { $null = Read-LtcExact -Stream $Stream -Count 18 }
        3 {
            $len = (Read-LtcExact -Stream $Stream -Count 1)[0]
            $null = Read-LtcExact -Stream $Stream -Count ($len + 2)
        }
        default { throw "ATYP desconocido en respuesta SOCKS: $Atyp" }
    }
}

# Prueba un proxy SOCKS5 sin autenticacion: saludo, CONNECT por nombre de dominio y peticion HTTP.
function Test-LtcSocks5Proxy {
    param(
        [Parameter(Mandatory = $true)][string]$ProxyHost,
        [Parameter(Mandatory = $true)][int]$Port,
        [Parameter(Mandatory = $true)]$Probe
    )
    $r = New-LtcProbeResult -Type 'SOCKS5' -EndpointHost $ProxyHost -Port $Port
    $client = $null
    try {
        $client = Open-LtcTcpClient -TargetHost $ProxyHost -Port $Port -TimeoutMs ([int]$Probe.timeoutMs)
        $r.Connected = $true
        $stream = $client.GetStream()
        $stream.Write([byte[]](5, 1, 0), 0, 3)
        $greet = Read-LtcExact -Stream $stream -Count 2
        if ($greet[0] -ne 5) { $r.Classification = 'SOCKS_NO_VALID_REPLY'; $r.Message = 'Respuesta de saludo no SOCKS5.'; return $r }
        if ($greet[1] -eq 0xFF) { $r.Classification = 'SOCKS_NO_ACCEPTABLE_METHOD'; $r.Message = 'El proxy no acepta el metodo sin autenticacion.'; return $r }
        if ($greet[1] -eq 2) { $r.Classification = 'SOCKS_AUTH_REQUIRED'; $r.Message = 'El proxy SOCKS5 exige usuario y contrasena (LTC no envia credenciales).'; return $r }
        if ($greet[1] -ne 0) { $r.Classification = 'SOCKS_NO_VALID_REPLY'; $r.Message = 'Metodo de autenticacion desconocido.'; return $r }

        $hostBytes = [System.Text.Encoding]::ASCII.GetBytes([string]$Probe.targetHost)
        $portNum = [int]$Probe.targetPort
        $hiByte = ($portNum -shr 8) -band 0xFF
        $loByte = $portNum -band 0xFF
        $portBytes = [byte[]]@($hiByte, $loByte)
        $connect = New-Object System.Collections.Generic.List[byte]
        foreach ($b in @(5, 1, 0, 3, $hostBytes.Length)) { $connect.Add([byte]$b) }
        $connect.AddRange($hostBytes)
        $connect.AddRange($portBytes)
        $cbytes = $connect.ToArray()
        $stream.Write($cbytes, 0, $cbytes.Length)
        $rep = Read-LtcExact -Stream $stream -Count 4
        if ($rep[0] -ne 5) { $r.Classification = 'SOCKS_NO_VALID_REPLY'; $r.Message = 'Respuesta CONNECT no SOCKS5.'; return $r }
        if ($rep[1] -ne 0) {
            $name = $script:LtcSocksReplyNames[[int]$rep[1]]
            if (-not $name) { $name = 'SOCKS_CONNECT_FAILED' }
            $r.Classification = $name
            $r.Message = "CONNECT rechazado por el proxy SOCKS5 (codigo $($rep[1]))."
            return $r
        }
        Read-LtcSocksBoundAddress -Stream $stream -Atyp $rep[3]

        $req = "GET $($Probe.targetPath) HTTP/1.1`r`nHost: $($Probe.targetHost)`r`nUser-Agent: LTC/$(Get-LtcVersion)`r`nConnection: close`r`n`r`n"
        $hb = [System.Text.Encoding]::ASCII.GetBytes($req)
        $stream.Write($hb, 0, $hb.Length)
        $stream.Flush()
        $line = Read-LtcLine -Stream $stream
        return (Set-LtcStatusLineResult -Result $r -StatusLine $line)
    } catch {
        return (Set-LtcTransportFailure -Result $r -Exception $_.Exception)
    } finally {
        if ($client) { $client.Close() }
    }
}

# Valida y normaliza una direccion "host:puerto" (acepta prefijos http:// socks5:// socks5h://).
function ConvertTo-LtcEndpoint {
    param([Parameter(Mandatory = $true)][string]$Text)
    $t = $Text.Trim()
    $t = $t -replace '^[a-zA-Z0-9]+://', ''
    $t = $t.TrimEnd('/')
    if ($t -notmatch '^(\[[0-9a-fA-F:]+\]|[A-Za-z0-9\.\-]+):(\d{1,5})$') { return $null }
    $h = $matches[1].Trim('[', ']')
    $port = [int]$matches[2]
    if ($port -lt 1 -or $port -gt 65535) { return $null }
    return [pscustomobject]@{ Host = $h; Port = $port }
}
