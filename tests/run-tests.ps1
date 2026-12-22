#requires -Version 5.1
<#
.SYNOPSIS
  Pruebas de LEXAIR TUNNEL COMMAND. Sin dependencias externas (no requiere Pester).
  Funciona con Windows PowerShell 5.1 y PowerShell 7. Las pruebas de DPAPI solo se ejecutan en Windows.
.EXAMPLE
  powershell -NoProfile -ExecutionPolicy Bypass -File tests\run-tests.ps1
#>
$ErrorActionPreference = 'Continue'
$root = Split-Path -Parent $PSScriptRoot
$script:Pass = 0
$script:Fail = 0
$script:Skip = 0

# Directorio temporal de datos: nunca toca la configuracion real del usuario.
$tmpBase = Join-Path ([IO.Path]::GetTempPath()) ('ltc-tests-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $tmpBase -Force | Out-Null
$env:LTC_HOME = $tmpBase

# Carga de modulos a nivel de script (mismo mecanismo que ltc.ps1).
$ltcModules = Import-PowerShellDataFile -LiteralPath (Join-Path $root 'src/Modules.psd1')
foreach ($ltcRel in $ltcModules.Load) {
    $ltcFile = Join-Path $root (Join-Path 'src' $ltcRel)
    . ([scriptblock]::Create([System.IO.File]::ReadAllText($ltcFile, [System.Text.Encoding]::UTF8)))
}
Initialize-LtcRuntime -ScriptRoot $root

function Assert-Equal {
    param($Expected, $Actual, [string]$Name)
    if ($Expected -eq $Actual) { $script:Pass++; Write-Host ('  PASS  ' + $Name) -ForegroundColor Green }
    else { $script:Fail++; Write-Host ('  FAIL  ' + $Name + " (esperado '$Expected', obtenido '$Actual')") -ForegroundColor Red }
}
function Assert-True {
    param($Condition, [string]$Name)
    if ($Condition) { $script:Pass++; Write-Host ('  PASS  ' + $Name) -ForegroundColor Green }
    else { $script:Fail++; Write-Host ('  FAIL  ' + $Name) -ForegroundColor Red }
}
function Skip-Test {
    param([string]$Name, [string]$Reason)
    $script:Skip++
    Write-Host ('  SKIP  ' + $Name + ' - ' + $Reason) -ForegroundColor DarkYellow
}

function Get-FreePort {
    $l = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Loopback, 0)
    $l.Start()
    $p = ([System.Net.IPEndPoint]$l.LocalEndpoint).Port
    $l.Stop()
    return $p
}

# Lanza el proxy falso y espera a que escuche. Devuelve puerto y job.
function Start-FakeProxy {
    param([string]$Mode)
    $port = Get-FreePort
    $job = Start-Job -FilePath (Join-Path $root 'tests/FakeProxy.ps1') -ArgumentList $port, $Mode, 25
    for ($i = 0; $i -lt 100; $i++) {
        if (Test-LtcTcpConnect -TargetHost '127.0.0.1' -Port $port -TimeoutMs 200) { break }
        Start-Sleep -Milliseconds 100
    }
    return [pscustomobject]@{ Port = $port; Job = $job }
}
function Stop-FakeProxy {
    param($Fake)
    if ($Fake -and $Fake.Job) { Stop-Job -Job $Fake.Job -ErrorAction SilentlyContinue; Remove-Job -Job $Fake.Job -Force -ErrorAction SilentlyContinue }
}

$probe = [pscustomobject]@{ targetHost = 'connectivitycheck.gstatic.com'; targetPort = 80; targetPath = '/generate_204'; timeoutMs = 1500 }
$settings = Get-LtcSettings

