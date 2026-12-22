# Manejadores: ayuda, version, status, doctor, scan, network, monitor, report.

function Show-LtcHelp {
    $txt = @'
LEXAIR TUNNEL COMMAND (LTC) - ayuda

Uso: ltc <comando> [subcomando] [opciones]

Estado y diagnostico
  ltc status [--json]          Estado real: red, Psiphon, proxies, WSL, IA, MCP
  ltc doctor [--json]          Comprobaciones con OK / AVISO / ERROR
  ltc scan [--json]            Estado mas aplicaciones en ejecucion
  ltc network status|diagnose  Adaptadores, IP, puerta de enlace, DNS, rutas
  ltc monitor [--interval=30] [--count=N]   Vigilancia en primer plano (Ctrl+C para salir)
  ltc report                   Informe de diagnostico redactado en logs\

Proxy y Psiphon
  ltc proxy status             Proxy de Windows, WinHTTP y candidatos
  ltc proxy discover           Busqueda de Psiphon y sus puertos
  ltc proxy test               Prueba real de cada candidato (HTTP y SOCKS5)
  ltc proxy enable|disable --dry-run   Muestra el cambio previsto (sin modificar nada)
  ltc proxy restore            Lista restauraciones de proxy registradas
  ltc proxy set-manual --http-proxy <127.0.0.1:p> [--socks-proxy <127.0.0.1:p>]
  ltc proxy clear-manual       Quita el proxy manual (vuelve a la deteccion automatica)

Aplicaciones
  ltc apps list | scan | inspect <id>
  ltc apps set-path <id> <exe>            Indica el ejecutable de una aplicacion
  ltc launch <id> [--socks] [--dry-run]   Lanza con variables de proxy (requiere proxy validado)
  ltc connect <id> [--socks] [--dry-run] [--json]   Igual que launch, con salida JSON para agentes

WSL, IA, extensiones y servidores
  ltc wsl status
  ltc ai providers | ai test [id]
  ltc mcp list
  ltc plugin list | plugin inspect <id>
  ltc mcp add|enable|disable|show|remove <id> ...   Gestion de servidores MCP (activar exige --yes)
  ltc server list | new <id> --port N --root D | start <id> --yes

Seguridad y copias
  ltc secret set|list|delete <nombre>   Secretos cifrados con DPAPI (nunca en texto plano)
  ltc secret set <nombre> --stdin       Lee el valor de una linea por stdin (para agentes)
  ltc security audit | security scan [ruta]
  ltc backup [create [etiqueta]] | backup list
  ltc restore <id> [--dry-run]

Instalacion
  ltc install [--yes]          Instala en el perfil del usuario (sin --yes: simulacion)
  ltc uninstall [--yes] [--purge]

Agentes
  ltc capabilities --json      Contrato de la interfaz: comandos, codigos y garantias

Otros: ltc version | ltc help

Codigos de salida: 0 OK, 1 error, 2 uso, 3 Psiphon no detectado, 4 proxy no validado,
5 proxy requiere autenticacion (407), 6 no implementado, 7 cancelado.
Consulte docs/COMMAND_REFERENCE.md.
'@
    [Console]::Out.WriteLine($txt)
    return $script:LtcExit.OK
}

function Invoke-LtcCmdVersion {
    Write-LtcLine ('LEXAIR TUNNEL COMMAND (LTC) ' + (Get-LtcVersion))
    return $script:LtcExit.OK
}

function Invoke-LtcCmdStatus {
    param($Flags)
    $status = Get-LtcStatus
    if ($Flags.ContainsKey('json')) { Write-LtcJson -Object $status; return $script:LtcExit.OK }
    Show-LtcBanner -Status $status
    return $script:LtcExit.OK
}

function Invoke-LtcCmdDoctor {
    param($Flags)
    $status = Get-LtcStatus
    $checks = @(Get-LtcDoctorChecks -Status $status)
    $fails = @($checks | Where-Object { $_.Level -eq 'FAIL' }).Count
    if ($Flags.ContainsKey('json')) {
        Write-LtcJson -Object ([pscustomobject]@{ Checks = $checks; Failures = $fails })
    } else {
        Write-LtcHeader 'LTC DOCTOR'
        foreach ($ch in $checks) {
            $line = '{0,-8} {1}: {2}' -f ('[' + $ch.Level + ']'), $ch.Title, $ch.Detail
            switch ($ch.Level) {
                'OK'   { Write-LtcOk $line.Substring(9) }
                'WARN' { Write-LtcWarn $line.Substring(9) }
                'FAIL' { Write-LtcFail $line.Substring(9) }
                default { Write-LtcInfo $line.Substring(9) }
            }
        }
    }
    if ($fails -gt 0) { return $script:LtcExit.ERROR }
    return $script:LtcExit.OK
}

