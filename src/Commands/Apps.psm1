# Manejadores de aplicaciones, lanzamiento y WSL.

function Show-LtcAppTable {
    param($Apps)
    Write-LtcHeader 'APLICACIONES'
    foreach ($a in @($Apps)) {
        $run = $(if ($a.Running) { 'EJECUTANDO' } else { '-' })
        $exe = $(if ($a.Executable) { 'encontrada' } else { 'no encontrada' })
        $ver = $(if ($a.MechanismVerified) { 'verificado' } else { 'NO verificado' })
        Write-LtcLine ('{0,-16} {1,-12} {2,-12} {3,-13} {4,-13} {5}' -f $a.Id, $run, $a.Mechanism, $ver, $exe, $a.Name)
    }
    Write-LtcInfo 'El mecanismo es una hipotesis hasta que se verifique. Ver docs/PROXY_ROUTING.md.'
}

function Invoke-LtcCmdApps {
    param([string]$Sub, $Rest, $Flags)
    switch ($Sub) {
        'set-path' { return (Invoke-LtcCmdAppSetPath -Rest $Rest) }
        'list' {
            $defs = @(Get-LtcAppDefinitions)
            if ($Flags.ContainsKey('json')) { Write-LtcJson -Object $defs; return $script:LtcExit.OK }
            Show-LtcAppTable -Apps (Get-LtcAppStatus -Definitions $defs)
            return $script:LtcExit.OK
        }
        'scan' {
            $apps = @(Get-LtcAppStatus)
            if ($Flags.ContainsKey('json')) { Write-LtcJson -Object $apps; return $script:LtcExit.OK }
            Show-LtcAppTable -Apps $apps
            return $script:LtcExit.OK
        }
        'inspect' {
            $id = [string]@($Rest)[0]
            if (-not $id) { Write-LtcFail 'Uso: ltc apps inspect <id>'; return $script:LtcExit.USAGE }
            $def = Find-LtcAppDefinition -Id $id
            if (-not $def) { Write-LtcFail "Aplicacion desconocida: '$id'"; return $script:LtcExit.ERROR }
            $st = @(Get-LtcAppStatus -Definitions @($def))[0]
            if ($Flags.ContainsKey('json')) { Write-LtcJson -Object ([pscustomobject]@{ Definition = $def; Status = $st }); return $script:LtcExit.OK }
            Write-LtcHeader ('APP - ' + $def.name)
            Write-LtcLine ('Categoria     : ' + $def.category)
            Write-LtcLine ('Mecanismo     : ' + $def.mechanism + $(if ($def.mechanismVerified) { ' (verificado)' } else { ' (NO verificado)' }))
            Write-LtcLine ('Ejecutable    : ' + $(if ($st.Executable) { $st.Executable } else { 'no encontrado' }))
            Write-LtcLine ('En ejecucion  : ' + $(if ($st.Running) { 'si (PID ' + ($st.Pids -join ',') + ')' } else { 'no' }))
            Write-LtcLine ('Notas         : ' + $def.notes)
            return $script:LtcExit.OK
        }
        default {
            Write-LtcFail 'Uso: ltc apps list|scan|inspect <id>'
            return $script:LtcExit.USAGE
        }
    }
}

function Invoke-LtcCmdLaunch {
    param([string]$AppId, $Flags)
    if (-not $AppId) { Write-LtcFail 'Uso: ltc launch <id> [--socks] [--dry-run]'; return $script:LtcExit.USAGE }
    $socks = $Flags.ContainsKey('socks')
    $dry = $Flags.ContainsKey('dry-run')
    return (Start-LtcApplication -AppId $AppId -Socks:$socks -DryRun:$dry)
}

function Invoke-LtcCmdWsl {
    param([string]$Sub, $Flags)
    if ($Sub -notin @('status', 'scan')) {
        Write-LtcWarn "'ltc wsl $Sub' aun no esta implementado. Solo: status | scan."
        return $script:LtcExit.NOT_IMPLEMENTED
    }
    $info = Get-LtcWslInfo
    if ($Flags.ContainsKey('json')) { Write-LtcJson -Object $info; return $script:LtcExit.OK }
    Write-LtcHeader 'WSL'
    if (-not $info.Installed) { Write-LtcWarn 'wsl.exe no encontrado: WSL no parece instalado.'; return $script:LtcExit.OK }
    if (@($info.Distros).Count -eq 0) { Write-LtcWarn 'No se detectaron distribuciones.' }
    foreach ($d in @($info.Distros)) {
        $def = $(if ($d.Default) { ' (predeterminada)' } else { '' })
        Write-LtcLine ('{0,-18} {1,-10} WSL{2}{3}' -f $d.Name, $d.State, $d.Version, $def)
    }
    Write-LtcLine ('Direccion Windows vista desde WSL: ' + $(if ($info.WindowsGatewayIp) { $info.WindowsGatewayIp } else { 'no detectada' }))
    Write-LtcLine ('Puerto de puente esperado        : ' + $info.ExpectedBridgePort + ' (configuracion, no verificado)')
    Write-LtcInfo 'La configuracion de Ubuntu (.bashrc, puente, portproxy) aun no esta implementada.'
    return $script:LtcExit.OK
}
