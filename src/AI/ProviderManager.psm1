# Proveedores de IA: prueba de alcance y autenticacion de la URL base configurada.
# No inventa endpoints de modelos. Las claves se leen de DPAPI solo en memoria y nunca se muestran.

function Get-LtcProviders {
    return @((Get-LtcConfig -Name 'providers.json').providers)
}

function Find-LtcProvider {
    param([Parameter(Mandatory = $true)][string]$Id)
    return (Get-LtcProviders | Where-Object { $_.id -eq $Id } | Select-Object -First 1)
}

function ConvertTo-LtcWebExceptionCode {
    param($Status)
    switch ([string]$Status) {
        'Timeout'                       { return 'TIMEOUT' }
        'ConnectFailure'                { return 'CONNECT_FAILED' }
        'NameResolutionFailure'         { return 'DNS_FAILED' }
        'ProxyNameResolutionFailure'    { return 'PROXY_UNREACHABLE' }
        'SecureChannelFailure'          { return 'TLS_FAILED' }
        'TrustFailure'                  { return 'TLS_FAILED' }
        default                         { return 'NETWORK_ERROR' }
    }
}

# Construye la cabecera de autenticacion en memoria. Devuelve $null si falta el secreto.
function Get-LtcProviderAuthHeader {
    param($Provider)
    $scheme = [string]$Provider.authScheme
    if ($scheme -eq 'none') { return @{} }
    if (-not (Test-LtcSecret -Name ([string]$Provider.secretName))) { return $null }
    $plain = Get-LtcSecretPlain -Name ([string]$Provider.secretName)
    if ($scheme -eq 'bearer') { return @{ 'Authorization' = ('Bearer ' + $plain) } }
    if ($scheme -eq 'x-api-key') { return @{ 'x-api-key' = $plain } }
    return $null
}

# Prueba la URL base. route: 'direct' (sin proxy del sistema) o 'psiphon' (solo con proxy HTTP validado).
function Test-LtcProvider {
    param([Parameter(Mandatory = $true)]$Provider, $VerifiedHttpProxy = $null, [int]$TimeoutMs = 8000)
    $result = [pscustomobject]@{
        Id = [string]$Provider.id; Name = [string]$Provider.name; Route = [string]$Provider.route
        BaseUrl = [string]$Provider.baseUrl; StatusCode = $null; Classification = ''; Message = ''; CheckedAt = (Get-Date).ToString('o')
    }
    if ([string]::IsNullOrEmpty($Provider.baseUrl)) { $result.Classification = 'NO_BASE_URL'; $result.Message = 'Sin URL base configurada.'; return $result }
    if ($Provider.route -eq 'psiphon' -and -not $VerifiedHttpProxy) {
        $result.Classification = 'PROXY_NOT_VERIFIED'
        $result.Message = 'La ruta exige proxy de Psiphon validado. No se usa conexion directa como alternativa.'
        return $result
    }
    $auth = Get-LtcProviderAuthHeader -Provider $Provider
    if ($null -eq $auth) {
        $result.Classification = 'SECRET_MISSING'
        $result.Message = "Falta el secreto '$($Provider.secretName)' (ltc secret set). No se envio ninguna peticion."
        return $result
    }
    try {
        $req = [System.Net.HttpWebRequest]::Create([string]$Provider.baseUrl)
        $req.Method = 'GET'
        $req.Timeout = $TimeoutMs
        $req.ReadWriteTimeout = $TimeoutMs
        $req.AllowAutoRedirect = $false
        $req.UserAgent = 'LTC/' + (Get-LtcVersion)
        if ($Provider.route -eq 'psiphon') {
            $req.Proxy = New-Object System.Net.WebProxy(('http://{0}:{1}' -f $VerifiedHttpProxy.Host, $VerifiedHttpProxy.Port))
        } else {
            $req.Proxy = $null
        }
        foreach ($k in $auth.Keys) { $req.Headers.Add($k, [string]$auth[$k]) }
        $code = $null
        try {
            $resp = [System.Net.HttpWebResponse]$req.GetResponse()
            $code = [int]$resp.StatusCode
            $resp.Close()
        } catch [System.Net.WebException] {
            if ($_.Exception.Response) {
                $code = [int]([System.Net.HttpWebResponse]$_.Exception.Response).StatusCode
                $_.Exception.Response.Close()
            } else {
                $result.Classification = ConvertTo-LtcWebExceptionCode -Status $_.Exception.Status
                $result.Message = 'Fallo de red: ' + $_.Exception.Status
                return $result
            }
        }
        $meaning = Get-LtcHttpStatusMeaning -Status $code
        $result.StatusCode = $code
        $result.Classification = $meaning.Code
        $result.Message = $meaning.Message + ' (Solo alcance de la URL base; no valida modelos.)'
        return $result
    } catch {
        $result.Classification = 'NETWORK_ERROR'
        $result.Message = 'Error: ' + (Hide-LtcSecrets -Text $_.Exception.Message)
        return $result
    }
}

function Save-LtcProviderStatus {
    param($Results)
    $path = Get-LtcPath 'data/provider-status.json'
    $json = ConvertTo-Json -InputObject @($Results) -Depth 5
    [System.IO.File]::WriteAllText($path, $json, (New-Object System.Text.UTF8Encoding($false)))
}
