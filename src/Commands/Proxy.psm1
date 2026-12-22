# Manejadores de proxy: status, discover, test, enable/disable (solo dry-run) y restore.

function Show-LtcProbeTable {
    param($Results)
    foreach ($r in @($Results)) {
        $line = '{0,-7} {1,-22} {2,-28} {3}' -f $r.Type, $r.Endpoint, $r.Classification, $r.Message
        if ($r.Verified) { Write-LtcOk $line } elseif ($r.Connected) { Write-LtcWarn $line } else { Write-LtcLine ('        ' + $line) DarkGray }
    }
}

function Invoke-LtcCmdProxyStatus {
    param($Flags)
    $win = Get-LtcWindowsProxy
    $winhttp = Get-LtcWinHttpProxy
    $settings = Get-LtcSettings
    $envVars = @()
    foreach ($n in @('HTTP_PROXY', 'HTTPS_PROXY', 'ALL_PROXY', 'NO_PROXY')) {
        $v = [Environment]::GetEnvironmentVariable($n, 'User')
        if (-not $v) { $v = [Environment]::GetEnvironmentVariable($n, 'Process') }
        if ($v) { $envVars += ($n + '=' + $v) }
    }
    if ($Flags.ContainsKey('json')) {
        Write-LtcJson -Object ([pscustomobject]@{ WindowsProxy = $win; WinHttp = $winhttp; EnvironmentVariables = $envVars; Hints = $settings.psiphon.hintPorts })
        return $script:LtcExit.OK
    }
    Write-LtcHeader 'PROXY - ESTADO'
    if (-not $win.Available) { Write-LtcWarn ('Proxy de Windows no legible: ' + $win.Error) }
    else { Write-LtcLine ('Proxy de Windows : ' + $(if ($win.Enabled) { 'ACTIVO -> ' + $win.Server } else { 'desactivado' })) }
    if ($winhttp.Direct) { Write-LtcLine 'WinHTTP          : acceso directo' } else { Write-LtcLine ('WinHTTP          : ' + $winhttp.Server) }
    if ($envVars.Count -gt 0) { foreach ($e in $envVars) { Write-LtcLine ('Variable         : ' + $e) } } else { Write-LtcLine 'Variables env.    : ninguna de proxy' }
    Write-LtcLine 'Nota: estas lineas son configuracion, no prueba de trafico. Use: ltc proxy test'
    return $script:LtcExit.OK
}

function Invoke-LtcCmdProxyDiscover {
    param($Flags)
    $settings = Get-LtcSettings
    $report = Get-LtcPsiphonReport -Settings $settings
    if ($Flags.ContainsKey('json')) { Write-LtcJson -Object $report; return $script:LtcExit.OK }
    Write-LtcHeader 'PSIPHON - DESCUBRIMIENTO'
    Write-LtcLine ('Estado        : ' + (Get-LtcShortState -State $report.State))
    foreach ($e in @($report.InstallEvidence)) { Write-LtcLine ('Instalacion    : ' + $e) }
    foreach ($p in @($report.Processes)) { Write-LtcLine ('Proceso        : ' + $p.Name + ' (PID ' + $p.Id + ')') }
    foreach ($l in @($report.ListeningPorts)) { Write-LtcLine ('Escucha        : ' + $l.Address + ':' + $l.Port + ' (PID ' + $l.Pid + ')') }
    Write-LtcLine ('Candidatos    : ' + @($report.Candidates).Count + ' (ninguno se considera valido hasta probarlo)')
    if (-not $report.Installed) { return $script:LtcExit.PSIPHON_NOT_FOUND }
    return $script:LtcExit.OK
}

function Invoke-LtcCmdProxyTest {
    param($Flags)
    $settings = Get-LtcSettings
    $report = Get-LtcPsiphonReport -Settings $settings
    if ($Flags.ContainsKey('json')) {
        Write-LtcJson -Object ([pscustomobject]@{ State = $report.State; Verified = $report.Verified; Results = $report.Results })
    } else {
        Write-LtcHeader 'PROXY - PRUEBA REAL'
        Write-LtcLine ('Estado: ' + (Get-LtcStateLabel -State $report.State))
        if ($report.Results.Count -eq 0) { Write-LtcWarn 'No hay candidatos de proxy que probar.' }
        Show-LtcProbeTable -Results $report.Results
        if ($report.Verified) {
            Write-LtcOk ('Salida comprobada via ' + $report.Verified.Type + ' ' + $report.Verified.Endpoint + ' (204 del destino de prueba).')
        } else {
            Write-LtcWarn 'Ningun proxy con salida comprobada. Esto no demuestra que el trafico este tunelizado.'
        }
    }
    if ($report.Verified) { return $script:LtcExit.OK }
    if (@($report.Results | Where-Object { $_.Classification -eq 'PROXY_AUTH_REQUIRED' }).Count -gt 0) { return $script:LtcExit.PROXY_AUTH_REQUIRED }
    return $script:LtcExit.PROXY_NOT_VERIFIED
}

function Invoke-LtcCmdProxyChange {
    param([string]$Action, $Flags)
    if (-not $Flags.ContainsKey('dry-run')) {
        Write-LtcWarn ("'ltc proxy $Action' modifica la configuracion del sistema y requiere autorizacion explicita.")
        Write-LtcInfo "Use 'ltc proxy $Action --dry-run' para ver el cambio previsto. Aun no esta implementado sin --dry-run."
        return $script:LtcExit.NOT_IMPLEMENTED
    }
    $settings = Get-LtcSettings
    $report = Get-LtcPsiphonReport -Settings $settings
    $verified = $report.Verified
    Write-LtcHeader ("PROXY $($Action.ToUpper()) - SIMULACION")
    foreach ($l in @(Get-LtcProxyPlan -Verified $verified)) { Write-LtcLine $l }
    Write-LtcInfo 'Simulacion: no se ha modificado ninguna configuracion.'
    return $script:LtcExit.OK
}

function Invoke-LtcCmdProxyRestore {
    $backups = @(Get-LtcBackupList | Where-Object { $_.Label -like 'proxy*' })
    if ($backups.Count -eq 0) {
        Write-LtcInfo 'No hay cambios de proxy registrados por LTC. No hay nada que restaurar.'
    } else {
        foreach ($b in $backups) { Write-LtcLine ('Copia: ' + $b.Id + ' (' + $b.Created + ')') }
        Write-LtcInfo "Restaure con: ltc restore <id>"
    }
    return $script:LtcExit.OK
}

function Invoke-LtcCmdProxy {
    param([string]$Sub, $Flags)
    switch ($Sub) {
        'status'   { return (Invoke-LtcCmdProxyStatus -Flags $Flags) }
        'discover' { return (Invoke-LtcCmdProxyDiscover -Flags $Flags) }
        'test'     { return (Invoke-LtcCmdProxyTest -Flags $Flags) }
        'set-manual'   { return (Invoke-LtcCmdProxyManual -Action 'set-manual' -Flags $Flags) }
        'clear-manual' { return (Invoke-LtcCmdProxyManual -Action 'clear-manual' -Flags $Flags) }
        'enable'   { return (Invoke-LtcCmdProxyChange -Action 'enable' -Flags $Flags) }
        'disable'  { return (Invoke-LtcCmdProxyChange -Action 'disable' -Flags $Flags) }
        'restore'  { return (Invoke-LtcCmdProxyRestore) }
        default {
            Write-LtcFail "Uso: ltc proxy status|discover|test|enable|disable|restore"
            return $script:LtcExit.USAGE
        }
    }
}