Write-Host '== Utilidades y redaccion' -ForegroundColor Cyan
$ep = ConvertTo-LtcEndpoint -Text 'http://127.0.0.1:1087/'
Assert-Equal 1087 $ep.Port 'ConvertTo-LtcEndpoint acepta prefijo http:// y barra final'
Assert-True ($null -eq (ConvertTo-LtcEndpoint -Text 'no-es-endpoint')) 'ConvertTo-LtcEndpoint rechaza texto no valido'
Assert-True ($null -eq (ConvertTo-LtcEndpoint -Text '127.0.0.1:70000')) 'ConvertTo-LtcEndpoint rechaza puerto fuera de rango'
$pl = @(ConvertFrom-LtcProxyString -Text 'http=127.0.0.1:1087;https=127.0.0.1:1087;socks=127.0.0.1:1086')
Assert-Equal 3 $pl.Count 'ConvertFrom-LtcProxyString separa http, https y socks'
Assert-Equal 'SOCKS5' (@($pl | Where-Object { $_.Port -eq 1086 })[0].Type) 'El puerto 1086 se clasifica como SOCKS5'
$redTxt = Hide-LtcSecrets -Text 'Authorization: Bearer abc.def.ghi123456 y ghp_abcdefghijklmnopqrstuvwxyz0123456789 y cfat_abcdefghijklmnopqrstu'
Assert-True (-not ($redTxt -match 'abc\.def|ghp_abc|cfat_abc')) 'Hide-LtcSecrets oculta Bearer, tokens GitHub y Cloudflare'
Assert-True ($redTxt -match 'REDACTED') 'Hide-LtcSecrets sustituye por [REDACTED]'
$argsTest = ConvertTo-LtcArgs -Arguments @('launch', 'claude-desktop', '--socks', '--interval=10', '--dry-run')
Assert-Equal 'claude-desktop' $argsTest.Positional[1] 'ConvertTo-LtcArgs separa posicionales'
Assert-True ($argsTest.Flags.ContainsKey('socks') -and $argsTest.Flags['interval'] -eq '10' -and $argsTest.Flags.ContainsKey('dry-run')) 'ConvertTo-LtcArgs interpreta flags'

Write-Host '== Clasificacion de respuestas HTTP (401/403/407 y otros)' -ForegroundColor Cyan
Assert-Equal 'OK_VERIFIED' (Get-LtcHttpStatusMeaning -Status 204).Code '204 = OK_VERIFIED'
Assert-Equal 'HTTP_401_SERVER_AUTH' (Get-LtcHttpStatusMeaning -Status 401).Code '401 = servidor responde, no fallo de tunel'
Assert-Equal 'HTTP_403_REJECTED' (Get-LtcHttpStatusMeaning -Status 403).Code '403 = solicitud rechazada'
Assert-Equal 'PROXY_AUTH_REQUIRED' (Get-LtcHttpStatusMeaning -Status 407).Code '407 = autenticacion de proxy'
Assert-Equal 'HTTP_502_BAD_GATEWAY' (Get-LtcHttpStatusMeaning -Status 502).Code '502 diferenciado'
Assert-Equal 'HTTP_503_UNAVAILABLE' (Get-LtcHttpStatusMeaning -Status 503).Code '503 diferenciado'
Assert-Equal 'RESPONSE_UNVERIFIED' (Get-LtcHttpStatusMeaning -Status 200).Code '200 no se considera verificado'
Assert-Equal 'RATE_LIMITED' (Get-LtcHttpStatusMeaning -Status 429).Code '429 limite de peticiones'

Write-Host '== Estado de Psiphon (logica pura)' -ForegroundColor Cyan
$okRes = [pscustomobject]@{ Verified = $true; Classification = 'OK_VERIFIED'; Connected = $true }
$r401 = [pscustomobject]@{ Verified = $false; Classification = 'HTTP_401_SERVER_AUTH'; Connected = $true }
$r407 = [pscustomobject]@{ Verified = $false; Classification = 'PROXY_AUTH_REQUIRED'; Connected = $true }
$r403 = [pscustomobject]@{ Verified = $false; Classification = 'HTTP_403_REJECTED'; Connected = $true }
$rRef = [pscustomobject]@{ Verified = $false; Classification = 'CONNECT_REFUSED'; Connected = $false }
$rNoResp = [pscustomobject]@{ Verified = $false; Classification = 'NO_RESPONSE'; Connected = $true }
Assert-Equal 'TUNEL_VERIFICADO' (Resolve-LtcPsiphonState -Installed $true -Running $true -Results @($okRes)) 'Verificado -> TUNEL_VERIFICADO'
Assert-Equal 'PROXY_REQUIERE_AUTENTICACION' (Resolve-LtcPsiphonState -Installed $true -Running $true -Results @($r407)) '407 -> PROXY_REQUIERE_AUTENTICACION'
Assert-Equal 'SERVIDOR_RECHAZO_401' (Resolve-LtcPsiphonState -Installed $true -Running $true -Results @($r401)) '401 no se clasifica como tunel caido'
Assert-Equal 'SOLICITUD_RECHAZADA_403' (Resolve-LtcPsiphonState -Installed $true -Running $true -Results @($r403)) '403 -> SOLICITUD_RECHAZADA_403'
Assert-Equal 'PROXY_ACCESIBLE_SIN_SALIDA' (Resolve-LtcPsiphonState -Installed $true -Running $true -Results @($rNoResp)) 'Proxy accesible sin salida comprobada'
Assert-Equal 'TUNEL_NO_CONFIRMADO' (Resolve-LtcPsiphonState -Installed $true -Running $true -Results @($rRef)) 'Proceso sin proxy accesible -> tunel no confirmado'
Assert-Equal 'INSTALADO_NO_EJECUTANDOSE' (Resolve-LtcPsiphonState -Installed $true -Running $false -Results @()) 'Instalado sin proceso'
Assert-Equal 'NO_DETECTADO' (Resolve-LtcPsiphonState -Installed $false -Running $false -Results @()) 'Sin senales -> NO_DETECTADO'

