# Panel interactivo y banner de estado (solo consola interactiva).

function Show-LtcBanner {
    param($Status)
    $ver = $Status.Version
    $verified = $(if ($Status.VerifiedProxy) { $Status.VerifiedProxy.Endpoint } else { 'NO VALIDADO' })
    $socks = 'NO VALIDADO'
    $httpV = @($Status.Psiphon.Results | Where-Object { $_.Verified -and $_.Type -eq 'SOCKS5' }) | Select-Object -First 1
    if ($httpV) { $socks = $httpV.Endpoint }
    $internet = $(if ($Status.InternetDirect.Reachable) { 'TCP DIRECTA OK (diagnostico)' } else { 'SIN RESPUESTA DIRECTA' })
    $wsl = $(if ($Status.Wsl.Installed) { 'DETECTADO (' + @($Status.Wsl.Distros).Count + ' distro/s)' } else { 'NO DETECTADO' })
    Write-Host ''
    Write-Host ('=' * 48) -ForegroundColor DarkCyan
    Write-Host '          LEXAIR TUNNEL COMMAND' -ForegroundColor Cyan
    Write-Host ('=' * 48) -ForegroundColor DarkCyan
    Write-Host (' SISTEMA       : ' + $Status.System.Os)
    Write-Host (' MOTOR         : LTC CORE ' + $ver + ' (PowerShell ' + $Status.System.PowerShell + ')')
    Write-Host (' PSIPHON       : ' + (Get-LtcShortState -State $Status.Psiphon.State)) -ForegroundColor $(if ($Status.Psiphon.State -eq 'TUNEL_VERIFICADO') { 'Green' } else { 'Yellow' })
    Write-Host (' PROXY HTTP    : ' + $verified)
    Write-Host (' SOCKS5        : ' + $socks)
    Write-Host (' INTERNET      : ' + $internet)
    Write-Host (' WSL2          : ' + $wsl)
    Write-Host (' MCP           : ' + $Status.Mcp.Configured + ' configurado(s), ' + $Status.Mcp.Enabled + ' activo(s)')
    Write-Host (' AI GATEWAYS   : ' + $Status.Ai.Providers + ' configurado(s)')
    Write-Host ('=' * 48) -ForegroundColor DarkCyan
    Write-Host ''
}

function Show-LtcAppSummaryLine {
    $apps = @(Get-LtcAppStatus)
    $run = @($apps | Where-Object { $_.Running }).Count
    Write-LtcLine ('Aplicaciones gestionadas: ' + $apps.Count + ' definidas, ' + $run + ' en ejecucion')
}

function Invoke-LtcMenu {
    while ($true) {
        Write-Host ''
        Write-Host '  1. RED Y CONEXION'
        Write-Host '  2. PSIPHON Y PROXIES'
        Write-Host '  3. APLICACIONES'
        Write-Host '  4. PROVEEDORES DE IA'
        Write-Host '  5. SERVIDORES MCP'
        Write-Host '  6. PLUGINS Y EXTENSIONES'
        Write-Host '  7. SERVIDORES LOCALES'
        Write-Host '  8. MONITORIZACION (ltc monitor)'
        Write-Host '  9. SEGURIDAD Y BACKUPS'
        Write-Host ' 10. DIAGNOSTICO (ltc doctor)'
        Write-Host '  s. ESTADO COMPLETO'
        Write-Host '  0. SALIR'
        Write-Host ''
        $op = Read-Host ' LTC'
        $code = $null
        switch ($op.Trim()) {
            '1'  { $code = Invoke-LtcCommand -Arguments @('network', 'status') }
            '2'  { $code = Invoke-LtcCommand -Arguments @('proxy', 'test') }
            '3'  { $code = Invoke-LtcCommand -Arguments @('apps', 'scan') }
            '4'  { $code = Invoke-LtcCommand -Arguments @('ai', 'providers') }
            '5'  { $code = Invoke-LtcCommand -Arguments @('mcp', 'list') }
            '6'  { $code = Invoke-LtcCommand -Arguments @('plugin', 'list') }
            '7'  { $code = Invoke-LtcCommand -Arguments @('server', 'list') }
            '8'  { $code = Invoke-LtcCommand -Arguments @('monitor') }
            '9'  { $code = Invoke-LtcCommand -Arguments @('security', 'audit') }
            '10' { $code = Invoke-LtcCommand -Arguments @('doctor') }
            's'  { $code = Invoke-LtcCommand -Arguments @('status') }
            'S'  { $code = Invoke-LtcCommand -Arguments @('status') }
            '0'  { return $script:LtcExit.OK }
            ''   { continue }
            default { Write-LtcWarn 'Opcion no valida.'; continue }
        }
        Write-Host ''
        $null = Read-Host ' Pulse Enter para volver al panel'
    }
}
