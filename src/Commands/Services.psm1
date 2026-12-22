# Manejadores de IA, MCP, plugins, servidores, secretos, seguridad, copias y restauracion.

function Invoke-LtcCmdAi {
    param([string]$Sub, $Rest, $Flags)
    $settings = Get-LtcSettings
    switch ($Sub) {
        { $_ -in @('providers', 'profile') } {
            if ($Sub -eq 'profile' -and [string]@($Rest)[0] -ne 'list') { return (Write-LtcPending -Command "ai profile $(@($Rest)[0])") }
            $list = @(Get-LtcProviders)
            if ($Flags.ContainsKey('json')) { Write-LtcJson -Object $list; return $script:LtcExit.OK }
            Write-LtcHeader 'PROVEEDORES DE IA'
            foreach ($p in $list) {
                $sec = $(if ($p.authScheme -eq 'none') { 'sin clave' } elseif (Test-LtcSecret -Name ([string]$p.secretName)) { 'clave guardada' } else { 'clave NO guardada' })
                Write-LtcLine ('{0,-12} {1,-22} ruta={2,-8} {3}  [{4}]' -f $p.id, $p.baseUrl, $p.route, $p.name, $sec)
            }
            return $script:LtcExit.OK
        }
        'test' {
            $report = Get-LtcPsiphonReport -Settings $settings
            $targetId = [string]@($Rest)[0]
            $list = @(Get-LtcProviders)
            if ($targetId) { $list = @($list | Where-Object { $_.id -eq $targetId }) }
            if ($list.Count -eq 0) { Write-LtcFail "Proveedor no encontrado: '$targetId'"; return $script:LtcExit.ERROR }
            $results = @()
            foreach ($p in $list) {
                $r = Test-LtcProvider -Provider $p -VerifiedHttpProxy $report.Verified
                $results += $r
                $line = '{0,-12} {1,-22} {2,-26} {3}' -f $r.Id, $r.BaseUrl, $r.Classification, $r.Message
                if ($r.Classification -eq 'OK_VERIFIED' -or $r.Classification -eq 'RESPONSE_UNVERIFIED') { Write-LtcOk $line } else { Write-LtcWarn $line }
            }
            Save-LtcProviderStatus -Results $results
            if ($Flags.ContainsKey('json')) { Write-LtcJson -Object $results }
            return $script:LtcExit.OK
        }
        default {
            Write-LtcFail 'Uso: ltc ai providers | ai test [id] | ai profile list'
            return $script:LtcExit.USAGE
        }
    }
}

function Invoke-LtcCmdMcp {
    param([string]$Sub, $Rest, $Flags)
    if ($Sub -eq 'list' -or $Sub -eq '') {
        $servers = @(Get-LtcMcpServers)
        if ($Flags.ContainsKey('json')) { Write-LtcJson -Object $servers; return $script:LtcExit.OK }
        Write-LtcHeader 'SERVIDORES MCP'
        if ($servers.Count -eq 0) { Write-LtcInfo 'No hay servidores MCP registrados (config\mcp.json y data\mcp.json).'; return $script:LtcExit.OK }
        foreach ($s in $servers) {
            $st = $(if ($s.Enabled) { 'activo' } else { 'inactivo' })
            $v = $(if ($s.Valid) { '' } else { ' [transporte no soportado]' })
            Write-LtcLine ('{0,-16} {1,-16} {2,-9} {3}{4}' -f $s.Id, $s.Transport, $st, $s.Name, $v)
        }
        return $script:LtcExit.OK
    }
    return (Invoke-LtcMcpSub -Sub $Sub -Rest $Rest -Flags $Flags)
}