Write-Host '== Deteccion de puertos y candidatos' -ForegroundColor Cyan
$netstatLines = @(
    '  TCP    127.0.0.1:1087         0.0.0.0:0              LISTENING       4321',
    '  TCP    [::1]:1086             [::]:0                 LISTENING       4321',
    '  TCP    192.168.1.20:5555      0.0.0.0:0              LISTENING       4321',
    '  TCP    127.0.0.1:9999         0.0.0.0:0              LISTENING       9999',
    '  TCP    127.0.0.1:3000         127.0.0.1:50000        ESTABLISHED     4321'
)
$nsParsed = @(ConvertFrom-LtcNetstat -Lines $netstatLines -ProcessIds @(4321))
Assert-Equal 3 $nsParsed.Count 'netstat: solo LISTENING del PID indicado (ESTABLISHED y otro PID se descartan)'
Assert-Equal 1086 (@($nsParsed | Where-Object { $_.Address -eq '::1' })[0].Port) 'netstat: IPv6 con corchetes'
Assert-Equal '127.0.0.1' (Get-LtcLoopbackHost -Address '0.0.0.0') 'Puerto 0.0.0.0 se sondea solo en loopback'
Assert-True ($null -eq (Get-LtcLoopbackHost -Address '192.168.1.20')) 'Interfaces de red externas no se sondean'
$cands = @(Get-LtcProxyCandidates -Settings $settings -Listening @([pscustomobject]@{ Address = '127.0.0.1'; Port = 1087 }) -WindowsProxy $null)
Assert-Equal 2 $cands.Count 'Candidatos: puerto escuchando + pista 1086 (1087 duplicado se elimina)'
Assert-Equal 'listening-port' (@($cands | Where-Object { $_.Port -eq 1087 })[0].Source) 'Puerto real tiene prioridad sobre la pista'

Write-Host '== Variables de entorno para aplicaciones' -ForegroundColor Cyan
$envMap = Get-LtcProxyEnvironment -HttpEndpoint ([pscustomobject]@{ Host = '127.0.0.1'; Port = 1087 }) -SocksEndpoint ([pscustomobject]@{ Host = '127.0.0.1'; Port = 1086 }) -Bypass @('localhost', '127.0.0.1', '::1', '172.23.240.1') -PreferSocks
Assert-Equal 'http://127.0.0.1:1087' $envMap['HTTP_PROXY'] 'HTTP_PROXY configurado'
Assert-Equal 'socks5h://127.0.0.1:1086' $envMap['ALL_PROXY'] 'ALL_PROXY con socks5h cuando se pide SOCKS'
Assert-True ($envMap['NO_PROXY'] -match '172\.23\.240\.1' -and $envMap['no_proxy'] -match '127\.0\.0\.1') 'NO_PROXY incluye bucle local y puente WSL'