function Invoke-LtcCmdScan {
    param($Flags)
    $status = Get-LtcStatus
    $apps = @(Get-LtcAppStatus)
    if ($Flags.ContainsKey('json')) {
        Write-LtcJson -Object ([pscustomobject]@{ Status = $status; Applications = $apps })
        return $script:LtcExit.OK
    }
    Show-LtcBanner -Status $status
    Show-LtcAppTable -Apps $apps
    return $script:LtcExit.OK
}

function Invoke-LtcCmdNetwork {
    param([string]$Sub, $Flags)
    if ($Sub -notin @('status', 'diagnose', '')) { Write-LtcFail "Subcomando de red desconocido: '$Sub'"; return $script:LtcExit.USAGE }
    $net = Get-LtcNetworkState
    if ($Flags.ContainsKey('json')) { Write-LtcJson -Object $net; return $script:LtcExit.OK }
    Write-LtcHeader 'RED'
    foreach ($a in $net.Adapters) {
        $line = '{0,-22} {1,-9} IPv4: {2} GW: {3}' -f $a.Name, $a.Status, (@($a.IPv4) -join ','), (@($a.Gateways) -join ',')
        if ($a.Up -and $a.Type -ne 'Loopback') { Write-LtcOk $line } else { Write-LtcLine ('       ' + $line) DarkGray }
    }
    Write-LtcLine ('DNS activos : ' + (@($net.Dns) -join ', '))
    Write-LtcLine ('Rutas 0/0   : ' + ((@($net.Routes) | ForEach-Object { $_.Interface + ' -> ' + $_.NextHop }) -join '; '))
    if ($Sub -eq 'diagnose') {
        $ok = Test-LtcTcpConnect -TargetHost '1.1.1.1' -Port 443 -TimeoutMs 3000
        if ($ok) { Write-LtcOk 'TCP directo a 1.1.1.1:443 responde (solo diagnostico).' } else { Write-LtcWarn 'Sin respuesta TCP directa a 1.1.1.1:443.' }
    }
    return $script:LtcExit.OK
}

function Invoke-LtcCmdMonitor {
    param($Flags)
    $interval = 30
    $count = 0
    if ($Flags.ContainsKey('interval')) { $interval = [int]$Flags['interval'] }
    if ($Flags.ContainsKey('count')) { $count = [int]$Flags['count'] }
    if ($interval -lt 5) { Write-LtcFail 'El intervalo minimo es 5 segundos.'; return $script:LtcExit.USAGE }
    Write-LtcInfo ("Monitor en primer plano cada $interval s. Ctrl+C para salir. No cambia rutas ni configuracion.")
    $prev = $null
    $i = 0
    while ($true) {
        $i++
        $s = Get-LtcStatus
        $state = $s.Psiphon.State
        $ts = (Get-Date).ToString('HH:mm:ss')
        $changed = ($null -eq $prev) -or ($prev.Psiphon.State -ne $state) -or ($prev.VerifiedProxy.Endpoint -ne $s.VerifiedProxy.Endpoint) -or ($prev.InternetDirect.Reachable -ne $s.InternetDirect.Reachable)
        if ($changed) {
            Write-LtcLine ("[$ts] Psiphon: " + (Get-LtcShortState -State $state) + ' | Proxy validado: ' + $(if ($s.VerifiedProxy) { $s.VerifiedProxy.Endpoint } else { 'ninguno' }) + ' | Internet directa: ' + $(if ($s.InternetDirect.Reachable) { 'si' } else { 'no' }))
            Write-LtcLog -Level INFO -Message ("Monitor: estado Psiphon=$state")
        }
        if ($prev -and $prev.Psiphon.State -eq 'TUNEL_VERIFICADO' -and $state -ne 'TUNEL_VERIFICADO') {
            Write-LtcWarn 'ALERTA: se perdio la salida verificada por Psiphon. Nuevas apps gestionadas no se lanzaran como tuneladas.'
            Write-LtcLog -Level WARNING -Message 'Perdida la salida verificada por Psiphon'
        }
        $prev = $s
        if ($count -gt 0 -and $i -ge $count) { break }
        Start-Sleep -Seconds $interval
    }
    return $script:LtcExit.OK
}

function Invoke-LtcCmdReport {
    $status = Get-LtcStatus
    $checks = @(Get-LtcDoctorChecks -Status $status)
    $file = Write-LtcReport -Status $status -Checks $checks
    Write-LtcOk ('Informe creado: ' + $file)
    Write-LtcInfo 'Los secretos se ocultan automaticamente. Revise el contenido antes de compartirlo.'
    return $script:LtcExit.OK
}
