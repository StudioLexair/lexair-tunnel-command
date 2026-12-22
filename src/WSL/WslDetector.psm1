# Deteccion de WSL2: distribuciones instaladas, estado y direccion Windows vista desde WSL (adaptador vEthernet WSL).
# Solo lectura. La configuracion de Ubuntu (.bashrc, puente, portproxy) aun no esta implementada.

function ConvertFrom-LtcWslText {
    param([string[]]$Lines)
    # wsl.exe escribe UTF-16 en algunos casos; eliminamos los bytes nulos que quedan al decodificar.
    return @($Lines | ForEach-Object { ([string]$_ -replace "`0", '').Trim() } | Where-Object { $_ })
}

function Get-LtcWslDistros {
    $wslCmd = Get-Command -Name 'wsl.exe' -ErrorAction SilentlyContinue
    if (-not $wslCmd) { return [pscustomobject]@{ Installed = $false; Distros = @() } }
    try {
        $lines = @(& wsl.exe -l -v 2>$null)
        $clean = ConvertFrom-LtcWslText -Lines $lines
        $distros = @()
        foreach ($l in $clean) {
            if ($l -match '^\*?\s*(\S+)\s+(Running|Stopped|Installing|Converting)\s+(\d)') {
                $distros += [pscustomobject]@{ Name = $matches[1]; State = $matches[2]; Version = [int]$matches[3]; Default = ($l.StartsWith('*')) }
            }
        }
        return [pscustomobject]@{ Installed = $true; Distros = @($distros) }
    } catch {
        return [pscustomobject]@{ Installed = $true; Distros = @() }
    }
}

# IPv4 del adaptador virtual de WSL en Windows (direccion que ve Linux como puerta de enlace).
function Get-LtcWslGatewayAddress {
    try {
        foreach ($nic in [System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
            if ($nic.Name -notmatch 'WSL' -and $nic.Description -notmatch 'WSL') { continue }
            foreach ($u in $nic.GetIPProperties().UnicastAddresses) {
                if ($u.Address.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork) { return $u.Address.IPAddressToString }
            }
        }
    } catch {
        Write-LtcLog -Level WARNING -Message ('No se pudo leer el adaptador de WSL: ' + $_.Exception.Message)
    }
    return $null
}

function Get-LtcWslInfo {
    $d = Get-LtcWslDistros
    $settings = Get-LtcSettings
    return [pscustomobject]@{
        Installed         = $d.Installed
        Distros           = $d.Distros
        WindowsGatewayIp  = (Get-LtcWslGatewayAddress)
        ExpectedBridgePort = [int]$settings.wsl.bridgePort
    }
}