Write-Host '== Pruebas de proxy contra servidores falsos (sockets reales en 127.0.0.1)' -ForegroundColor Cyan
$f = Start-FakeProxy -Mode 'http-204'
$r = Test-LtcHttpProxy -ProxyHost '127.0.0.1' -Port $f.Port -Probe $probe
Assert-Equal 'OK_VERIFIED' $r.Classification 'HTTP 204 -> salida verificada'
Assert-True $r.Verified 'HTTP 204 marca Verified'
Stop-FakeProxy $f
foreach ($case in @(@('http-401', 'HTTP_401_SERVER_AUTH'), @('http-403', 'HTTP_403_REJECTED'), @('http-407', 'PROXY_AUTH_REQUIRED'))) {
    $f = Start-FakeProxy -Mode $case[0]
    $r = Test-LtcHttpProxy -ProxyHost '127.0.0.1' -Port $f.Port -Probe $probe
    Assert-Equal $case[1] $r.Classification ('HTTP ' + $case[0] + ' -> ' + $case[1])
    Assert-True (-not $r.Verified) ('HTTP ' + $case[0] + ' no se marca como verificado')
    Stop-FakeProxy $f
}
$f = Start-FakeProxy -Mode 'http-silent'
$r = Test-LtcHttpProxy -ProxyHost '127.0.0.1' -Port $f.Port -Probe $probe
Assert-Equal 'NO_RESPONSE' $r.Classification 'Proxy que no responde -> NO_RESPONSE'
Assert-True $r.Connected 'Proxy silencioso sigue marcado como accesible'
Stop-FakeProxy $f
$closed = Get-FreePort
$r = Test-LtcHttpProxy -ProxyHost '127.0.0.1' -Port $closed -Probe $probe
Assert-Equal 'CONNECT_REFUSED' $r.Classification 'Puerto cerrado -> CONNECT_REFUSED'
$f = Start-FakeProxy -Mode 'socks-204'
$r = Test-LtcSocks5Proxy -ProxyHost '127.0.0.1' -Port $f.Port -Probe $probe
Assert-Equal 'OK_VERIFIED' $r.Classification 'SOCKS5 CONNECT + 204 -> salida verificada'
Stop-FakeProxy $f
$f = Start-FakeProxy -Mode 'socks-auth'
$r = Test-LtcSocks5Proxy -ProxyHost '127.0.0.1' -Port $f.Port -Probe $probe
Assert-Equal 'SOCKS_AUTH_REQUIRED' $r.Classification 'SOCKS5 que exige autenticacion se informa sin enviar credenciales'
Stop-FakeProxy $f
$f = Start-FakeProxy -Mode 'socks-refused'
$r = Test-LtcSocks5Proxy -ProxyHost '127.0.0.1' -Port $f.Port -Probe $probe
Assert-Equal 'SOCKS_CONNECTION_REFUSED' $r.Classification 'SOCKS5 CONNECT rechazado se clasifica con su codigo'
Stop-FakeProxy $f
$f = Start-FakeProxy -Mode 'http-garbage'
$auto = Invoke-LtcProxyProbe -Candidate ([pscustomobject]@{ Host = '127.0.0.1'; Port = $f.Port; Type = 'AUTO'; Source = 'test' }) -Settings ([pscustomobject]@{ proxyTest = $probe })
Assert-Equal 'NO_HTTP_RESPONSE' $auto.Classification 'Modo AUTO: respuesta no HTTP se reintenta como SOCKS5 y falla limpiamente'
Stop-FakeProxy $f

Write-Host '== Proveedores de IA y secretos' -ForegroundColor Cyan
$prov = Find-LtcProvider -Id 'arena'
$pr = Test-LtcProvider -Provider $prov -VerifiedHttpProxy $null
Assert-Equal 'PROXY_NOT_VERIFIED' $pr.Classification 'Arena (ruta psiphon) sin proxy validado no usa conexion directa'
Assert-True (-not (Test-LtcSecretName -Name '../escape')) 'Nombre de secreto con ../ rechazado'
Assert-True (-not (Test-LtcSecret -Name 'arena-token')) 'Secreto inexistente se reporta como ausente'
if ($IsWindows -or $env:OS -eq 'Windows_NT') {
    $sec = ConvertTo-SecureString -String 'valor-de-prueba-123456' -AsPlainText -Force
    $enc = ConvertFrom-SecureString -SecureString $sec
    [System.IO.File]::WriteAllText((Get-LtcSecretFile -Name 'test-secret'), $enc)
    Assert-Equal 'valor-de-prueba-123456' (Get-LtcSecretPlain -Name 'test-secret') 'DPAPI: el secreto se recupera en memoria'
    Assert-True (-not ((Get-Content -LiteralPath (Get-LtcSecretFile -Name 'test-secret') -Raw) -match 'valor-de-prueba')) 'DPAPI: el fichero no contiene el valor en claro'
    Remove-LtcSecret -Name 'test-secret' | Out-Null
} else {
    Skip-Test 'DPAPI round-trip' 'requiere Windows (DPAPI)'
}