function Invoke-LtcCmdPlugin {
    param([string]$Sub, $Rest, $Flags)
    switch ($Sub) {
        'list' {
            $plugins = @(Get-LtcPlugins)
            if ($Flags.ContainsKey('json')) { Write-LtcJson -Object $plugins; return $script:LtcExit.OK }
            Write-LtcHeader 'PLUGINS'
            if ($plugins.Count -eq 0) { Write-LtcInfo 'No hay plugins instalados en plugins\.' }
            foreach ($p in $plugins) {
                $v = $(if ($p.Valid) { 'valido' } else { 'INVALIDO' })
                Write-LtcLine ('{0,-20} {1,-10} {2,-9} (desactivado por defecto; no se ejecuta)' -f $p.Id, $p.Version, $v)
                foreach ($e in @($p.Errors)) { Write-LtcWarn ('  ' + $e) }
            }
            return $script:LtcExit.OK
        }
        'inspect' {
            $id = [string]@($Rest)[0]
            if (-not $id) { Write-LtcFail 'Uso: ltc plugin inspect <id>'; return $script:LtcExit.USAGE }
            $p = @(Get-LtcPlugins | Where-Object { $_.Id -eq $id }) | Select-Object -First 1
            if (-not $p) { Write-LtcFail "Plugin no encontrado: '$id'"; return $script:LtcExit.ERROR }
            if ($Flags.ContainsKey('json')) { Write-LtcJson -Object $p; return $script:LtcExit.OK }
            Write-LtcHeader ('PLUGIN - ' + $p.Id)
            Write-LtcLine ('Version: ' + $p.Version + '   Valido: ' + $p.Valid + '   SHA-256 OK: ' + $p.HashOk)
            foreach ($e in @($p.Errors)) { Write-LtcWarn $e }
            return $script:LtcExit.OK
        }
        default { return (Write-LtcPending -Command "plugin $Sub") }
    }
}

function Invoke-LtcCmdServer {
    param([string]$Sub, $Rest, $Flags)
    if ($Sub -eq 'list' -or $Sub -eq '') {
        $servers = @(Get-LtcLocalServers)
        if ($Flags.ContainsKey('json')) { Write-LtcJson -Object $servers; return $script:LtcExit.OK }
        Write-LtcHeader 'SERVIDORES LOCALES'
        if ($servers.Count -eq 0) { Write-LtcInfo 'No hay servidores definidos en servers\. Cree uno con: ltc server new <id> --port <n> --root <carpeta>.' }
        foreach ($s in $servers) { Write-LtcLine ('{0,-16} {1}:{2} {3}' -f $s.Id, $s.Bind, $s.Port, $(if ($s.Valid) { 'OK' } else { 'bind no permitido' })) }
        return $script:LtcExit.OK
    }
    return (Invoke-LtcServerSub -Sub $Sub -Rest $Rest -Flags $Flags)
}

function Invoke-LtcCmdSecret {
    param([string]$Sub, $Rest, $Flags)
    $name = [string]@($Rest)[0]
    switch ($Sub) {
        'list' {
            $names = @(Get-LtcSecretNames)
            if ($names.Count -eq 0) { Write-LtcInfo 'No hay secretos guardados.'; return $script:LtcExit.OK }
            foreach ($n in $names) { Write-LtcLine ('  ' + $n + '  (valor oculto)') }
            return $script:LtcExit.OK
        }
        'set' {
            if (-not $name) { Write-LtcFail 'Uso: ltc secret set <nombre>'; return $script:LtcExit.USAGE }
            try {
                $null = Set-LtcSecret -Name $name -FromStdin:$Flags.ContainsKey('stdin')
                Write-LtcOk "Secreto '$name' guardado con DPAPI del usuario actual."
                Write-LtcLog -Level INFO -Message "Secreto '$name' creado o actualizado"
                return $script:LtcExit.OK
            } catch {
                Write-LtcFail $_.Exception.Message
                return $script:LtcExit.ERROR
            }
        }
        'delete' {
            if (-not $name) { Write-LtcFail 'Uso: ltc secret delete <nombre>'; return $script:LtcExit.USAGE }
            if (Remove-LtcSecret -Name $name) { Write-LtcOk "Secreto '$name' eliminado."; return $script:LtcExit.OK }
            Write-LtcWarn "No existe el secreto '$name'."
            return $script:LtcExit.ERROR
        }
        default { Write-LtcFail 'Uso: ltc secret set|list|delete <nombre>'; return $script:LtcExit.USAGE }
    }
}

