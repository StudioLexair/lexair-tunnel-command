# Deteccion de adaptadores, IP, puerta de enlace, DNS y rutas.
# Usa .NET (NetworkInterface) como fuente principal y cmdlets nativos cuando estan disponibles.

function Open-LtcTcpClient {
    param(
        [Parameter(Mandatory = $true)][string]$TargetHost,
        [Parameter(Mandatory = $true)][int]$Port,
        [int]$TimeoutMs = 5000
    )
    $client = New-Object System.Net.Sockets.TcpClient
    try {
        $ar = $client.BeginConnect($TargetHost, $Port, $null, $null)
        if (-not $ar.AsyncWaitHandle.WaitOne($TimeoutMs, $false)) {
            throw (New-Object System.TimeoutException("Tiempo agotado conectando a ${TargetHost}:$Port"))
        }
        $client.EndConnect($ar)
        $client.ReceiveTimeout = $TimeoutMs
        $client.SendTimeout = $TimeoutMs
        return $client
    } catch {
        $client.Close()
        throw
    }
}

function Test-LtcTcpConnect {
    param(
        [Parameter(Mandatory = $true)][string]$TargetHost,
        [Parameter(Mandatory = $true)][int]$Port,
        [int]$TimeoutMs = 3000
    )
    try {
        $c = Open-LtcTcpClient -TargetHost $TargetHost -Port $Port -TimeoutMs $TimeoutMs
        $c.Close()
        return $true
    } catch {
        return $false
    }
}

function Get-LtcAdapterInfo {
    $result = New-Object System.Collections.ArrayList
    try {
        foreach ($nic in [System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
            $props = $nic.GetIPProperties()
            $v4 = @()
            $v6 = @()
            foreach ($u in $props.UnicastAddresses) {
                $a = $u.Address
                if ($a.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork) { $v4 += $a.IPAddressToString }
                elseif ($a.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetworkV6) { $v6 += $a.IPAddressToString }
            }
            $gw = @()
            foreach ($g in $props.GatewayAddresses) {
                if ($g.Address -and $g.Address.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork) {
                    $gw += $g.Address.IPAddressToString
                }
            }
            $dns = @()
            foreach ($d in $props.DnsAddresses) { $dns += $d.IPAddressToString }
            [void]$result.Add([pscustomobject]@{
                Name        = $nic.Name
                Description = $nic.Description
                Type        = [string]$nic.NetworkInterfaceType
                Status      = [string]$nic.OperationalStatus
                Up          = ($nic.OperationalStatus -eq [System.Net.NetworkInformation.OperationalStatus]::Up)
                IPv4        = @($v4)
                IPv6        = @($v6)
                Gateways    = @($gw)
                Dns         = @($dns)
            })
        }
    } catch {
        Write-LtcLog -Level WARNING -Message ('No se pudieron enumerar adaptadores: ' + $_.Exception.Message)
    }
    return @($result.ToArray())
}

function Get-LtcDefaultRoutes {
    $cmd = Get-Command -Name Get-NetRoute -ErrorAction SilentlyContinue
    if (-not $cmd) { return @() }
    try {
        return @(Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction Stop | ForEach-Object {
            [pscustomobject]@{ Interface = $_.InterfaceAlias; NextHop = [string]$_.NextHop; Metric = $_.RouteMetric }
        })
    } catch {
        Write-LtcLog -Level WARNING -Message ('Get-NetRoute fallo: ' + $_.Exception.Message)
        return @()
    }
}

function Get-LtcNetworkState {
    $adapters = @(Get-LtcAdapterInfo)
    $physical = @($adapters | Where-Object { $_.Up -and $_.Type -ne 'Loopback' })
    $active = @($physical | Where-Object { $_.Gateways.Count -gt 0 })
    $dns = @()
    foreach ($a in $active) { $dns += $a.Dns }
    return [pscustomobject]@{
        Adapters       = $adapters
        ActiveAdapters = @($active | ForEach-Object { $_.Name })
        ActiveIPv4     = @($active | ForEach-Object { $_.IPv4 } | Select-Object -Unique)
        Gateways       = @($active | ForEach-Object { $_.Gateways } | Select-Object -Unique)
        Dns            = @($dns | Select-Object -Unique)
        Routes         = @(Get-LtcDefaultRoutes)
    }
}