Write-Host '== Copias de seguridad y restauracion' -ForegroundColor Cyan
$settingsPath = Get-LtcPath 'config/settings.json'
$original = [System.IO.File]::ReadAllText($settingsPath)
$bid = New-LtcBackup -Label 'test'
[System.IO.File]::WriteAllText($settingsPath, '{"modificado":true}')
$plan = @(Restore-LtcBackup -Id $bid -DryRun)
Assert-True (([System.IO.File]::ReadAllText($settingsPath)) -eq '{"modificado":true}') 'Restore --dry-run no modifica nada'
Assert-True (@($plan | Where-Object { $_.Path -eq 'config/settings.json' -and $_.Action -eq 'RESTAURAR' }).Count -eq 1) 'Dry-run planifica la restauracion'
$null = Restore-LtcBackup -Id $bid
Assert-Equal $original ([System.IO.File]::ReadAllText($settingsPath)) 'Restore recupera el contenido original'
Assert-True (@(Get-LtcBackupList | Where-Object { $_.Label -eq 'pre-restore' }).Count -ge 1) 'Se crea copia previa (pre-restore)'
try { $null = New-LtcBackup -Label '../bad'; Assert-True $false 'Etiqueta invalida rechazada' } catch { Assert-True $true 'Etiqueta con ../ rechazada' }

Write-Host '== Plugins y MCP (solo lectura)' -ForegroundColor Cyan
$pdir = Get-LtcPath 'plugins/demo-plugin'
New-Item -ItemType Directory -Path $pdir -Force | Out-Null
[System.IO.File]::WriteAllText((Join-Path $pdir 'plugin.json'), '{"id":"demo-plugin","name":"Demo","version":"0.0.1"}')
$pl1 = @(Get-LtcPlugins | Where-Object { $_.Id -eq 'demo-plugin' })[0]
Assert-True (-not $pl1.Valid) 'Manifiesto incompleto se marca como invalido'
Assert-True (($pl1.Errors -join ' ') -match "campo 'entry'") 'Se informa el campo que falta'
[System.IO.File]::WriteAllText((Join-Path $pdir 'main.ps1'), 'Write-Output "demo"')
$hash = (Get-FileHash -LiteralPath (Join-Path $pdir 'main.ps1') -Algorithm SHA256).Hash
$full = '{"id":"demo-plugin","name":"Demo","version":"0.0.1","description":"d","author":"a","compatibility":"ltc>=0.1","permissions":[],"entry":"main.ps1","dependencies":[],"sha256":"' + $hash + '"}'
[System.IO.File]::WriteAllText((Join-Path $pdir 'plugin.json'), $full)
$pl2 = @(Get-LtcPlugins | Where-Object { $_.Id -eq 'demo-plugin' })[0]
Assert-True ($pl2.Valid -and $pl2.HashOk) 'Manifiesto completo con SHA-256 correcto es valido'
Remove-Item -LiteralPath $pdir -Recurse -Force
$mcp = @(Get-LtcMcpServers)
Assert-Equal 0 $mcp.Count 'Sin servidores MCP configurados no se ejecuta nada'

Write-Host '== Auditoria de secretos' -ForegroundColor Cyan
$leak = Join-Path $tmpBase 'leak-test.json'
[System.IO.File]::WriteAllText($leak, '{"token":"ghp_0123456789abcdefghijABCDEFGHIJ012345"}')
$found = @(Find-LtcPlaintextSecrets -Root $tmpBase)
Assert-True ($found.Count -ge 1) 'La auditoria detecta un token en texto plano'
Assert-True (-not (($found | ConvertTo-Json) -match 'ghp_0123')) 'La auditoria no muestra el valor encontrado'
Remove-Item -LiteralPath $leak -Force

