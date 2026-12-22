# Motor de estado: reune comprobaciones reales, genera diagnostico y el informe redactado.

function Get-LtcSystemInfo {
    $admin = $false
    try {
        $id = [System.Security.Principal.WindowsIdentity]::GetCurrent()
        $admin = (New-Object System.Security.Principal.WindowsPrincipal $id).IsInRole([System.Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch { $admin = $false }
    $edition = ''
    if ($PSVersionTable.ContainsKey('PSEdition')) { $edition = [string]$PSVersionTable.PSEdition }
    return [pscustomobject]@{
        Os         = [string][Environment]::OSVersion.VersionString
        PowerShell = $PSVersionTable.PSVersion.ToString()
        Edition    = $edition
        User       = [Environment]::UserName
        IsAdmin    = $admin
    }
}

function Get-LtcStatus {
    $settings = Get-LtcSettings
    $network = Get-LtcNetworkState
    $psiphon = Get-LtcPsiphonReport -Settings $settings
    $internet = Test-LtcTcpConnect -TargetHost ([string]$settings.network.internetProbeHost) -Port ([int]$settings.network.internetProbePort) -TimeoutMs ([int]$settings.network.timeoutMs)
    $providers = @(Get-LtcProviders)
    return [pscustomobject]@{
        Schema        = 1
        Version       = Get-LtcVersion
        GeneratedAt   = (Get-Date).ToString('o')
        System        = Get-LtcSystemInfo
        Network       = $network
        InternetDirect = [pscustomobject]@{ Reachable = $internet; Note = 'Prueba TCP directa solo como diagnostico. No demuestra tunel ni salida via Psiphon.' }
        Psiphon       = $psiphon
        WindowsProxy  = Get-LtcWindowsProxy
        WinHttpProxy  = Get-LtcWinHttpProxy
        VerifiedProxy = $psiphon.Verified
        Wsl           = Get-LtcWslInfo
        Ai            = [pscustomobject]@{ Providers = $providers.Count }
        Mcp           = Get-LtcMcpSummary
        Plugins       = Get-LtcPluginSummary
        LocalServers  = @(Get-LtcLocalServers).Count
    }
}

function New-LtcCheck {
    param([string]$Id, [ValidateSet('OK', 'WARN', 'FAIL', 'INFO')][string]$Level, [string]$Title, [string]$Detail)
    return [pscustomobject]@{ Id = $Id; Level = $Level; Title = $Title; Detail = $Detail }
}

function Get-LtcDoctorChecks {
    param([Parameter(Mandatory = $true)]$Status)
    $c = @()
    $psOk = ([version]$Status.System.PowerShell -ge [version]'5.1')
    $c += New-LtcCheck 'POWERSHELL' $(if ($psOk) { 'OK' } else { 'FAIL' }) 'Version de PowerShell' ('PowerShell ' + $Status.System.PowerShell + ' (minimo 5.1)')
    $c += New-LtcCheck 'PRIVILEGIOS' 'INFO' 'Privilegios' $(if ($Status.System.IsAdmin) { 'Sesion elevada (no requerida).' } else { 'Sin administrador: suficiente para LTC.' })
    $activeCount = @($Status.Network.ActiveAdapters).Count
    $c += New-LtcCheck 'RED_ACTIVA' $(if ($activeCount -gt 0) { 'OK' } else { 'FAIL' }) 'Adaptador con puerta de enlace' ("Adaptadores activos: " + $activeCount + ' (' + (@($Status.Network.ActiveAdapters) -join ', ') + ')')
    $c += New-LtcCheck 'INTERNET_DIRECTA' $(if ($Status.InternetDirect.Reachable) { 'OK' } else { 'WARN' }) 'Conectividad TCP directa (diagnostico)' $(if ($Status.InternetDirect.Reachable) { 'Respuesta TCP de 1.1.1.1:443.' } else { 'Sin respuesta TCP directa. No concluyente para el tunel.' })
    $c += New-LtcCheck 'PSIPHON' $(if ($Status.Psiphon.State -eq 'TUNEL_VERIFICADO') { 'OK' } elseif ($Status.Psiphon.Installed) { 'WARN' } else { 'FAIL' }) 'Estado de Psiphon' (Get-LtcStateLabel -State $Status.Psiphon.State)
    $c += New-LtcCheck 'PROXY_VALIDADO' $(if ($Status.VerifiedProxy) { 'OK' } else { 'WARN' }) 'Proxy con salida comprobada' $(if ($Status.VerifiedProxy) { $Status.VerifiedProxy.Endpoint + ' (' + $Status.VerifiedProxy.Type + ')' } else { 'Ninguno validado. Las apps no se lanzaran como tuneladas.' })
    $winHttpDetail = 'Sin datos'
    if ($Status.WinHttpProxy.Available) { $winHttpDetail = $(if ($Status.WinHttpProxy.Direct) { 'Acceso directo (sin proxy).' } else { 'Servidor: ' + $Status.WinHttpProxy.Server }) }
    $c += New-LtcCheck 'WINHTTP' 'INFO' 'Proxy WinHTTP' $winHttpDetail
    $c += New-LtcCheck 'WSL' 'INFO' 'WSL' $(if ($Status.Wsl.Installed) { 'Distribuciones: ' + @($Status.Wsl.Distros).Count } else { 'wsl.exe no encontrado.' })
    $cfgOk = $true
    $cfgMsg = 'settings, applications, providers y mcp son JSON valido.'
    foreach ($n in @('settings.json', 'applications.json', 'providers.json', 'mcp.json')) {
        try { $null = Read-LtcJsonFile -Path (Get-LtcPath ('config/' + $n)) } catch { $cfgOk = $false; $cfgMsg = $_.Exception.Message }
    }
    $c += New-LtcCheck 'CONFIG' $(if ($cfgOk) { 'OK' } else { 'FAIL' }) 'Configuracion JSON' $cfgMsg
    $logOk = $true
    try { $t = Join-Path (Get-LtcPath 'logs') '.write-test'; [System.IO.File]::WriteAllText($t, 'x'); Remove-Item -LiteralPath $t -Force } catch { $logOk = $false }
    $c += New-LtcCheck 'LOGS' $(if ($logOk) { 'OK' } else { 'FAIL' }) 'Directorio de logs escribible' $(if ($logOk) { 'Correcto.' } else { 'No se puede escribir en logs\.' })
    return @($c)
}

function Get-LtcRedactedStatusJson {
    param($Status)
    return (Hide-LtcSecrets -Text (ConvertTo-Json -InputObject $Status -Depth 8))
}

# Genera logs\report-<fecha>.txt con estado, diagnostico y ultimas lineas del log, todo redactado.
function Write-LtcReport {
    param($Status, $Checks)
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $file = Get-LtcPath ('logs/report-' + $stamp + '.txt')
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine('LEXAIR TUNNEL COMMAND - Informe de diagnostico')
    [void]$sb.AppendLine('Generado: ' + (Get-Date).ToString('o'))
    [void]$sb.AppendLine('Nota: los secretos se ocultan. Revise el informe antes de compartirlo.')
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('--- DIAGNOSTICO ---')
    foreach ($ch in @($Checks)) { [void]$sb.AppendLine(('[{0}] {1}: {2}' -f $ch.Level, $ch.Title, (Hide-LtcSecrets -Text $ch.Detail))) }
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('--- ESTADO (JSON) ---')
    [void]$sb.AppendLine((Get-LtcRedactedStatusJson -Status $Status))
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('--- LOG RECIENTE ---')
    foreach ($l in @(Get-LtcLogTail -Lines 100)) { [void]$sb.AppendLine($l) }
    [System.IO.File]::WriteAllText($file, $sb.ToString(), (New-Object System.Text.UTF8Encoding($false)))
    return $file
}