function Invoke-LtcCmdSecurity {
    param([string]$Sub, $Rest, $Flags)
    switch ($Sub) {
        'audit' {
            $checks = @(Get-LtcSecurityChecks)
            $findings = @(Find-LtcPlaintextSecrets -Root (Get-LtcHome))
            Write-LtcHeader 'AUDITORIA DE SEGURIDAD'
            foreach ($c in $checks) { Write-LtcLine ('[' + $c.Level + '] ' + $c.Detail) }
            if ($findings.Count -eq 0) { Write-LtcOk 'No se encontraron secretos en texto plano en LTC_HOME.' }
            else { foreach ($f in $findings) { Write-LtcFail ('Posible secreto en ' + $f.File + ' linea ' + $f.Line + ' (' + $f.Pattern + ')') } }
            if (@($checks | Where-Object { $_.Level -eq 'FAIL' }).Count -gt 0 -or $findings.Count -gt 0) { return $script:LtcExit.ERROR }
            return $script:LtcExit.OK
        }
        'scan' {
            $root = [string]@($Rest)[0]
            if (-not $root) { $root = Get-LtcHome }
            if (-not (Test-Path -LiteralPath $root -PathType Container)) { Write-LtcFail "Ruta no valida: $root"; return $script:LtcExit.USAGE }
            $findings = @(Find-LtcPlaintextSecrets -Root $root -ExcludeDirs @('.git', 'node_modules'))
            Write-LtcHeader ('ESCANEO DE SECRETOS - ' + $root)
            if ($findings.Count -eq 0) { Write-LtcOk 'Sin coincidencias.'; return $script:LtcExit.OK }
            foreach ($f in $findings) { Write-LtcWarn ($f.File + ' linea ' + $f.Line + ' (' + $f.Pattern + ')') }
            return $script:LtcExit.ERROR
        }
        default { Write-LtcFail 'Uso: ltc security audit | ltc security scan [ruta]'; return $script:LtcExit.USAGE }
    }
}

function Invoke-LtcCmdBackup {
    param([string]$Sub, $Rest, $Flags)
    if ($Sub -eq 'list') {
        $list = @(Get-LtcBackupList)
        if ($Flags.ContainsKey('json')) { Write-LtcJson -Object $list; return $script:LtcExit.OK }
        Write-LtcHeader 'COPIAS DE SEGURIDAD'
        if ($list.Count -eq 0) { Write-LtcInfo 'No hay copias.' }
        foreach ($b in $list) { Write-LtcLine ('{0,-34} {1}' -f $b.Id, $b.Created) }
        return $script:LtcExit.OK
    }
    if ($Sub -in @('', 'create')) {
        $label = [string]@($Rest)[0]
        if (-not $label) { $label = 'manual' }
        try {
            $id = New-LtcBackup -Label $label
            Write-LtcOk ('Copia creada: ' + $id)
            return $script:LtcExit.OK
        } catch {
            Write-LtcFail $_.Exception.Message
            return $script:LtcExit.USAGE
        }
    }
    Write-LtcFail 'Uso: ltc backup [create [etiqueta]] | ltc backup list'
    return $script:LtcExit.USAGE
}

function Invoke-LtcCmdRestore {
    param([string]$Id, $Flags)
    if (-not $Id) { Write-LtcFail 'Uso: ltc restore <id> [--dry-run]'; return $script:LtcExit.USAGE }
    try {
        $dry = $Flags.ContainsKey('dry-run')
        $plan = @(Restore-LtcBackup -Id $Id -DryRun:$dry)
        Write-LtcHeader ('RESTAURAR ' + $Id + $(if ($dry) { ' (simulacion)' } else { '' }))
        foreach ($p in $plan) { Write-LtcLine ('{0,-28} {1}' -f $p.Path, $p.Action) }
        if ($dry) { Write-LtcInfo 'Simulacion: no se ha modificado nada.' } else { Write-LtcOk 'Restauracion completada. Se creo una copia previa (pre-restore).' }
        return $script:LtcExit.OK
    } catch {
        Write-LtcFail $_.Exception.Message
        return $script:LtcExit.ERROR
    }
}