Write-Host '== Entorno aislado: sin Psiphon ni proxy de Windows reales' -ForegroundColor Cyan
# Se sustituye temporalmente la configuracion y el proxy de Windows para que el resultado no dependa de la maquina.
$settingsFile = Get-LtcPath 'config/settings.json'
$origSettingsText = [System.IO.File]::ReadAllText($settingsFile)
$iso = $origSettingsText | ConvertFrom-Json
$iso.psiphon.processNames = @('ltc-proceso-inexistente')
$iso.psiphon.installCandidates = @()
$iso.psiphon.hintPorts.http = (Get-FreePort)
$iso.psiphon.hintPorts.socks = (Get-FreePort)
$iso.psiphon.manualProxy.http = $null
$iso.psiphon.manualProxy.socks = $null
[System.IO.File]::WriteAllText($settingsFile, ($iso | ConvertTo-Json -Depth 8))
function Get-LtcWindowsProxy { return [pscustomobject]@{ Available = $false; Enabled = $false; Server = ''; Override = ''; AutoConfigUrl = ''; Endpoints = @(); Error = 'aislado' } }
$isoReport = Get-LtcPsiphonReport -Settings (Get-LtcSettings)
Assert-Equal 'NO_DETECTADO' $isoReport.State 'Entorno aislado: Psiphon no detectado'
Assert-True ($null -eq $isoReport.Verified) 'Entorno aislado: ningun proxy verificado'
Write-Host '== Enrutamiento de comandos y codigos de salida' -ForegroundColor Cyan
Assert-Equal 0 (Invoke-LtcCommand -Arguments @('version')) 'ltc version -> 0'
Assert-Equal 0 (Invoke-LtcCommand -Arguments @('help')) 'ltc help -> 0'
Assert-Equal 2 (Invoke-LtcCommand -Arguments @('comando-inexistente')) 'Comando desconocido -> 2 (uso)'
Assert-Equal 2 (Invoke-LtcCommand -Arguments @('launch')) 'ltc launch sin id -> 2'
Assert-Equal 1 (Invoke-LtcCommand -Arguments @('launch', 'app-que-no-existe')) 'App desconocida -> 1'
Assert-Equal 4 (Invoke-LtcCommand -Arguments @('launch', 'claude-desktop', '--dry-run')) 'Lanzar sin proxy validado -> 4 (fail-safe, no lanza)'
Assert-Equal 6 (Invoke-LtcCommand -Arguments @('proxy', 'enable')) 'proxy enable sin --dry-run -> 6 (requiere autorizacion)'
Assert-Equal 0 (Invoke-LtcCommand -Arguments @('proxy', 'enable', '--dry-run')) 'proxy enable --dry-run -> 0 (no modifica)'
Assert-Equal 6 (Invoke-LtcCommand -Arguments @('wsl', 'configure')) 'wsl configure aun no implementado -> 6'
[System.IO.File]::WriteAllText($settingsFile, $origSettingsText)

Write-Host '== Salida JSON valida' -ForegroundColor Cyan
$sw = New-Object System.IO.StringWriter
$prevOut = [Console]::Out
[Console]::SetOut($sw)
try { $null = Invoke-LtcCommand -Arguments @('proxy', 'test', '--json') } finally { [Console]::SetOut($prevOut) }
$jsonOk = $true
try { $null = ($sw.ToString() | ConvertFrom-Json) } catch { $jsonOk = $false }
Assert-True $jsonOk 'ltc proxy test --json produce JSON valido'

Write-Host '== Sin privilegios de administrador' -ForegroundColor Cyan
$sysInfo = Get-LtcSystemInfo
Assert-True ($sysInfo.IsAdmin -is [bool]) 'Detecta si la sesion es administrador (sin exigirlo)'
Assert-True (-not ((Get-Content -LiteralPath (Join-Path $root 'ltc.ps1') -Raw) -match 'RunAsAdministrator')) 'ltc.ps1 no exige administrador'
$netState = Get-LtcNetworkState
Assert-True ($netState.Adapters.Count -ge 1) 'La enumeracion de adaptadores devuelve al menos uno'
Write-Host '== Diagnostico (doctor)' -ForegroundColor Cyan
$dStatus = [pscustomobject]@{
    Version = (Get-LtcVersion); System = $sysInfo; Network = $netState; InternetDirect = [pscustomobject]@{ Reachable = $false }
    Psiphon = [pscustomobject]@{ State = 'NO_DETECTADO'; Installed = $false }; VerifiedProxy = $null
    WinHttpProxy = [pscustomobject]@{ Available = $true; Direct = $true; Server = '' }; Wsl = [pscustomobject]@{ Installed = $false; Distros = @() }
}
$checks = @(Get-LtcDoctorChecks -Status $dStatus)
Assert-True (@($checks | Where-Object { $_.Id -eq 'PSIPHON' }).Count -eq 1) 'Doctor incluye comprobacion de Psiphon'
Assert-True (@($checks | Where-Object { $_.Level -eq 'FAIL' -and $_.Id -eq 'PROXY_VALIDADO' }).Count -eq 0) 'Ausencia de proxy validado es AVISO, no ERROR'

