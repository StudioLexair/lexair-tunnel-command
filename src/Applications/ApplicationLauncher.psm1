# Lanzamiento controlado: solo con un proxy de Psiphon validado. Las variables se aplican al proceso hijo
# y se restauran despues. La configuracion aplicada NO equivale a trafico verificado.

function Get-LtcVerifiedEndpoints {
    param($Report)
    $httpV = @($Report.Results | Where-Object { $_.Verified -and $_.Type -eq 'HTTP' }) | Select-Object -First 1
    $socksV = @($Report.Results | Where-Object { $_.Verified -and $_.Type -eq 'SOCKS5' }) | Select-Object -First 1
    return [pscustomobject]@{ Http = $httpV; Socks = $socksV }
}

function Get-LtcBypassList {
    param($Settings)
    $list = @('localhost', '127.0.0.1', '::1')
    foreach ($b in @($Settings.localBypass)) { if ($b -and ($list -notcontains [string]$b)) { $list += [string]$b } }
    return $list
}

function Build-LtcLaunchEnvironment {
    param($Definition, $Verified, $Settings, [switch]$Socks)
    $bypass = Get-LtcBypassList -Settings $Settings
    $envs = Get-LtcProxyEnvironment -HttpEndpoint $Verified.Http -SocksEndpoint $Verified.Socks -Bypass $bypass -PreferSocks:$Socks
    if ($Definition.extraEnv) {
        foreach ($prop in $Definition.extraEnv.PSObject.Properties) { $envs[[string]$prop.Name] = [string]$prop.Value }
    }
    return $envs
}

# Aplica variables al proceso actual, ejecuta $Action y restaura todo, incluso si falla.
function Invoke-LtcWithEnvironment {
    param([hashtable]$Environment, [scriptblock]$Action)
    $saved = @{}
    foreach ($k in $Environment.Keys) { $saved[$k] = [Environment]::GetEnvironmentVariable($k, 'Process') }
    try {
        foreach ($k in $Environment.Keys) { [Environment]::SetEnvironmentVariable($k, [string]$Environment[$k], 'Process') }
        return (& $Action)
    } finally {
        foreach ($k in $Environment.Keys) { [Environment]::SetEnvironmentVariable($k, $saved[$k], 'Process') }
    }
}

# Codigo de salida: 0 lanzado/simulado, 1 error, 4 proxy no verificado.
function Start-LtcApplication {
    param([Parameter(Mandatory = $true)][string]$AppId, [switch]$Socks, [switch]$DryRun)
    $def = Find-LtcAppDefinition -Id $AppId
    if (-not $def) {
        Write-LtcFail "Aplicacion desconocida: '$AppId'. Use 'ltc apps list'."
        return 1
    }
    $settings = Get-LtcSettings
    $report = Get-LtcPsiphonReport -Settings $settings
    $verified = Get-LtcVerifiedEndpoints -Report $report
    if ($Socks -and -not $verified.Socks) {
        Write-LtcFail 'No hay proxy SOCKS5 validado. No se lanza la aplicacion como tunelizada.'
        return 4
    }
    if (-not $verified.Http -and -not $verified.Socks) {
        Write-LtcFail ('No hay proxy validado con salida comprobada (estado: ' + (Get-LtcShortState -State $report.State) + ').')
        Write-LtcInfo 'Ejecute: ltc proxy test  para ver el detalle. LTC no lanza aplicaciones sin proxy validado.'
        Write-LtcLog -Level WARNING -Message ("Lanzamiento de $AppId bloqueado: proxy no validado")
        return 4
    }
    $exe = Resolve-LtcAppExecutable -Definition $def
    if (-not $exe) {
        Write-LtcFail "No se encontro el ejecutable de '$($def.name)'. Anada una ruta en config\applications.local.json."
        return 1
    }
    $envs = Build-LtcLaunchEnvironment -Definition $def -Verified $verified -Settings $settings -Socks:$Socks
    $appArgs = @()
    if ($def.proxyArgs -and $verified.Http) {
        foreach ($a in @($def.proxyArgs)) { $appArgs += ([string]$a).Replace('{HTTP_PROXY}', ('{0}:{1}' -f $verified.Http.Host, $verified.Http.Port)) }
    }
    $running = Get-LtcAppStatus -Definitions @($def)
    Write-LtcHeader ("Lanzar " + $def.name)
    Write-LtcLine ('Ejecutable : ' + $exe)
    Write-LtcLine ('Mecanismo  : ' + $def.mechanism + $(if ($def.mechanismVerified) { ' (verificado)' } else { ' (NO verificado)' }))
    Write-LtcLine ('Proxy HTTP : ' + $(if ($verified.Http) { $verified.Http.Endpoint } else { '-' }))
    Write-LtcLine ('Proxy SOCKS: ' + $(if ($verified.Socks) { $verified.Socks.Endpoint } else { '-' }))
    Write-LtcLine ('Variables  : ' + (($envs.Keys | Sort-Object) -join ', '))
    if ($running.Running) {
        Write-LtcWarn 'La aplicacion ya esta abierta. Debe reiniciarse para recoger las variables. LTC no la cierra.'
    }
    $script:LtcLastRun = [pscustomobject]@{ Pid = $null; Http = $verified.Http; Socks = $verified.Socks; EnvNames = @($envs.Keys) }
    if ($DryRun) {
        Write-LtcInfo 'Simulacion (--dry-run): no se inicia ningun proceso.'
        return 0
    }
    $workDir = Split-Path -Parent $exe
    $spArgs = @{ FilePath = $exe; WorkingDirectory = $workDir; PassThru = $true }
    if ($appArgs.Count -gt 0) { $spArgs['ArgumentList'] = $appArgs }
    $started = Invoke-LtcWithEnvironment -Environment $envs -Action {
        Start-Process @spArgs
    }
    $script:LtcLastRun.Pid = $started.Id
    $endpointText = 'sin proxy HTTP'
    if ($verified.Http) { $endpointText = 'HTTP ' + $verified.Http.Endpoint }
    Write-LtcLog -Level INFO -Message ("Lanzada $AppId (PID $($started.Id)) con $endpointText; sin verificar trafico de la app")
    Write-LtcOk ("'" + $def.name + "' iniciada con variables de proxy (PID " + $started.Id + ').')
    Write-LtcWarn 'Configuracion aplicada, trafico NO verificado por LTC. Compruebe la salida desde la propia aplicacion.'
    return 0
}