Write-Host '== MCP (registro validado, sin ejecucion)' -ForegroundColor Cyan
$mcpErr = @(Add-LtcMcpServer -Id 'ok-srv' -Name 'Ok' -Transport 'stdio' -Command 'node' -McpArgs @('a.js') -Url '')
Assert-True ($mcpErr.Count -eq 0) 'MCP: alta valida de servidor stdio'
Assert-True (@(Read-LtcMcpStore | Where-Object { $_.id -eq 'ok-srv' -and -not $_.enabled }).Count -eq 1) 'MCP: el alta queda desactivada'
Assert-True (@(Add-LtcMcpServer -Id 'ok-srv' -Name '' -Transport 'stdio' -Command 'node' -McpArgs @() -Url '').Count -gt 0) 'MCP: rechaza ids duplicados'
Assert-True (@(Add-LtcMcpServer -Id 'web-x' -Name '' -Transport 'streamable-http' -Command '' -McpArgs @() -Url 'http://example.com/mcp').Count -gt 0) 'MCP: rechaza http fuera de localhost'
Assert-True (@(Add-LtcMcpServer -Id 'sec-x' -Name '' -Transport 'stdio' -Command 'tool' -McpArgs @('--token=ghp_abcdefghijklmnopqrstuvwxyz0123456789') -Url '').Count -gt 0) 'MCP: rechaza secretos en argumentos'
Assert-True (@(Add-LtcMcpServer -Id 'Bad_ID' -Name '' -Transport 'stdio' -Command 'node' -McpArgs @() -Url '').Count -gt 0) 'MCP: rechaza ids no validos'
Assert-True ((@(Set-LtcMcpEnabled -Id 'ok-srv' -Enabled $true)).Count -eq 0) 'MCP: activacion valida'
Assert-True ((@(Remove-LtcMcpServer -Id 'ok-srv')).Count -eq 0) 'MCP: eliminacion con copia previa'
Write-Host '== Servidores locales (solo 127.0.0.1)' -ForegroundColor Cyan
$srvRoot = Join-Path $tmpBase 'site'
New-Item -ItemType Directory -Path $srvRoot -Force | Out-Null
[System.IO.File]::WriteAllText((Join-Path $srvRoot 'index.html'), '<h1>ok</h1>')
Assert-True ($null -eq (New-LtcLocalServer -Id 'site-a' -Port 8799 -Root $srvRoot -Name 'A')) 'Servidor local: alta valida'
Assert-True ([bool](New-LtcLocalServer -Id 'site-b' -Port 80 -Root $srvRoot)) 'Servidor local: rechaza puertos privilegiados'
Assert-True ([bool](New-LtcLocalServer -Id 'site-c' -Port 8800 -Root (Join-Path $tmpBase 'no-existe'))) 'Servidor local: rechaza carpeta inexistente'
Assert-True ($null -ne (Get-LtcServerFile -RequestPath '/index.html' -Root $srvRoot)) 'Servidor local: sirve archivos dentro de la raiz'
Assert-True ($null -eq (Get-LtcServerFile -RequestPath '/../../etc/passwd' -Root $srvRoot)) 'Servidor local: bloquea path traversal'
$srvDef = Get-Content -LiteralPath (Get-LtcPath 'servers/site-a.json') -Raw | ConvertFrom-Json
Assert-True ($srvDef.bind -eq '127.0.0.1') 'Servidor local: bind fijado a 127.0.0.1'
Write-Host '== Instalacion (simulacion por defecto)' -ForegroundColor Cyan
$script:LtcEntry = Join-Path $root 'ltc.ps1'
$savedInst = $env:LTC_INSTALL_DIR
$env:LTC_INSTALL_DIR = Join-Path $tmpBase 'inst'
$null = Invoke-LtcInstall
Assert-True (-not (Test-Path -LiteralPath (Join-Path $tmpBase 'inst'))) 'install sin --yes no escribe nada'
$env:LTC_INSTALL_DIR = $savedInst
$plan = Get-LtcInstallPlan -Base (Join-Path $tmpBase 'inst') -RepoRoot $root -DistFile $null
Assert-True (@($plan.Steps).Count -ge 3) 'El plan de instalacion lista los pasos'
Write-Host '== Build de distribucion' -ForegroundColor Cyan
& (Join-Path $root 'build/build.ps1') | Out-Null
$distTxt = [System.IO.File]::ReadAllText((Join-Path $root 'dist/ltc.ps1'))
Assert-True ($distTxt.Contains('$script:LtcEmbeddedConfig') -and $distTxt.Contains('function Invoke-LtcCommand')) 'dist/ltc.ps1 incluye modulos y configuracion'
Assert-True (-not ($distTxt -match 'ghp_[A-Za-z0-9]{20,}')) 'dist/ltc.ps1 no contiene tokens'

Write-Host '== Interfaz para agentes' -ForegroundColor Cyan
Assert-True (@(Set-LtcManualProxy -HttpProxy '10.0.0.5:8080' -SocksProxy '').Count -gt 0) 'Agente: proxy manual rechaza hosts remotos'
Assert-True (@(Set-LtcManualProxy -HttpProxy 'no-es-endpoint' -SocksProxy '').Count -gt 0) 'Agente: proxy manual rechaza texto invalido'
Assert-True (@(Set-LtcManualProxy -HttpProxy '' -SocksProxy '').Count -gt 0) 'Agente: proxy manual exige al menos un endpoint'
Assert-True ((@(Set-LtcManualProxy -HttpProxy '127.0.0.1:19087' -SocksProxy '127.0.0.1:19086')).Count -eq 0) 'Agente: proxy manual loopback valido'
$ovRaw = Get-Content -LiteralPath (Get-LtcPath 'data/settings.local.json') -Raw | ConvertFrom-Json
Assert-True ($ovRaw.psiphon.manualProxy.http -eq '127.0.0.1:19087') 'Agente: el overlay se escribe en data/'
$effSettings = Get-LtcSettings
Assert-True ($effSettings.psiphon.manualProxy.socks -eq '127.0.0.1:19086') 'Agente: Get-LtcSettings aplica el overlay'
Clear-LtcManualProxy
Assert-True (-not (Test-Path -LiteralPath (Get-LtcPath 'data/settings.local.json'))) 'Agente: clear-manual elimina el overlay'
$rNoProxy = New-LtcConnectReport -AppId 'x' -Code 4 -DryRun $false -Socks $false -Run $null
Assert-True ($rNoProxy.status -eq 'PROXY_NOT_VERIFIED' -and $rNoProxy.trafficVerified -eq $false) 'Agente: connect sin proxy informa PROXY_NOT_VERIFIED'
Assert-True ((New-LtcConnectReport -AppId 'x' -Code 0 -DryRun $true -Socks $false -Run $null).status -eq 'DRY_RUN') 'Agente: connect dry-run informa DRY_RUN'
Assert-True ((New-LtcConnectReport -AppId 'x' -Code 4 -DryRun $false -Socks $true -Run $null).status -eq 'SOCKS_NOT_VERIFIED') 'Agente: connect --socks sin SOCKS informa SOCKS_NOT_VERIFIED'
$exeTmp = Join-Path $tmpBase 'fake-app.exe'
[System.IO.File]::WriteAllBytes($exeTmp, [byte[]](1, 2, 3))
Assert-True ((@(Set-LtcAppPath -Id 'claude-code' -Exe $exeTmp)).Count -eq 0) 'Agente: apps set-path con ejecutable existente'
$appsNow = @(Get-LtcMergedApps | Where-Object { $_.id -eq 'claude-code' })
Assert-True ($appsNow.Count -eq 1 -and @($appsNow[0].paths)[0] -eq (Resolve-Path -LiteralPath $exeTmp).ProviderPath) 'Agente: la ruta queda en applications.local.json'
Assert-True ([bool]$appsNow[0].mechanismVerified -eq $false) 'Agente: set-path no marca la app como verificada'
Assert-True (@(Set-LtcAppPath -Id 'app-inexistente' -Exe $exeTmp).Count -gt 0) 'Agente: apps set-path rechaza ids desconocidos'
Assert-True (@(Set-LtcAppPath -Id 'claude-code' -Exe (Join-Path $tmpBase 'nope.exe')).Count -gt 0) 'Agente: apps set-path rechaza rutas inexistentes'
Remove-Item -LiteralPath (Get-LtcPath 'config/applications.local.json') -Force -ErrorAction SilentlyContinue

# Limpieza
Remove-Item -LiteralPath $tmpBase -Recurse -Force -ErrorAction SilentlyContinue
Write-Host ''
Write-Host ("RESULTADO: {0} correctas, {1} fallidas, {2} omitidas" -f $script:Pass, $script:Fail, $script:Skip) -ForegroundColor $(if ($script:Fail -eq 0) { 'Green' } else { 'Red' })
if ($script:Fail -gt 0) { exit 1 }
exit 0
