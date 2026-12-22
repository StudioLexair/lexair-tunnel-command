#requires -Version 5.1
<#
.SYNOPSIS
  LEXAIR TUNNEL COMMAND (LTC): punto de entrada del programa.
.EXAMPLE
  ltc status
  ltc proxy test --json
#>
[CmdletBinding()]
param(
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$LtcArgs
)

$script:LtcEntry = $PSCommandPath

#@LTC-LOAD-BEGIN
# Build de distribucion: modulos incrustados.
# ---- Configuracion por defecto incrustada (generada por build/build.ps1) ----
$script:LtcEmbeddedConfig = @{
    'applications.json' = @'
{
  "_nota": "mechanismVerified=false en todas las entradas: el mecanismo es una hipotesis hasta probarlo. Ajuste rutas en config/applications.local.json.",
  "apps": [
    {
      "id": "claude-desktop",
      "name": "Claude Desktop",
      "category": "ia-escritorio",
      "processNames": ["Claude"],
      "pathPatterns": ["*\\AnthropicClaude\\*", "*\\Claude\\Claude.exe"],
      "commands": [],
      "paths": ["%LOCALAPPDATA%\\AnthropicClaude\\claude.exe"],
      "mechanism": "NATIVE_PROXY",
      "mechanismVerified": false,
      "proxyArgs": ["--proxy-server={HTTP_PROXY}"],
      "extraEnv": {},
      "notes": "Aplicacion Electron. El paso de --proxy-server no esta verificado; LTC no garantiza que Claude use el proxy."
    },
    {
      "id": "claude-code",
      "name": "Claude Code (CLI)",
      "category": "ia-cli",
      "processNames": ["claude"],
      "pathPatterns": [],
      "commands": ["claude"],
      "paths": [],
      "mechanism": "ENV_PROXY",
      "mechanismVerified": false,
      "extraEnv": { "NODE_USE_ENV_PROXY": "1" },
      "notes": "Node.js: las variables HTTP(S)_PROXY solo se respetan segun la version de Node. Verificar antes de confiar."
    },
    {
      "id": "vscode",
      "name": "Visual Studio Code",
      "category": "editor",
      "processNames": ["Code"],
      "pathPatterns": ["*\\Microsoft VS Code\\*"],
      "commands": ["code"],
      "paths": ["%LOCALAPPDATA%\\Programs\\Microsoft VS Code\\Code.exe"],
      "mechanism": "NATIVE_PROXY",
      "mechanismVerified": false,
      "notes": "Usa su propio ajuste http.proxy. Sin verificar desde LTC."
    },
    {
      "id": "codex",
      "name": "Codex CLI",
      "category": "ia-cli",
      "processNames": ["codex"],
      "pathPatterns": [],
      "commands": ["codex"],
      "paths": [],
      "mechanism": "ENV_PROXY",
      "mechanismVerified": false,
      "notes": "Pendiente de verificar que respete HTTP(S)_PROXY y ALL_PROXY."
    },
    {
      "id": "opencode",
      "name": "OpenCode",
      "category": "ia-cli",
      "processNames": ["opencode"],
      "pathPatterns": [],
      "commands": ["opencode"],
      "paths": [],
      "mechanism": "UNKNOWN",
      "mechanismVerified": false,
      "notes": "Mecanismo de proxy no documentado en esta version."
    },
    {
      "id": "node",
      "name": "Node.js",
      "category": "runtime",
      "processNames": ["node"],
      "pathPatterns": [],
      "commands": ["node"],
      "paths": [],
      "mechanism": "ENV_PROXY",
      "mechanismVerified": false,
      "notes": "Ver NODE_USE_ENV_PROXY segun la version instalada."
    },
    {
      "id": "npm",
      "name": "npm",
      "category": "runtime",
      "processNames": ["npm"],
      "pathPatterns": [],
      "commands": ["npm"],
      "paths": [],
      "mechanism": "ENV_PROXY",
      "mechanismVerified": false,
      "notes": "npm lee HTTP(S)_PROXY del entorno o de su configuracion propia."
    },
    {
      "id": "git",
      "name": "Git",
      "category": "herramienta",
      "processNames": ["git", "git-remote-https"],
      "pathPatterns": [],
      "commands": ["git"],
      "paths": ["%ProgramFiles%\\Git\\cmd\\git.exe"],
      "mechanism": "ENV_PROXY",
      "mechanismVerified": false,
      "notes": "Git usa libcurl: admite HTTP(S)_PROXY y ALL_PROXY (socks5h con --socks)."
    },
    {
      "id": "python",
      "name": "Python",
      "category": "runtime",
      "processNames": ["python", "python3", "py"],
      "pathPatterns": [],
      "commands": ["python"],
      "paths": [],
      "mechanism": "ENV_PROXY",
      "mechanismVerified": false,
      "notes": "urllib y requests leen HTTP(S)_PROXY; otros paquetes pueden no hacerlo."
    },
    {
      "id": "powershell",
      "name": "Windows PowerShell",
      "category": "shell",
      "processNames": ["powershell", "pwsh"],
      "pathPatterns": [],
      "commands": ["powershell"],
      "paths": [],
      "mechanism": "SYSTEM_PROXY",
      "mechanismVerified": false,
      "notes": "Invoke-WebRequest usa el proxy del sistema; no depende de variables de entorno."
    }
  ]
}
'@
    'mcp.json' = @'
{
  "_nota": "Solo transportes stdio y streamable-http. Ningun servidor se ejecuta automaticamente.",
  "servers": []
}
'@
    'providers.json' = @'
{
  "_nota": "Solo URLs base conocidas. No se inventan endpoints de modelos. Las claves se guardan con 'ltc secret set <secretName>'.",
  "providers": [
    {
      "id": "arena",
      "name": "Arena API",
      "baseUrl": "https://api.arena.ai",
      "apiType": "custom",
      "authScheme": "bearer",
      "secretName": "arena-token",
      "route": "psiphon",
      "defaultModel": null,
      "enabled": true
    },
    {
      "id": "freellmapi",
      "name": "FreeLLMAPI (local)",
      "baseUrl": "http://127.0.0.1:31415",
      "apiType": "openai-compatible",
      "authScheme": "none",
      "secretName": null,
      "route": "direct",
      "defaultModel": null,
      "enabled": true
    }
  ]
}
'@
    'settings.json' = @'
{
  "schemaVersion": 1,
  "psiphon": {
    "processNames": ["psiphon3", "psiphon-tunnel-core", "Psiphon3", "psiphon"],
    "installCandidates": [
      "%LOCALAPPDATA%\\Psiphon3\\psiphon3.exe",
      "%ProgramFiles%\\Psiphon3\\psiphon3.exe"
    ],
    "hintPorts": { "http": 1087, "socks": 1086 },
    "manualProxy": { "http": null, "socks": null }
  },
  "network": {
    "internetProbeHost": "1.1.1.1",
    "internetProbePort": 443,
    "timeoutMs": 3000,
    "monitorIntervalSec": 30
  },
  "proxyTest": {
    "targetHost": "connectivitycheck.gstatic.com",
    "targetPort": 80,
    "targetPath": "/generate_204",
    "timeoutMs": 8000
  },
  "localBypass": ["localhost", "127.0.0.1", "::1", "172.23.240.1"],
  "wsl": { "bridgePort": 1088 }
}
'@
}

# ---- src/Core/Configuration.psm1 ----
# Rutas, configuracion y codigos de salida de LTC.

$script:LtcVersion = '0.2.0'
$script:LtcHome = $null
$script:LtcExit = @{
    OK                  = 0   # correcto
    ERROR               = 1   # error general o verificacion fallida
    USAGE               = 2   # uso incorrecto de comando o parametros
    PSIPHON_NOT_FOUND   = 3   # Psiphon no detectado
    PROXY_NOT_VERIFIED  = 4   # no hay proxy validado con salida comprobada
    PROXY_AUTH_REQUIRED = 5   # el proxy exige autenticacion (407)
    NOT_IMPLEMENTED     = 6   # funcion aun no implementada en esta version
    CANCELLED           = 7   # cancelado por el usuario
}

function Get-LtcVersion { return $script:LtcVersion }

function Set-LtcHome {
    param([Parameter(Mandatory = $true)][string]$Path)
    $script:LtcHome = [System.IO.Path]::GetFullPath($Path)
}

function Get-LtcHome {
    if (-not $script:LtcHome) { throw 'LTC_HOME no esta inicializado.' }
    return $script:LtcHome
}

# Devuelve una ruta dentro de LTC_HOME. Rechaza rutas con '..' para evitar salir del directorio.
function Get-LtcPath {
    param([Parameter(Mandatory = $true)][string]$Name)
    $norm = $Name -replace '\\', '/'
    if ($norm -match '(^|/)\.\.(/|$)') { throw "Ruta no permitida: $Name" }
    $rel = $norm.Replace('/', [string][IO.Path]::DirectorySeparatorChar)
    return (Join-Path (Get-LtcHome) $rel)
}

function Read-LtcJsonFile {
    param([Parameter(Mandatory = $true)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "No existe el archivo: $Path" }
    $text = [System.IO.File]::ReadAllText($Path, [System.Text.Encoding]::UTF8)
    try {
        return ($text | ConvertFrom-Json)
    } catch {
        throw "JSON no valido en '$Path': $($_.Exception.Message)"
    }
}

function Get-LtcConfig {
    param([Parameter(Mandatory = $true)][string]$Name)
    return (Read-LtcJsonFile -Path (Get-LtcPath ('config/' + $Name)))
}

function Get-LtcSettings {
    # config/settings.json con un overlay local opcional (data/settings.local.json) para el proxy manual.
    $s = Get-LtcConfig -Name 'settings.json'
    $ov = Get-LtcPath 'data/settings.local.json'
    if (Test-Path -LiteralPath $ov -PathType Leaf) {
        $o = Read-LtcJsonFile -Path $ov
        if ($o.psiphon -and $o.psiphon.manualProxy) {
            $s.psiphon.manualProxy = $o.psiphon.manualProxy
        }
    }
    return $s
}

# Lee applications.json y, si existe, aplica config\applications.local.json (sustituye o anade por id).
function Get-LtcMergedApps {
    $base = @((Get-LtcConfig -Name 'applications.json').apps)
    $localPath = Get-LtcPath 'config/applications.local.json'
    if (-not (Test-Path -LiteralPath $localPath -PathType Leaf)) { return $base }
    $local = @((Read-LtcJsonFile -Path $localPath).apps)
    $merged = New-Object System.Collections.ArrayList
    foreach ($b in $base) {
        $o = $local | Where-Object { $_.id -eq $b.id } | Select-Object -First 1
        if ($o) { [void]$merged.Add($o) } else { [void]$merged.Add($b) }
    }
    foreach ($l in $local) {
        if (-not ($base | Where-Object { $_.id -eq $l.id })) { [void]$merged.Add($l) }
    }
    return @($merged.ToArray())
}

# ---- src/Core/Logger.psm1 ----
# Registro de eventos con redaccion de secretos y rotacion simple.

$script:LtcLogMaxBytes = 1MB
$script:LtcLogKeep = 3

# Oculta tokens, claves y cabeceras de autenticacion antes de escribir en cualquier salida.
function Hide-LtcSecrets {
    param([string]$Text)
    if ([string]::IsNullOrEmpty($Text)) { return $Text }
    $t = $Text
    $t = [regex]::Replace($t, '(?i)(bearer\s+)[A-Za-z0-9\-\._~\+/]+=*', '$1[REDACTED]')
    $t = [regex]::Replace($t, '(?i)((?:api[_-]?key|apikey|token|secret|password|passwd|authorization|cookie|x-api-key)\s*[:=]\s*)\S+', '$1[REDACTED]')
    $t = [regex]::Replace($t, '\b(?:gh[pousr]_|github_pat_)[A-Za-z0-9_]+', '[REDACTED]')
    $t = [regex]::Replace($t, '\bcfat_[A-Za-z0-9_]+', '[REDACTED]')
    $t = [regex]::Replace($t, '\bsk-[A-Za-z0-9_\-]{8,}', '[REDACTED]')
    return $t
}

function Get-LtcLogDir {
    return (Get-LtcPath 'logs')
}

function Invoke-LtcLogRotation {
    param([Parameter(Mandatory = $true)][string]$Dir)
    for ($i = $script:LtcLogKeep - 1; $i -ge 1; $i--) {
        $src = Join-Path $Dir ("ltc.$i.log")
        $dst = Join-Path $Dir ("ltc.$($i + 1).log")
        if (Test-Path -LiteralPath $src) { Move-Item -LiteralPath $src -Destination $dst -Force }
    }
    $current = Join-Path $Dir 'ltc.log'
    if (Test-Path -LiteralPath $current) { Move-Item -LiteralPath $current -Destination (Join-Path $Dir 'ltc.1.log') -Force }
}

function Write-LtcLog {
    param(
        [ValidateSet('DEBUG', 'INFO', 'WARNING', 'ERROR')][string]$Level = 'INFO',
        [Parameter(Mandatory = $true)][string]$Message
    )
    # El registro nunca debe romper la ejecucion principal.
    try {
        $dir = Get-LtcLogDir
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        $file = Join-Path $dir 'ltc.log'
        if ((Test-Path -LiteralPath $file) -and ((Get-Item -LiteralPath $file).Length -gt $script:LtcLogMaxBytes)) {
            Invoke-LtcLogRotation -Dir $dir
        }
        $stamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
        $line = '{0} [{1}] {2}' -f $stamp, $Level, (Hide-LtcSecrets -Text $Message)
        Add-Content -LiteralPath $file -Value $line -Encoding UTF8
    } catch {
        # Sin accion: fallo de registro no es fatal.
        $null = $_
    }
}

function Get-LtcLogTail {
    param([int]$Lines = 200)
    $file = Join-Path (Get-LtcLogDir) 'ltc.log'
    if (-not (Test-Path -LiteralPath $file)) { return @() }
    return @(Get-Content -LiteralPath $file -Tail $Lines -Encoding UTF8 | ForEach-Object { Hide-LtcSecrets -Text $_ })
}

# ---- src/Core/Output.psm1 ----
# Salida en consola: mensajes con estado, cabeceras y JSON. Solo ASCII en los marcadores.

# Modo agente (--json): los mensajes van a stderr y stdout queda solo para el JSON.
if ($null -eq $script:LtcQuiet) { $script:LtcQuiet = $false }

function Write-LtcMsg {
    param([string]$Text, [ConsoleColor]$Color = [ConsoleColor]::Gray)
    if ($script:LtcQuiet) { [Console]::Error.WriteLine($Text); return }
    Write-Host $Text -ForegroundColor $Color
}

function Write-LtcLine {
    param([string]$Text = '', [ConsoleColor]$Color = [ConsoleColor]::Gray)
    Write-LtcMsg -Text $Text -Color $Color
}

function Write-LtcOk { param([string]$Text) Write-LtcMsg -Text ('[ OK  ] ' + $Text) -Color Green }
function Write-LtcWarn { param([string]$Text) Write-LtcMsg -Text ('[AVISO] ' + $Text) -Color Yellow }
function Write-LtcFail { param([string]$Text) Write-LtcMsg -Text ('[ERROR] ' + $Text) -Color Red }
function Write-LtcInfo { param([string]$Text) Write-LtcMsg -Text ('[INFO ] ' + $Text) -Color Cyan }

function Write-LtcHeader {
    param([Parameter(Mandatory = $true)][string]$Title)
    $bar = '=' * 48
    Write-LtcMsg -Text ''
    Write-LtcMsg -Text $bar -Color DarkCyan
    Write-LtcMsg -Text ('  ' + $Title) -Color Cyan
    Write-LtcMsg -Text $bar -Color DarkCyan
}

# Escribe JSON en stdout sin pasar por el pipeline (no contamina el codigo de salida).
function Write-LtcJson {
    param([Parameter(Mandatory = $true)]$Object)
    $json = ConvertTo-Json -InputObject $Object -Depth 8
    [Console]::Out.WriteLine($json)
}

function Get-LtcStateLabel {
    param([string]$State)
    $labels = @{
        TUNEL_VERIFICADO                 = 'Salida verificada a traves del proxy'
        PROXY_REQUIERE_AUTENTICACION     = 'Proxy requiere autenticacion (407)'
        SERVIDOR_RECHAZO_401             = 'Servidor respondio 401 (no concluyente para el tunel)'
        SOLICITUD_RECHAZADA_403          = 'Solicitud rechazada (403)'
        PROXY_ACCESIBLE_SIN_SALIDA       = 'Proxy accesible, salida no comprobada'
        TUNEL_NO_CONFIRMADO              = 'Psiphon en ejecucion sin proxy accesible'
        INSTALADO_NO_EJECUTANDOSE        = 'Psiphon instalado, no ejecutandose'
        NO_DETECTADO                     = 'Psiphon no detectado'
    }
    if ($labels.ContainsKey($State)) { return $labels[$State] }
    return $State
}

function Get-LtcShortState {
    param([string]$State)
    switch ($State) {
        'TUNEL_VERIFICADO'             { return 'DETECTADO (salida verificada)' }
        'PROXY_REQUIERE_AUTENTICACION' { return 'DETECTADO (requiere autenticacion)' }
        'SERVIDOR_RECHAZO_401'         { return 'DETECTADO (401, no concluyente)' }
        'SOLICITUD_RECHAZADA_403'      { return 'DETECTADO (403 rechazado)' }
        'PROXY_ACCESIBLE_SIN_SALIDA'   { return 'DETECTADO (proxy accesible, salida no comprobada)' }
        'TUNEL_NO_CONFIRMADO'          { return 'EJECUTANDOSE (tunel no confirmado)' }
        'INSTALADO_NO_EJECUTANDOSE'    { return 'INSTALADO (no ejecutandose)' }
        default                        { return 'NO DETECTADO' }
    }
}

# ---- src/Core/Bootstrap.psm1 ----
# Inicializacion: determina LTC_HOME, crea directorios y escribe configuracion por defecto si falta.

function Initialize-LtcRuntime {
    param([Parameter(Mandatory = $true)][string]$ScriptRoot)
    $ltcHome = $null
    if ($env:LTC_HOME) {
        $ltcHome = $env:LTC_HOME
    } elseif (Test-Path -LiteralPath (Join-Path $ScriptRoot 'src/Modules.psd1')) {
        # Modo repositorio: los datos viven junto al codigo.
        $ltcHome = $ScriptRoot
    } else {
        # Modo instalado / dist: datos en el perfil del usuario (sin privilegios de administrador).
        $base = $env:LOCALAPPDATA
        if (-not $base) { $base = [Environment]::GetFolderPath('UserProfile') }
        $ltcHome = Join-Path $base 'LexairTunnelCommand'
    }
    Set-LtcHome -Path $ltcHome
    $seed = $null
    if (Test-Path -LiteralPath (Join-Path $ScriptRoot 'src/Modules.psd1')) { $seed = $ScriptRoot }
    Initialize-LtcDirectories -SeedFrom $seed
    Write-LtcLog -Level DEBUG -Message ("Inicio LTC " + (Get-LtcVersion) + " home=" + (Get-LtcHome))
}

function Initialize-LtcDirectories {
    param([string]$SeedFrom = $null)
    foreach ($d in @('config', 'config/profiles', 'data', 'data/secrets', 'logs', 'backups', 'plugins', 'servers')) {
        $p = Get-LtcPath $d
        if (-not (Test-Path -LiteralPath $p)) { New-Item -ItemType Directory -Path $p -Force | Out-Null }
    }
    # Copia la configuracion por defecto del repositorio (si existe) sin sobrescribir nada.
    if ($SeedFrom) {
        $seedDir = Join-Path $SeedFrom 'config'
        foreach ($f in @(Get-ChildItem -LiteralPath $seedDir -Filter '*.json' -File -ErrorAction SilentlyContinue)) {
            $target = Get-LtcPath ('config/' + $f.Name)
            if (-not (Test-Path -LiteralPath $target)) { Copy-Item -LiteralPath $f.FullName -Destination $target }
        }
    }
    # Solo en modo dist: copia la configuracion por defecto si el usuario aun no tiene una.
    if ($script:LtcEmbeddedConfig) {
        foreach ($k in $script:LtcEmbeddedConfig.Keys) {
            $target = Get-LtcPath ('config/' + $k)
            if (-not (Test-Path -LiteralPath $target)) {
                $enc = New-Object System.Text.UTF8Encoding($false)
                [System.IO.File]::WriteAllText($target, [string]$script:LtcEmbeddedConfig[$k], $enc)
            }
        }
    }
}

# True solo en consola interactiva (no en tuberias ni tareas programadas).
function Test-LtcInteractive {
    try {
        return ([Environment]::UserInteractive -and -not [Console]::IsInputRedirected)
    } catch {
        return $false
    }
}

# ---- src/Core/CommandRouter.psm1 ----
# Enrutador de comandos: analiza argumentos y llama al manejador adecuado.

$script:LtcValueFlags = @('interval', 'count', 'name', 'label', 'id', 'socks-port', 'port', 'root', 'transport', 'command', 'url', 'http-proxy', 'socks-proxy')

function ConvertTo-LtcArgs {
    param([string[]]$Arguments)
    $pos = New-Object System.Collections.ArrayList
    $flags = @{}
    $list = @($Arguments)
    for ($i = 0; $i -lt $list.Count; $i++) {
        $t = [string]$list[$i]
        if ($t -match '^--([a-zA-Z][\w-]*)=(.*)$') {
            $flags[$matches[1].ToLowerInvariant()] = $matches[2]
            continue
        }
        if ($t -match '^--([a-zA-Z][\w-]*)$') {
            $name = $matches[1].ToLowerInvariant()
            if (($script:LtcValueFlags -contains $name) -and (($i + 1) -lt $list.Count)) {
                $i++
                $flags[$name] = [string]$list[$i]
            } else {
                $flags[$name] = $true
            }
            continue
        }
        if ($t -match '^-([a-zA-Z])$') {
            $flags[$matches[1].ToLowerInvariant()] = $true
            continue
        }
        [void]$pos.Add($t)
    }
    return @{ Positional = @($pos.ToArray()); Flags = $flags }
}

function Write-LtcPending {
    param([string]$Command)
    Write-LtcWarn ("No implementado en esta version: 'ltc $Command'. Consulte docs/ROADMAP.md.")
    return $script:LtcExit.NOT_IMPLEMENTED
}

# Punto unico de despacho. Devuelve el codigo de salida.
function Invoke-LtcCommand {
    param([string[]]$Arguments)
    $p = ConvertTo-LtcArgs -Arguments $Arguments
    $pos = @($p.Positional)
    $flags = $p.Flags
    $cmd = ''
    if ($pos.Count -ge 1) { $cmd = $pos[0].ToLowerInvariant() }
    $sub = ''
    if ($pos.Count -ge 2) { $sub = $pos[1].ToLowerInvariant() }
    $rest = @()
    if ($pos.Count -ge 3) { $rest = @($pos[2..($pos.Count - 1)]) }
    if ($flags.ContainsKey('help')) { $cmd = 'help' }

    switch ($cmd) {
        ''         { if (Test-LtcInteractive) { return (Invoke-LtcMenu) } else { return (Show-LtcHelp) } }
        'help'     { return (Show-LtcHelp) }
        '-h'       { return (Show-LtcHelp) }
        'version'  { return (Invoke-LtcCmdVersion) }
        'status'   { return (Invoke-LtcCmdStatus -Flags $flags) }
        'doctor'   { return (Invoke-LtcCmdDoctor -Flags $flags) }
        'scan'     { return (Invoke-LtcCmdScan -Flags $flags) }
        'monitor'  { return (Invoke-LtcCmdMonitor -Flags $flags) }
        'report'   { return (Invoke-LtcCmdReport) }
        'network'  { return (Invoke-LtcCmdNetwork -Sub $sub -Flags $flags) }
        'proxy'    { return (Invoke-LtcCmdProxy -Sub $sub -Flags $flags) }
        'apps'     { return (Invoke-LtcCmdApps -Sub $sub -Rest $rest -Flags $flags) }
        'launch'   { return (Invoke-LtcCmdLaunch -AppId $sub -Flags $flags) }
        'wsl'      { return (Invoke-LtcCmdWsl -Sub $sub -Flags $flags) }
        'ai'       { return (Invoke-LtcCmdAi -Sub $sub -Rest $rest -Flags $flags) }
        'mcp'      { return (Invoke-LtcCmdMcp -Sub $sub -Rest $rest -Flags $flags) }
        'plugin'   { return (Invoke-LtcCmdPlugin -Sub $sub -Rest $rest -Flags $flags) }
        'server'   { return (Invoke-LtcCmdServer -Sub $sub -Rest $rest -Flags $flags) }
        'secret'   { return (Invoke-LtcCmdSecret -Sub $sub -Rest $rest -Flags $flags) }
        'security' { return (Invoke-LtcCmdSecurity -Sub $sub -Rest $rest -Flags $flags) }
        'backup'   { return (Invoke-LtcCmdBackup -Sub $sub -Rest $rest -Flags $flags) }
        'restore'  { return (Invoke-LtcCmdRestore -Id $sub -Flags $flags) }
        'connect'  { return (Invoke-LtcCmdConnect -AppId $sub -Flags $flags) }
        'capabilities' { return (Invoke-LtcCmdCapabilities) }
        'install'  { return (Invoke-LtcInstall -Yes:$flags.ContainsKey('yes')) }
        'uninstall' { return (Invoke-LtcUninstall -Yes:$flags.ContainsKey('yes') -Purge:$flags.ContainsKey('purge')) }
        default {
            Write-LtcFail ("Comando desconocido: '$cmd'. Use 'ltc help'.")
            return $script:LtcExit.USAGE
        }
    }
}

# ---- src/Network/NetworkDetector.psm1 ----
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

# ---- src/Network/ProxyTester.psm1 ----
# Pruebas reales de proxy HTTP y SOCKS5. Solo via el proxy indicado: nunca usa conexion directa como alternativa.
# Clasificacion: 204 del destino de comprobacion = salida verificada. Cualquier otra cosa no lo es.

function Get-LtcHttpStatusMeaning {
    param([Parameter(Mandatory = $true)][int]$Status)
    $code = 'UNKNOWN_STATUS'
    $msg = "Codigo HTTP $Status no reconocido."
    switch ($Status) {
        200 { $code = 'RESPONSE_UNVERIFIED'; $msg = '200 recibido: no se puede confirmar que proceda del destino (puede ser una pagina del proxy).' }
        204 { $code = 'OK_VERIFIED'; $msg = '204 del destino de comprobacion a traves del proxy.' }
        301 { $code = 'REDIRECTED'; $msg = 'Redireccion 301: no se considera verificacion.' }
        302 { $code = 'REDIRECTED'; $msg = 'Redireccion 302: no se considera verificacion.' }
        307 { $code = 'REDIRECTED'; $msg = 'Redireccion 307: no se considera verificacion.' }
        308 { $code = 'REDIRECTED'; $msg = 'Redireccion 308: no se considera verificacion.' }
        400 { $code = 'HTTP_400'; $msg = '400: peticion no valida para el servidor.' }
        401 { $code = 'HTTP_401_SERVER_AUTH'; $msg = '401: el servidor respondio y rechazo la autenticacion. No indica fallo del tunel.' }
        403 { $code = 'HTTP_403_REJECTED'; $msg = '403: el destino rechazo la peticion. No demuestra que Psiphon este desconectado.' }
        407 { $code = 'PROXY_AUTH_REQUIRED'; $msg = '407: el proxy exige autenticacion o hay intermediacion. Analizar por separado.' }
        429 { $code = 'RATE_LIMITED'; $msg = '429: limite de peticiones alcanzado.' }
        500 { $code = 'HTTP_500'; $msg = '500: error interno del servidor.' }
        502 { $code = 'HTTP_502_BAD_GATEWAY'; $msg = '502: puerta de enlace incorrecta; puede indicar fallo del proxy o del tunel.' }
        503 { $code = 'HTTP_503_UNAVAILABLE'; $msg = '503: servicio no disponible temporalmente.' }
    }
    if ($code -eq 'UNKNOWN_STATUS') {
        if ($Status -ge 300 -and $Status -lt 400) { $code = 'REDIRECTED'; $msg = "Redireccion $Status." }
        elseif ($Status -ge 500 -and $Status -le 599) { $code = 'HTTP_5XX'; $msg = "Error de servidor $Status." }
    }
    return [pscustomobject]@{ Code = $code; Status = $Status; Message = $msg }
}

function New-LtcProbeResult {
    param([string]$Type, [string]$EndpointHost, [int]$Port)
    return [pscustomobject]@{
        Type           = $Type
        Endpoint       = ('{0}:{1}' -f $EndpointHost, $Port)
        Host           = $EndpointHost
        Port           = $Port
        Connected      = $false
        Classification = 'NOT_TESTED'
        Status         = $null
        Verified       = $false
        Message        = ''
    }
}

function Read-LtcLine {
    param($Stream, [int]$Max = 2048)
    $sb = New-Object System.Text.StringBuilder
    while ($sb.Length -lt $Max) {
        $b = $Stream.ReadByte()
        if ($b -lt 0 -or $b -eq 10) { break }
        [void]$sb.Append([char]$b)
    }
    return $sb.ToString().TrimEnd([char]13)
}

function Read-LtcExact {
    param($Stream, [int]$Count)
    $buf = New-Object byte[] $Count
    $off = 0
    while ($off -lt $Count) {
        $n = $Stream.Read($buf, $off, $Count - $off)
        if ($n -le 0) { throw 'Conexion cerrada por el proxy.' }
        $off += $n
    }
    return ,$buf
}

# Interpreta la linea de estado HTTP y completa el resultado.
function Set-LtcStatusLineResult {
    param($Result, [string]$StatusLine)
    if ([string]::IsNullOrEmpty($StatusLine) -or $StatusLine -notmatch '^HTTP/\d(\.\d)?\s+(\d{3})') {
        $Result.Classification = 'NO_HTTP_RESPONSE'
        $Result.Message = 'El puerto respondio pero no con HTTP valido.'
        return $Result
    }
    $status = [int]$matches[2]
    $meaning = Get-LtcHttpStatusMeaning -Status $status
    $Result.Status = $status
    $Result.Classification = $meaning.Code
    $Result.Message = $meaning.Message
    $Result.Verified = ($meaning.Code -eq 'OK_VERIFIED')
    return $Result
}

function Set-LtcTransportFailure {
    param($Result, $Exception)
    if ($Exception -is [System.TimeoutException]) {
        $Result.Classification = 'CONNECT_TIMEOUT'
        $Result.Message = 'Tiempo agotado al conectar con el puerto.'
    } elseif (-not $Result.Connected) {
        $Result.Classification = 'CONNECT_REFUSED'
        $Result.Message = 'Puerto cerrado o sin escucha en 127.0.0.1 / host indicado.'
    } else {
        $Result.Classification = 'NO_RESPONSE'
        $Result.Message = 'Conectado, pero sin respuesta valida dentro del tiempo: ' + $Exception.Message
    }
    return $Result
}

# Prueba un proxy HTTP enviando una peticion absoluta al destino de comprobacion.
function Test-LtcHttpProxy {
    param(
        [Parameter(Mandatory = $true)][string]$ProxyHost,
        [Parameter(Mandatory = $true)][int]$Port,
        [Parameter(Mandatory = $true)]$Probe
    )
    $r = New-LtcProbeResult -Type 'HTTP' -EndpointHost $ProxyHost -Port $Port
    $client = $null
    try {
        $client = Open-LtcTcpClient -TargetHost $ProxyHost -Port $Port -TimeoutMs ([int]$Probe.timeoutMs)
        $r.Connected = $true
        $stream = $client.GetStream()
        $req = "GET http://$($Probe.targetHost):$($Probe.targetPort)$($Probe.targetPath) HTTP/1.1`r`n" +
               "Host: $($Probe.targetHost)`r`n" +
               "User-Agent: LTC/$(Get-LtcVersion)`r`n" +
               "Connection: close`r`n`r`n"
        $bytes = [System.Text.Encoding]::ASCII.GetBytes($req)
        $stream.Write($bytes, 0, $bytes.Length)
        $stream.Flush()
        $line = Read-LtcLine -Stream $stream
        return (Set-LtcStatusLineResult -Result $r -StatusLine $line)
    } catch {
        return (Set-LtcTransportFailure -Result $r -Exception $_.Exception)
    } finally {
        if ($client) { $client.Close() }
    }
}

$script:LtcSocksReplyNames = @{
    1 = 'SOCKS_GENERAL_FAILURE'; 2 = 'SOCKS_NOT_ALLOWED'; 3 = 'SOCKS_NETWORK_UNREACHABLE'
    4 = 'SOCKS_HOST_UNREACHABLE'; 5 = 'SOCKS_CONNECTION_REFUSED'; 6 = 'SOCKS_TTL_EXPIRED'
    7 = 'SOCKS_COMMAND_NOT_SUPPORTED'; 8 = 'SOCKS_ADDRESS_NOT_SUPPORTED'
}

# Lee la direccion BND.ADDR/BND.PORT de la respuesta CONNECT para dejar el flujo limpio.
function Read-LtcSocksBoundAddress {
    param($Stream, [int]$Atyp)
    switch ($Atyp) {
        1 { $null = Read-LtcExact -Stream $Stream -Count 6 }
        4 { $null = Read-LtcExact -Stream $Stream -Count 18 }
        3 {
            $len = (Read-LtcExact -Stream $Stream -Count 1)[0]
            $null = Read-LtcExact -Stream $Stream -Count ($len + 2)
        }
        default { throw "ATYP desconocido en respuesta SOCKS: $Atyp" }
    }
}

# Prueba un proxy SOCKS5 sin autenticacion: saludo, CONNECT por nombre de dominio y peticion HTTP.
function Test-LtcSocks5Proxy {
    param(
        [Parameter(Mandatory = $true)][string]$ProxyHost,
        [Parameter(Mandatory = $true)][int]$Port,
        [Parameter(Mandatory = $true)]$Probe
    )
    $r = New-LtcProbeResult -Type 'SOCKS5' -EndpointHost $ProxyHost -Port $Port
    $client = $null
    try {
        $client = Open-LtcTcpClient -TargetHost $ProxyHost -Port $Port -TimeoutMs ([int]$Probe.timeoutMs)
        $r.Connected = $true
        $stream = $client.GetStream()
        $stream.Write([byte[]](5, 1, 0), 0, 3)
        $greet = Read-LtcExact -Stream $stream -Count 2
        if ($greet[0] -ne 5) { $r.Classification = 'SOCKS_NO_VALID_REPLY'; $r.Message = 'Respuesta de saludo no SOCKS5.'; return $r }
        if ($greet[1] -eq 0xFF) { $r.Classification = 'SOCKS_NO_ACCEPTABLE_METHOD'; $r.Message = 'El proxy no acepta el metodo sin autenticacion.'; return $r }
        if ($greet[1] -eq 2) { $r.Classification = 'SOCKS_AUTH_REQUIRED'; $r.Message = 'El proxy SOCKS5 exige usuario y contrasena (LTC no envia credenciales).'; return $r }
        if ($greet[1] -ne 0) { $r.Classification = 'SOCKS_NO_VALID_REPLY'; $r.Message = 'Metodo de autenticacion desconocido.'; return $r }

        $hostBytes = [System.Text.Encoding]::ASCII.GetBytes([string]$Probe.targetHost)
        $portNum = [int]$Probe.targetPort
        $hiByte = ($portNum -shr 8) -band 0xFF
        $loByte = $portNum -band 0xFF
        $portBytes = [byte[]]@($hiByte, $loByte)
        $connect = New-Object System.Collections.Generic.List[byte]
        foreach ($b in @(5, 1, 0, 3, $hostBytes.Length)) { $connect.Add([byte]$b) }
        $connect.AddRange($hostBytes)
        $connect.AddRange($portBytes)
        $cbytes = $connect.ToArray()
        $stream.Write($cbytes, 0, $cbytes.Length)
        $rep = Read-LtcExact -Stream $stream -Count 4
        if ($rep[0] -ne 5) { $r.Classification = 'SOCKS_NO_VALID_REPLY'; $r.Message = 'Respuesta CONNECT no SOCKS5.'; return $r }
        if ($rep[1] -ne 0) {
            $name = $script:LtcSocksReplyNames[[int]$rep[1]]
            if (-not $name) { $name = 'SOCKS_CONNECT_FAILED' }
            $r.Classification = $name
            $r.Message = "CONNECT rechazado por el proxy SOCKS5 (codigo $($rep[1]))."
            return $r
        }
        Read-LtcSocksBoundAddress -Stream $stream -Atyp $rep[3]

        $req = "GET $($Probe.targetPath) HTTP/1.1`r`nHost: $($Probe.targetHost)`r`nUser-Agent: LTC/$(Get-LtcVersion)`r`nConnection: close`r`n`r`n"
        $hb = [System.Text.Encoding]::ASCII.GetBytes($req)
        $stream.Write($hb, 0, $hb.Length)
        $stream.Flush()
        $line = Read-LtcLine -Stream $stream
        return (Set-LtcStatusLineResult -Result $r -StatusLine $line)
    } catch {
        return (Set-LtcTransportFailure -Result $r -Exception $_.Exception)
    } finally {
        if ($client) { $client.Close() }
    }
}

# Valida y normaliza una direccion "host:puerto" (acepta prefijos http:// socks5:// socks5h://).
function ConvertTo-LtcEndpoint {
    param([Parameter(Mandatory = $true)][string]$Text)
    $t = $Text.Trim()
    $t = $t -replace '^[a-zA-Z0-9]+://', ''
    $t = $t.TrimEnd('/')
    if ($t -notmatch '^(\[[0-9a-fA-F:]+\]|[A-Za-z0-9\.\-]+):(\d{1,5})$') { return $null }
    $h = $matches[1].Trim('[', ']')
    $port = [int]$matches[2]
    if ($port -lt 1 -or $port -gt 65535) { return $null }
    return [pscustomobject]@{ Host = $h; Port = $port }
}

# ---- src/Network/ProxyDetector.psm1 ----
# Deteccion de Psiphon: instalacion, procesos, puertos en escucha y candidatos de proxy.
# Cada candidato se valida con una prueba real. Los puertos de config/settings.json son solo pistas.

function Find-LtcPsiphonInstall {
    param([Parameter(Mandatory = $true)]$Settings)
    $evidence = @()
    foreach ($c in @($Settings.psiphon.installCandidates)) {
        $path = [Environment]::ExpandEnvironmentVariables([string]$c)
        if ($path -and (Test-Path -LiteralPath $path -PathType Leaf)) { $evidence += ('Archivo: ' + $path) }
    }
    $roots = @(
        'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall',
        'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall',
        'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall'
    )
    foreach ($root in $roots) {
        try {
            if (-not (Test-Path -LiteralPath $root)) { continue }
            foreach ($k in @(Get-ChildItem -LiteralPath $root -ErrorAction Stop)) {
                $dn = (Get-ItemProperty -LiteralPath $k.PSPath -ErrorAction SilentlyContinue).DisplayName
                if ($dn -and $dn -match 'psiphon') { $evidence += ('Registro: ' + $dn) }
            }
        } catch {
            Write-LtcLog -Level DEBUG -Message ('Lectura de desinstalacion omitida: ' + $_.Exception.Message)
        }
    }
    return [pscustomobject]@{ Installed = ($evidence.Count -gt 0); Evidence = @($evidence) }
}

function Find-LtcPsiphonProcesses {
    param([Parameter(Mandatory = $true)]$Settings)
    $names = @($Settings.psiphon.processNames)
    $out = @()
    try {
        foreach ($p in @(Get-Process -ErrorAction Stop)) {
            if ($names -contains $p.ProcessName) {
                $path = $null
                try { $path = $p.Path } catch { $path = $null }
                $out += [pscustomobject]@{ Id = $p.Id; Name = $p.ProcessName; Path = $path }
            }
        }
    } catch {
        Write-LtcLog -Level WARNING -Message ('No se pudieron listar procesos: ' + $_.Exception.Message)
    }
    return @($out)
}

# Convierte la salida de "netstat -ano -p TCP" en endpoints en escucha de los PID indicados.
function ConvertFrom-LtcNetstat {
    param([string[]]$Lines, [int[]]$ProcessIds)
    $res = @()
    foreach ($l in $Lines) {
        if ($l -notmatch 'LISTENING') { continue }
        $parts = @($l.Trim() -split '\s+')
        if ($parts.Count -lt 5) { continue }
        $pid2 = 0
        if (-not [int]::TryParse($parts[4], [ref]$pid2)) { continue }
        if ($ProcessIds -notcontains $pid2) { continue }
        $local = $parts[1]
        $idx = $local.LastIndexOf(':')
        if ($idx -lt 0) { continue }
        $port = 0
        if (-not [int]::TryParse($local.Substring($idx + 1), [ref]$port)) { continue }
        $addr = $local.Substring(0, $idx).Trim('[', ']')
        $res += [pscustomobject]@{ Address = $addr; Port = $port; Pid = $pid2 }
    }
    return @($res)
}

function Get-LtcListeningEndpoints {
    param([int[]]$ProcessIds)
    if (-not $ProcessIds -or $ProcessIds.Count -eq 0) { return @() }
    $cmd = Get-Command -Name Get-NetTCPConnection -ErrorAction SilentlyContinue
    if ($cmd) {
        try {
            $conns = @(Get-NetTCPConnection -State Listen -ErrorAction Stop)
            return @($conns | Where-Object { $ProcessIds -contains $_.OwningProcess } | ForEach-Object {
                [pscustomobject]@{ Address = [string]$_.LocalAddress; Port = [int]$_.LocalPort; Pid = [int]$_.OwningProcess }
            })
        } catch {
            Write-LtcLog -Level WARNING -Message ('Get-NetTCPConnection fallo, uso netstat: ' + $_.Exception.Message)
        }
    }
    try {
        $lines = @(& netstat.exe -ano -p TCP 2>$null)
        return (ConvertFrom-LtcNetstat -Lines $lines -ProcessIds $ProcessIds)
    } catch {
        return @()
    }
}

# Solo se sondean destinos de bucle local: nunca interfaces de red externas.
function Get-LtcLoopbackHost {
    param([string]$Address)
    switch ($Address) {
        '127.0.0.1' { return '127.0.0.1' }
        'localhost' { return '127.0.0.1' }
        '0.0.0.0'   { return '127.0.0.1' }
        '::'        { return '127.0.0.1' }
        '::1'       { return '127.0.0.1' }
        '*'         { return '127.0.0.1' }
        default     { return $null }
    }
}

# Reune candidatos. Orden de prioridad: manual > Windows/WinHTTP > puertos de Psiphon > pistas de configuracion.
function Get-LtcProxyCandidates {
    param([Parameter(Mandatory = $true)]$Settings, $Listening = @(), $WindowsProxy = $null)
    $list = New-Object System.Collections.ArrayList
    $seen = @{}
    $add = {
        param($EpHost, $Port, $Type, $Source)
        $key = '{0}:{1}' -f $EpHost, $Port
        if ($seen.ContainsKey($key)) { return }
        $seen[$key] = $true
        [void]$list.Add([pscustomobject]@{ Host = $EpHost; Port = [int]$Port; Type = $Type; Source = $Source })
    }
    $manual = $Settings.psiphon.manualProxy
    if ($manual -and $manual.http) {
        $ep = ConvertTo-LtcEndpoint -Text ([string]$manual.http)
        if ($ep) { & $add $ep.Host $ep.Port 'HTTP' 'manual' }
    }
    if ($manual -and $manual.socks) {
        $ep = ConvertTo-LtcEndpoint -Text ([string]$manual.socks)
        if ($ep) { & $add $ep.Host $ep.Port 'SOCKS5' 'manual' }
    }
    if ($WindowsProxy -and $WindowsProxy.Available -and $WindowsProxy.Enabled) {
        foreach ($e in @($WindowsProxy.Endpoints)) { & $add $e.Host $e.Port $e.Type 'windows-proxy' }
    }
    foreach ($l in @($Listening)) {
        $h = Get-LtcLoopbackHost -Address ([string]$l.Address)
        if ($h) { & $add $h $l.Port 'AUTO' 'listening-port' }
    }
    foreach ($name in @('http', 'socks')) {
        $port = $Settings.psiphon.hintPorts.$name
        if ($port) {
            $t = 'HTTP'
            if ($name -eq 'socks') { $t = 'SOCKS5' }
            & $add '127.0.0.1' $port $t 'hint'
        }
    }
    return @($list.ToArray())
}

# Ejecuta la prueba adecuada. Tipo AUTO: prueba HTTP y, si no hay respuesta HTTP valida, prueba SOCKS5.
function Invoke-LtcProxyProbe {
    param([Parameter(Mandatory = $true)]$Candidate, [Parameter(Mandatory = $true)]$Settings)
    $probe = @{
        targetHost = $Settings.proxyTest.targetHost
        targetPort = $Settings.proxyTest.targetPort
        targetPath = $Settings.proxyTest.targetPath
        timeoutMs  = $Settings.proxyTest.timeoutMs
    }
    $probe = [pscustomobject]$probe
    if ($Candidate.Type -eq 'HTTP') { return (Test-LtcHttpProxy -ProxyHost $Candidate.Host -Port $Candidate.Port -Probe $probe) }
    if ($Candidate.Type -eq 'SOCKS5') { return (Test-LtcSocks5Proxy -ProxyHost $Candidate.Host -Port $Candidate.Port -Probe $probe) }
    $http = Test-LtcHttpProxy -ProxyHost $Candidate.Host -Port $Candidate.Port -Probe $probe
    if ($http.Verified -or $http.Classification -notin @('CONNECT_REFUSED', 'CONNECT_TIMEOUT', 'NO_HTTP_RESPONSE', 'NO_RESPONSE')) {
        return $http
    }
    if (-not $http.Connected) { return $http }
    $socks = Test-LtcSocks5Proxy -ProxyHost $Candidate.Host -Port $Candidate.Port -Probe $probe
    # Solo se devuelve SOCKS5 si el proxy habla SOCKS5 (aunque sea para rechazar). Si no, prevalece la prueba HTTP.
    if ($socks.Verified -or ($socks.Classification -like 'SOCKS_*' -and $socks.Classification -ne 'SOCKS_NO_VALID_REPLY')) { return $socks }
    return $http
}

# Traduce las pruebas a un estado. Nunca afirma "desconectado" sin evidencia.
function Resolve-LtcPsiphonState {
    param([bool]$Installed, [bool]$Running, $Results = @())
    $res = @($Results)
    if (@($res | Where-Object { $_.Verified }).Count -gt 0) { return 'TUNEL_VERIFICADO' }
    if (@($res | Where-Object { $_.Classification -eq 'PROXY_AUTH_REQUIRED' }).Count -gt 0) { return 'PROXY_REQUIERE_AUTENTICACION' }
    if (@($res | Where-Object { $_.Classification -eq 'HTTP_401_SERVER_AUTH' }).Count -gt 0) { return 'SERVIDOR_RECHAZO_401' }
    if (@($res | Where-Object { $_.Classification -eq 'HTTP_403_REJECTED' }).Count -gt 0) { return 'SOLICITUD_RECHAZADA_403' }
    if (@($res | Where-Object { $_.Connected }).Count -gt 0) { return 'PROXY_ACCESIBLE_SIN_SALIDA' }
    if ($Running) { return 'TUNEL_NO_CONFIRMADO' }
    if ($Installed) { return 'INSTALADO_NO_EJECUTANDOSE' }
    return 'NO_DETECTADO'
}

function Get-LtcPsiphonReport {
    param([Parameter(Mandatory = $true)]$Settings)
    $install = Find-LtcPsiphonInstall -Settings $Settings
    $procs = @(Find-LtcPsiphonProcesses -Settings $Settings)
    $pids = @($procs | ForEach-Object { [int]$_.Id })
    $listening = @(Get-LtcListeningEndpoints -ProcessIds $pids)
    $winProxy = Get-LtcWindowsProxy
    $candidates = @(Get-LtcProxyCandidates -Settings $Settings -Listening $listening -WindowsProxy $winProxy)
    $results = @()
    foreach ($c in $candidates) {
        $results += (Invoke-LtcProxyProbe -Candidate $c -Settings $Settings)
    }
    $running = ($procs.Count -gt 0)
    $state = Resolve-LtcPsiphonState -Installed ($install.Installed -or $running) -Running $running -Results $results
    $verified = @($results | Where-Object { $_.Verified }) | Select-Object -First 1
    return [pscustomobject]@{
        State           = $state
        Installed       = [bool]($install.Installed -or $running)
        InstallEvidence = $install.Evidence
        Running         = $running
        Processes       = $procs
        ListeningPorts  = $listening
        Candidates      = $candidates
        Results         = $results
        Verified        = $verified
    }
}

# ---- src/Network/ProxyManager.psm1 ----
# Estado del proxy de Windows, WinHTTP y variables de entorno.
# Esta version solo LEE configuracion. Los cambios requieren autorizacion explicita (ver Commands/Proxy.psm1).

function ConvertFrom-LtcProxyString {
    param([string]$Text)
    $out = @()
    if ([string]::IsNullOrWhiteSpace($Text)) { return $out }
    foreach ($part in @($Text -split ';')) {
        $p = $part.Trim()
        if (-not $p) { continue }
        $scheme = 'http'
        $value = $p
        if ($p -match '^([a-zA-Z0-9]+)=(.+)$') { $scheme = $matches[1].ToLowerInvariant(); $value = $matches[2] }
        $type = $null
        if ($scheme -eq 'http' -or $scheme -eq 'https') { $type = 'HTTP' }
        elseif ($scheme -eq 'socks' -or $scheme -eq 'socks5') { $type = 'SOCKS5' }
        if (-not $type) { continue }
        $ep = ConvertTo-LtcEndpoint -Text $value
        if ($ep) { $out += [pscustomobject]@{ Type = $type; Host = $ep.Host; Port = $ep.Port; Raw = $value } }
    }
    return @($out)
}

function Get-LtcWindowsProxy {
    $key = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
    try {
        $p = Get-ItemProperty -LiteralPath $key -ErrorAction Stop
    } catch {
        return [pscustomobject]@{ Available = $false; Enabled = $false; Server = ''; Override = ''; AutoConfigUrl = ''; Endpoints = @(); Error = $_.Exception.Message }
    }
    $enabled = ([int]$p.ProxyEnable -eq 1)
    $server = [string]$p.ProxyServer
    $eps = @()
    if ($enabled) { $eps = @(ConvertFrom-LtcProxyString -Text $server) }
    return [pscustomobject]@{
        Available     = $true
        Enabled       = $enabled
        Server        = $server
        Override      = [string]$p.ProxyOverride
        AutoConfigUrl = [string]$p.AutoConfigURL
        Endpoints     = $eps
        Error         = $null
    }
}

# Lee WinHTTP con netsh. Patrones en ingles y espanol (la salida depende del idioma de Windows).
function Get-LtcWinHttpProxy {
    try {
        $out = [string]::Join("`n", @(& netsh.exe winhttp show proxy 2>$null))
    } catch {
        return [pscustomobject]@{ Available = $false; Direct = $false; Server = ''; Endpoints = @() }
    }
    if ($out -match '(?i)Direct access|Acceso directo') {
        return [pscustomobject]@{ Available = $true; Direct = $true; Server = ''; Endpoints = @() }
    }
    $server = ''
    if ($out -match '(?im)(?:Proxy Server\(s\)|Servidor\(es\) proxy)\s*:\s*(.+)$') { $server = $matches[1].Trim() }
    return [pscustomobject]@{ Available = $true; Direct = ($server -eq ''); Server = $server; Endpoints = @(ConvertFrom-LtcProxyString -Text $server) }
}

# Variables de entorno para un proceso hijo. El trafico de bucle local nunca pasa por el proxy.
function Get-LtcProxyEnvironment {
    param(
        $HttpEndpoint = $null,
        $SocksEndpoint = $null,
        [string[]]$Bypass = @('localhost', '127.0.0.1', '::1'),
        [switch]$PreferSocks
    )
    $envs = @{}
    if ($HttpEndpoint) {
        $u = 'http://{0}:{1}' -f $HttpEndpoint.Host, $HttpEndpoint.Port
        foreach ($k in @('HTTP_PROXY', 'HTTPS_PROXY', 'http_proxy', 'https_proxy')) { $envs[$k] = $u }
    }
    if ($SocksEndpoint -and $PreferSocks) {
        # socks5h: la resolucion DNS tambien pasa por el proxy.
        $s = 'socks5h://{0}:{1}' -f $SocksEndpoint.Host, $SocksEndpoint.Port
        foreach ($k in @('ALL_PROXY', 'all_proxy')) { $envs[$k] = $s }
    }
    $noProxy = ($Bypass -join ',')
    $envs['NO_PROXY'] = $noProxy
    $envs['no_proxy'] = $noProxy
    return $envs
}

# Describe los cambios que haria "proxy enable". No modifica nada.
function Get-LtcProxyPlan {
    param($Verified)
    $win = Get-LtcWindowsProxy
    $lines = @()
    $lines += 'Copia de seguridad previa: HKCU\...\Internet Settings (ProxyEnable, ProxyServer, ProxyOverride, AutoConfigURL).'
    if ($win.Available) {
        $lines += ('Estado actual: ProxyEnable={0}, ProxyServer="{1}"' -f [int]$win.Enabled, $win.Server)
    } else {
        $lines += 'No se puede leer el proxy de Windows en este sistema.'
    }
    if (-not $Verified) {
        $lines += 'Bloqueado: no hay un proxy de Psiphon validado con salida comprobada.'
        return $lines
    }
    $lines += ('Cambio propuesto: ProxyEnable=1, ProxyServer="{0}:{1}"' -f $Verified.Host, $Verified.Port)
    $lines += 'No se modifica WinHTTP, firewall, politicas ni claves de Claude/FreeLLMAPI/Arena/WSL.'
    $lines += 'Accion real no disponible en v0.2.0: requiere autorizacion explicita del usuario.'
    return $lines
}

# ---- src/Applications/ProcessScanner.psm1 ----
# Inventario de procesos en ejecucion (nombre, PID y ruta cuando Windows la permite).

function Get-LtcProcessList {
    $list = @()
    try {
        foreach ($p in @(Get-Process -ErrorAction Stop)) {
            $path = $null
            try { $path = $p.Path } catch { $path = $null }
            $list += [pscustomobject]@{ Id = $p.Id; Name = $p.ProcessName; Path = $path }
        }
    } catch {
        Write-LtcLog -Level WARNING -Message ('Inventario de procesos incompleto: ' + $_.Exception.Message)
    }
    return @($list)
}

# ---- src/Applications/ApplicationDetector.psm1 ----
# Detecta aplicaciones definidas en config/applications.json (y applications.local.json).
# La clasificacion de mecanismo es una hipotesis hasta que se pruebe: mechanismVerified = false.

function Get-LtcAppDefinitions {
    return @(Get-LtcMergedApps)
}

function Find-LtcAppDefinition {
    param([Parameter(Mandatory = $true)][string]$Id)
    return (Get-LtcAppDefinitions | Where-Object { $_.id -eq $Id } | Select-Object -First 1)
}

# Devuelve procesos que corresponden a una definicion (por nombre o por patron de ruta).
function Find-LtcAppProcesses {
    param($Definition, $Processes)
    $names = @($Definition.processNames | ForEach-Object { [string]$_ })
    $patterns = @($Definition.pathPatterns | ForEach-Object { [string]$_ })
    $hits = @()
    foreach ($p in @($Processes)) {
        $byName = ($names -contains $p.Name)
        $byPath = $false
        if ($p.Path) {
            foreach ($pat in $patterns) {
                if ($p.Path -like $pat) { $byPath = $true; break }
            }
        }
        if ($byName -or $byPath) { $hits += $p }
    }
    return @($hits)
}

# Busca un ejecutable: primero rutas conocidas (con variables de entorno), luego comandos en el PATH.
function Resolve-LtcAppExecutable {
    param($Definition)
    foreach ($p in @($Definition.paths)) {
        $full = [Environment]::ExpandEnvironmentVariables([string]$p)
        if ($full -and (Test-Path -LiteralPath $full -PathType Leaf)) { return $full }
    }
    foreach ($c in @($Definition.commands)) {
        $cmd = Get-Command -Name ([string]$c) -CommandType Application, ExternalScript -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($cmd -and $cmd.Source) { return $cmd.Source }
    }
    return $null
}

function Get-LtcAppStatus {
    param($Definitions = $null, $Processes = $null)
    if ($null -eq $Definitions) { $Definitions = Get-LtcAppDefinitions }
    if ($null -eq $Processes) { $Processes = Get-LtcProcessList }
    $out = @()
    foreach ($d in @($Definitions)) {
        $procs = @(Find-LtcAppProcesses -Definition $d -Processes $Processes)
        $exe = Resolve-LtcAppExecutable -Definition $d
        $out += [pscustomobject]@{
            Id                = $d.id
            Name              = $d.name
            Category          = $d.category
            Mechanism         = $d.mechanism
            MechanismVerified = [bool]$d.mechanismVerified
            Running           = ($procs.Count -gt 0)
            Pids              = @($procs | ForEach-Object { $_.Id })
            Executable        = $exe
            Notes             = $d.notes
        }
    }
    return @($out)
}

# ---- src/Applications/ApplicationLauncher.psm1 ----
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

# ---- src/WSL/WslDetector.psm1 ----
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

# ---- src/AI/ProviderManager.psm1 ----
# Proveedores de IA: prueba de alcance y autenticacion de la URL base configurada.
# No inventa endpoints de modelos. Las claves se leen de DPAPI solo en memoria y nunca se muestran.

function Get-LtcProviders {
    return @((Get-LtcConfig -Name 'providers.json').providers)
}

function Find-LtcProvider {
    param([Parameter(Mandatory = $true)][string]$Id)
    return (Get-LtcProviders | Where-Object { $_.id -eq $Id } | Select-Object -First 1)
}

function ConvertTo-LtcWebExceptionCode {
    param($Status)
    switch ([string]$Status) {
        'Timeout'                       { return 'TIMEOUT' }
        'ConnectFailure'                { return 'CONNECT_FAILED' }
        'NameResolutionFailure'         { return 'DNS_FAILED' }
        'ProxyNameResolutionFailure'    { return 'PROXY_UNREACHABLE' }
        'SecureChannelFailure'          { return 'TLS_FAILED' }
        'TrustFailure'                  { return 'TLS_FAILED' }
        default                         { return 'NETWORK_ERROR' }
    }
}

# Construye la cabecera de autenticacion en memoria. Devuelve $null si falta el secreto.
function Get-LtcProviderAuthHeader {
    param($Provider)
    $scheme = [string]$Provider.authScheme
    if ($scheme -eq 'none') { return @{} }
    if (-not (Test-LtcSecret -Name ([string]$Provider.secretName))) { return $null }
    $plain = Get-LtcSecretPlain -Name ([string]$Provider.secretName)
    if ($scheme -eq 'bearer') { return @{ 'Authorization' = ('Bearer ' + $plain) } }
    if ($scheme -eq 'x-api-key') { return @{ 'x-api-key' = $plain } }
    return $null
}

# Prueba la URL base. route: 'direct' (sin proxy del sistema) o 'psiphon' (solo con proxy HTTP validado).
function Test-LtcProvider {
    param([Parameter(Mandatory = $true)]$Provider, $VerifiedHttpProxy = $null, [int]$TimeoutMs = 8000)
    $result = [pscustomobject]@{
        Id = [string]$Provider.id; Name = [string]$Provider.name; Route = [string]$Provider.route
        BaseUrl = [string]$Provider.baseUrl; StatusCode = $null; Classification = ''; Message = ''; CheckedAt = (Get-Date).ToString('o')
    }
    if ([string]::IsNullOrEmpty($Provider.baseUrl)) { $result.Classification = 'NO_BASE_URL'; $result.Message = 'Sin URL base configurada.'; return $result }
    if ($Provider.route -eq 'psiphon' -and -not $VerifiedHttpProxy) {
        $result.Classification = 'PROXY_NOT_VERIFIED'
        $result.Message = 'La ruta exige proxy de Psiphon validado. No se usa conexion directa como alternativa.'
        return $result
    }
    $auth = Get-LtcProviderAuthHeader -Provider $Provider
    if ($null -eq $auth) {
        $result.Classification = 'SECRET_MISSING'
        $result.Message = "Falta el secreto '$($Provider.secretName)' (ltc secret set). No se envio ninguna peticion."
        return $result
    }
    try {
        $req = [System.Net.HttpWebRequest]::Create([string]$Provider.baseUrl)
        $req.Method = 'GET'
        $req.Timeout = $TimeoutMs
        $req.ReadWriteTimeout = $TimeoutMs
        $req.AllowAutoRedirect = $false
        $req.UserAgent = 'LTC/' + (Get-LtcVersion)
        if ($Provider.route -eq 'psiphon') {
            $req.Proxy = New-Object System.Net.WebProxy(('http://{0}:{1}' -f $VerifiedHttpProxy.Host, $VerifiedHttpProxy.Port))
        } else {
            $req.Proxy = $null
        }
        foreach ($k in $auth.Keys) { $req.Headers.Add($k, [string]$auth[$k]) }
        $code = $null
        try {
            $resp = [System.Net.HttpWebResponse]$req.GetResponse()
            $code = [int]$resp.StatusCode
            $resp.Close()
        } catch [System.Net.WebException] {
            if ($_.Exception.Response) {
                $code = [int]([System.Net.HttpWebResponse]$_.Exception.Response).StatusCode
                $_.Exception.Response.Close()
            } else {
                $result.Classification = ConvertTo-LtcWebExceptionCode -Status $_.Exception.Status
                $result.Message = 'Fallo de red: ' + $_.Exception.Status
                return $result
            }
        }
        $meaning = Get-LtcHttpStatusMeaning -Status $code
        $result.StatusCode = $code
        $result.Classification = $meaning.Code
        $result.Message = $meaning.Message + ' (Solo alcance de la URL base; no valida modelos.)'
        return $result
    } catch {
        $result.Classification = 'NETWORK_ERROR'
        $result.Message = 'Error: ' + (Hide-LtcSecrets -Text $_.Exception.Message)
        return $result
    }
}

function Save-LtcProviderStatus {
    param($Results)
    $path = Get-LtcPath 'data/provider-status.json'
    $json = ConvertTo-Json -InputObject @($Results) -Depth 5
    [System.IO.File]::WriteAllText($path, $json, (New-Object System.Text.UTF8Encoding($false)))
}

# ---- src/Security/SecretManager.psm1 ----
# Secretos protegidos con DPAPI (ConvertFrom-SecureString sin clave = cifrado del usuario actual de Windows).
# Los valores nunca se escriben en texto plano, en logs ni en configuracion. Solo los nombres se listan.

function Test-LtcSecretName {
    param([string]$Name)
    return ($Name -match '^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$')
}

function Get-LtcSecretFile {
    param([Parameter(Mandatory = $true)][string]$Name)
    if (-not (Test-LtcSecretName -Name $Name)) { throw "Nombre de secreto no valido: '$Name'" }
    return (Get-LtcPath ('data/secrets/' + $Name + '.dat'))
}

function Test-LtcSecret {
    param([Parameter(Mandatory = $true)][string]$Name)
    if (-not (Test-LtcSecretName -Name $Name)) { return $false }
    return (Test-Path -LiteralPath (Get-LtcSecretFile -Name $Name) -PathType Leaf)
}

function Set-LtcSecret {
    param([Parameter(Mandatory = $true)][string]$Name, [switch]$FromStdin)
    $file = Get-LtcSecretFile -Name $Name
    if ($FromStdin) {
        # Agentes: una linea por stdin, sin prompt ni eco. El valor no se registra en logs.
        $line = [Console]::In.ReadLine()
        if ($null -eq $line) { throw 'No se recibio ningun valor por stdin.' }
        $secure = ConvertTo-SecureString -String $line.TrimEnd("`r", "`n") -AsPlainText -Force
    } else {
        $secure = Read-Host -Prompt ("Valor para '" + $Name + "' (no se mostrara)") -AsSecureString
    }
    if ($secure.Length -eq 0) { throw 'El valor esta vacio; no se guarda nada.' }
    $encrypted = ConvertFrom-SecureString -SecureString $secure
    [System.IO.File]::WriteAllText($file, $encrypted, (New-Object System.Text.UTF8Encoding($false)))
    return $file
}

# Devuelve el texto en claro solo para cabeceras de peticion en memoria. Nunca llamar desde codigo de salida.
function Get-LtcSecretPlain {
    param([Parameter(Mandatory = $true)][string]$Name)
    $file = Get-LtcSecretFile -Name $Name
    $enc = [System.IO.File]::ReadAllText($file).Trim()
    $secure = ConvertTo-SecureString -String $enc
    $bstr = [IntPtr]::Zero
    try {
        $bstr = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
        return [System.Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr)
    } finally {
        if ($bstr -ne [IntPtr]::Zero) { [System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
    }
}

function Get-LtcSecretNames {
    $dir = Get-LtcPath 'data/secrets'
    if (-not (Test-Path -LiteralPath $dir)) { return @() }
    return @(Get-ChildItem -LiteralPath $dir -Filter '*.dat' -File | ForEach-Object { $_.BaseName })
}

function Remove-LtcSecret {
    param([Parameter(Mandatory = $true)][string]$Name)
    $file = Get-LtcSecretFile -Name $Name
    if (-not (Test-Path -LiteralPath $file)) { return $false }
    Remove-Item -LiteralPath $file -Force
    return $true
}

# ---- src/Security/BackupManager.psm1 ----
# Copias de seguridad de la configuracion de LTC (solo dentro de LTC_HOME) y restauracion con copia previa.
# Nunca toca ficheros de otras aplicaciones (Claude, FreeLLMAPI, Arena, WSL, Windows).

$script:LtcBackupFiles = @('config/settings.json', 'config/applications.json', 'config/providers.json', 'config/mcp.json', 'config/applications.local.json')

function Get-LtcFileSha256 {
    param([Parameter(Mandatory = $true)][string]$Path)
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash
}

function New-LtcBackup {
    param([string]$Label = 'manual')
    if ($Label -notmatch '^[A-Za-z0-9_-]{1,32}$') { throw "Etiqueta no valida: '$Label' (use letras, numeros, - o _)." }
    $id = (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + $Label
    $dir = Get-LtcPath ('backups/' + $id)
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    $entries = @()
    foreach ($rel in $script:LtcBackupFiles) {
        $src = Get-LtcPath $rel
        $entry = [pscustomobject]@{ Path = $rel; Existed = $false; Sha256 = $null }
        if (Test-Path -LiteralPath $src -PathType Leaf) {
            $dst = Join-Path $dir $rel
            New-Item -ItemType Directory -Path (Split-Path -Parent $dst) -Force | Out-Null
            Copy-Item -LiteralPath $src -Destination $dst -Force
            $entry.Existed = $true
            $entry.Sha256 = Get-LtcFileSha256 -Path $src
        }
        $entries += $entry
    }
    $manifest = [pscustomobject]@{ Id = $id; Created = (Get-Date).ToString('o'); Label = $Label; Tool = 'LTC ' + (Get-LtcVersion); Entries = $entries }
    $json = ConvertTo-Json -InputObject $manifest -Depth 5
    [System.IO.File]::WriteAllText((Join-Path $dir 'manifest.json'), $json, (New-Object System.Text.UTF8Encoding($false)))
    Write-LtcLog -Level INFO -Message ("Copia de seguridad creada: $id")
    return $id
}

function Get-LtcBackupList {
    $root = Get-LtcPath 'backups'
    if (-not (Test-Path -LiteralPath $root)) { return @() }
    $out = @()
    foreach ($d in @(Get-ChildItem -LiteralPath $root -Directory | Sort-Object Name)) {
        $m = Join-Path $d.FullName 'manifest.json'
        if (Test-Path -LiteralPath $m -PathType Leaf) {
            $out += (Read-LtcJsonFile -Path $m)
        }
    }
    return @($out)
}

# Restaura ficheros desde una copia. Crea primero una copia del estado actual. Dry-run no escribe nada.
function Restore-LtcBackup {
    param([Parameter(Mandatory = $true)][string]$Id, [switch]$DryRun)
    if ($Id -notmatch '^[A-Za-z0-9_-]+$') { throw "Identificador no valido: '$Id'" }
    $dir = Get-LtcPath ('backups/' + $Id)
    $manifestPath = Join-Path $dir 'manifest.json'
    if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) { throw "No existe la copia '$Id'." }
    $manifest = Read-LtcJsonFile -Path $manifestPath
    $plan = @()
    foreach ($e in @($manifest.Entries)) {
        $target = Get-LtcPath $e.Path
        $source = Join-Path $dir $e.Path
        $action = 'SIN CAMBIO'
        if ($e.Existed) {
            if (Test-Path -LiteralPath $source -PathType Leaf) { $action = 'RESTAURAR' } else { $action = 'FALTA EN COPIA' }
        } else {
            $action = 'NO EXISTIA (no se elimina automaticamente)'
        }
        $plan += [pscustomobject]@{ Path = $e.Path; Action = $action; Target = $target; Source = $source }
    }
    if ($DryRun) { return $plan }
    New-LtcBackup -Label 'pre-restore' | Out-Null
    foreach ($p in @($plan)) {
        if ($p.Action -eq 'RESTAURAR') {
            Copy-Item -LiteralPath $p.Source -Destination $p.Target -Force
            Write-LtcLog -Level INFO -Message ("Restaurado: " + $p.Path + " desde $Id")
        }
    }
    return $plan
}

# ---- src/Security/SecurityAudit.psm1 ----
# Auditoria: busca secretos en texto plano en un directorio y comprueba la configuracion basica de seguridad.
# Nunca muestra el valor encontrado: solo ruta, numero de linea y tipo de patron.

$script:LtcSecretPatterns = @(
    @{ Name = 'GitHub token';     Regex = '\b(?:gh[pousr]_|github_pat_)[A-Za-z0-9_]{20,}' },
    @{ Name = 'Cloudflare token'; Regex = '\bcfat_[A-Za-z0-9_]{20,}' },
    @{ Name = 'API key sk-';      Regex = '\bsk-[A-Za-z0-9_\-]{20,}' },
    @{ Name = 'Bearer literal';   Regex = '(?i)bearer\s+[A-Za-z0-9\-\._~\+/]{20,}' },
    @{ Name = 'Asignacion secreta'; Regex = '(?i)(?:api[_-]?key|password|passwd|secret)\s*[:=]\s*["'']?[^\s"''<>]{12,}' }
)

function Find-LtcPlaintextSecrets {
    param([Parameter(Mandatory = $true)][string]$Root, [string[]]$ExcludeDirs = @('data/secrets', '.git', 'node_modules'))
    $findings = @()
    if (-not (Test-Path -LiteralPath $Root)) { return @() }
    $files = Get-ChildItem -LiteralPath $Root -Recurse -File -Force -ErrorAction SilentlyContinue | Where-Object {
        $_.Length -lt 2MB -and $_.Extension -match '^\.(json|txt|log|ps1|psm1|psd1|cmd|md|yml|yaml|env|ini|cfg|conf)$'
    }
    foreach ($f in $files) {
        $sep = [string][IO.Path]::DirectorySeparatorChar
        $rel = $f.FullName.Substring($Root.TrimEnd($sep).Length).TrimStart($sep)
        $relN = $rel -replace '\\', '/'
        $skip = $false
        foreach ($ex in $ExcludeDirs) { if ($relN -like ($ex + '/*') -or $relN -eq $ex) { $skip = $true } }
        if ($skip) { continue }
        $lines = @([System.IO.File]::ReadAllLines($f.FullName))
        for ($i = 0; $i -lt $lines.Count; $i++) {
            foreach ($p in $script:LtcSecretPatterns) {
                if ($lines[$i] -match $p.Regex) {
                    $findings += [pscustomobject]@{ File = $rel; Line = ($i + 1); Pattern = $p.Name }
                }
            }
        }
    }
    return @($findings)
}

function Get-LtcSecurityChecks {
    $checks = @()
    $admin = $false
    try {
        $id = [System.Security.Principal.WindowsIdentity]::GetCurrent()
        $admin = (New-Object System.Security.Principal.WindowsPrincipal $id).IsInRole([System.Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch { $admin = $false }
    $checks += [pscustomobject]@{ Id = 'PRIVILEGIOS'; Level = 'INFO'; Detail = $(if ($admin) { 'Sesion con administrador (LTC no lo requiere).' } else { 'Sesion sin administrador: correcto para LTC.' }) }
    $gi = Get-LtcPath '.gitignore'
    if (Test-Path -LiteralPath $gi) {
        $txt = [System.IO.File]::ReadAllText($gi)
        $ok = ($txt -match '(?m)^data/') -and ($txt -match '(?m)^logs/') -and ($txt -match '(?m)^backups/')
        $checks += [pscustomobject]@{ Id = 'GITIGNORE'; Level = $(if ($ok) { 'OK' } else { 'FAIL' }); Detail = $(if ($ok) { 'data/, logs/ y backups/ excluidos de Git.' } else { 'Faltan exclusiones de data/, logs/ o backups/.' }) }
    }
    $secretFiles = @(Get-LtcSecretNames)
    $checks += [pscustomobject]@{ Id = 'SECRETOS'; Level = 'INFO'; Detail = ("Secretos DPAPI guardados: " + $secretFiles.Count + ' (solo nombres).') }
    return @($checks)
}

# ---- src/Extensions/ExtensionLoader.psm1 ----
# Plugins, servidores MCP y servidores locales: solo se LEEN y VALIDAN. Nada se ejecuta automaticamente.

$script:LtcPluginRequired = @('id', 'name', 'version', 'description', 'author', 'compatibility', 'permissions', 'entry', 'dependencies', 'sha256')
$script:LtcMcpTransports = @('stdio', 'streamable-http')

function Test-LtcPluginManifest {
    param($Manifest)
    $errors = @()
    foreach ($f in $script:LtcPluginRequired) {
        if (-not ($Manifest.PSObject.Properties.Name -contains $f)) { $errors += "Falta el campo '$f'." }
    }
    if ($Manifest.id -and ([string]$Manifest.id -notmatch '^[a-z0-9][a-z0-9\-]{1,62}$')) { $errors += "Identificador no valido: '$($Manifest.id)'." }
    return @($errors)
}

# Lista plugins en plugins\<nombre>\plugin.json y verifica el SHA-256 del punto de entrada.
function Get-LtcPlugins {
    $root = Get-LtcPath 'plugins'
    if (-not (Test-Path -LiteralPath $root)) { return @() }
    $out = @()
    foreach ($d in @(Get-ChildItem -LiteralPath $root -Directory -ErrorAction SilentlyContinue)) {
        $mpath = Join-Path $d.FullName 'plugin.json'
        if (-not (Test-Path -LiteralPath $mpath -PathType Leaf)) { continue }
        try {
            $m = Read-LtcJsonFile -Path $mpath
            $errs = @(Test-LtcPluginManifest -Manifest $m)
            $hashOk = $false
            $entryPath = Join-Path $d.FullName ([string]$m.entry)
            if ($m.sha256 -and (Test-Path -LiteralPath $entryPath -PathType Leaf)) {
                $actual = (Get-FileHash -LiteralPath $entryPath -Algorithm SHA256).Hash
                $hashOk = ($actual -eq [string]$m.sha256)
                if (-not $hashOk) { $errs += 'El SHA-256 del punto de entrada no coincide con el manifiesto.' }
            } elseif (-not (Test-Path -LiteralPath $entryPath -PathType Leaf)) {
                $errs += 'No existe el punto de entrada indicado.'
            }
            $out += [pscustomobject]@{ Id = [string]$m.id; Name = [string]$m.name; Version = [string]$m.version; Valid = ($errs.Count -eq 0); HashOk = $hashOk; Errors = $errs; Enabled = $false }
        } catch {
            $out += [pscustomobject]@{ Id = $d.Name; Name = $d.Name; Version = ''; Valid = $false; HashOk = $false; Errors = @($_.Exception.Message); Enabled = $false }
        }
    }
    return @($out)
}

function Get-LtcMcpServers {
    $cfg = Get-LtcConfig -Name 'mcp.json'
    $out = @()
    # Servidores de config/ (predefinidos) y de data/ (anadidos por el usuario).
    foreach ($s in @(@($cfg.servers) + @(Read-LtcMcpStore))) {
        $transport = [string]$s.transport
        $valid = ($script:LtcMcpTransports -contains $transport)
        $out += [pscustomobject]@{ Id = [string]$s.id; Name = [string]$s.name; Transport = $transport; Enabled = [bool]$s.enabled; Valid = $valid }
    }
    return @($out)
}

function Get-LtcLocalServers {
    $dir = Get-LtcPath 'servers'
    if (-not (Test-Path -LiteralPath $dir)) { return @() }
    $out = @()
    foreach ($f in @(Get-ChildItem -LiteralPath $dir -Filter '*.json' -File -ErrorAction SilentlyContinue)) {
        try {
            $s = Read-LtcJsonFile -Path $f.FullName
            $out += [pscustomobject]@{ Id = [string]$s.id; Name = [string]$s.name; Port = [int]$s.port; Bind = [string]$s.bind; Valid = ($s.bind -eq '127.0.0.1') }
        } catch {
            $out += [pscustomobject]@{ Id = $f.BaseName; Name = $f.BaseName; Port = 0; Bind = ''; Valid = $false }
        }
    }
    return @($out)
}

function Get-LtcPluginSummary {
    $p = @(Get-LtcPlugins)
    return [pscustomobject]@{ Installed = $p.Count; Valid = @($p | Where-Object { $_.Valid }).Count }
}

function Get-LtcMcpSummary {
    $s = @(Get-LtcMcpServers)
    return [pscustomobject]@{ Configured = $s.Count; Enabled = @($s | Where-Object { $_.Enabled }).Count }
}

# ---- src/MCP/McpManager.psm1 ----
# Gestor MCP: registro de servidores en data/mcp.json. LTC NUNCA ejecuta los servidores;
# solo guarda configuracion validada. Activar un servidor exige --yes.

function Test-LtcMcpId { param([string]$Id) return ([string]$Id -match '^[a-z0-9][a-z0-9-]{1,31}$') }

function Read-LtcMcpStore {
    $p = Get-LtcPath 'data/mcp.json'
    if (-not (Test-Path -LiteralPath $p -PathType Leaf)) { return @() }
    return @((Read-LtcJsonFile -Path $p).servers)
}

function Save-LtcMcpStore {
    param([object[]]$Servers)
    $p = Get-LtcPath 'data/mcp.json'
    $dir = Split-Path -Parent $p
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    if (Test-Path -LiteralPath $p) {
        $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
        Copy-Item -LiteralPath $p -Destination (Get-LtcPath ('backups/mcp-' + $stamp + '.json')) -Force
    }
    $json = ConvertTo-Json -InputObject ([ordered]@{ servers = @($Servers) }) -Depth 8
    $tmp = $p + '.tmp'
    [System.IO.File]::WriteAllText($tmp, $json, (New-Object System.Text.UTF8Encoding($false)))
    Move-Item -LiteralPath $tmp -Destination $p -Force
}

function Test-LtcMcpEntry {
    param($E)
    $errs = @()
    if (-not (Test-LtcMcpId $E.id)) { $errs += 'id no valido (a-z, 0-9 y guion; 2 a 32 caracteres)' }
    if ($script:LtcMcpTransports -notcontains [string]$E.transport) { $errs += 'transporte no soportado (use stdio o streamable-http)' }
    if ([string]$E.transport -eq 'stdio' -and -not $E.command) { $errs += 'stdio requiere --command' }
    if ([string]$E.transport -eq 'streamable-http') {
        $u = $null
        if (-not [Uri]::TryCreate([string]$E.url, [UriKind]::Absolute, [ref]$u) -or $u.Scheme -notin @('http', 'https')) {
            $errs += 'url no valida'
        } elseif ($u.Scheme -eq 'http' -and $u.Host -notin @('127.0.0.1', 'localhost')) {
            $errs += 'http solo se permite a localhost; use https'
        }
    }
    $raw = ([string]$E.command + ' ' + ([string]$E.url) + ' ' + (@($E.args) -join ' ')).Trim()
    if ((Hide-LtcSecrets -Text $raw) -ne $raw) { $errs += 'la configuracion parece contener un secreto: use ltc secret, no el comando' }
    return $errs
}

function Add-LtcMcpServer {
    param([string]$Id, [string]$Name, [string]$Transport, [string]$Command, [string[]]$McpArgs, [string]$Url)
    $entry = [pscustomobject]@{
        id = $Id; name = $(if ($Name) { $Name } else { $Id }); transport = $Transport
        command = $Command; args = @($McpArgs); url = $Url; enabled = $false
    }
    $errs = @(Test-LtcMcpEntry -E $entry)
    if ($errs.Count -gt 0) { return $errs }
    $store = @(Read-LtcMcpStore)
    if (@($store | Where-Object { $_.id -eq $Id }).Count -gt 0) { return @('ya existe un servidor con ese id') }
    Save-LtcMcpStore -Servers (@($store) + @($entry))
    return @()
}

function Set-LtcMcpEnabled {
    param([string]$Id, [bool]$Enabled)
    $store = @(Read-LtcMcpStore)
    $target = @($store | Where-Object { $_.id -eq $Id })
    if ($target.Count -eq 0) { return @('no existe un servidor con ese id') }
    if ($Enabled) {
        $errs = @(Test-LtcMcpEntry -E $target[0])
        if ($errs.Count -gt 0) { return $errs }
    }
    $new = foreach ($s in $store) {
        if ($s.id -eq $Id) { [pscustomobject]@{ id = $s.id; name = $s.name; transport = $s.transport; command = $s.command; args = @($s.args); url = $s.url; enabled = $Enabled } } else { $s }
    }
    Save-LtcMcpStore -Servers @($new)
    return @()
}

function Remove-LtcMcpServer {
    param([string]$Id)
    $store = @(Read-LtcMcpStore)
    if (@($store | Where-Object { $_.id -eq $Id }).Count -eq 0) { return @('no existe un servidor con ese id') }
    Save-LtcMcpStore -Servers @($store | Where-Object { $_.id -ne $Id })
    return @()
}

# Subcomandos: add, enable, disable, remove, show. (list se resuelve en Services.)
function Invoke-LtcMcpSub {
    param([string]$Sub, $Rest, $Flags)
    $id = ''
    if (@($Rest).Count -gt 0) { $id = [string]@($Rest)[0] }
    $errs = @()
    switch ($Sub) {
        'add' {
            $transport = [string]$Flags['transport']; if (-not $transport) { $transport = 'stdio' }
            $parts = @(([string]$Flags['command']) -split '\s+' | Where-Object { $_ })
            $cmd = ''; $cmdArgs = @()
            if ($parts.Count -gt 0) { $cmd = $parts[0]; $cmdArgs = @($parts | Select-Object -Skip 1) }
            $errs = @(Add-LtcMcpServer -Id $id -Name ([string]$Flags['name']) -Transport $transport -Command $cmd -McpArgs $cmdArgs -Url ([string]$Flags['url']))
            if ($errs.Count -eq 0) { Write-LtcOk "Servidor MCP '$id' registrado (desactivado). Activar: ltc mcp enable $id --yes"; return $script:LtcExit.OK }
        }
        'enable' {
            if (-not $Flags.ContainsKey('yes')) { Write-LtcWarn 'Activar un servidor MCP permite que su cliente lo ejecute. Confirme con --yes.'; return $script:LtcExit.USAGE }
            $errs = @(Set-LtcMcpEnabled -Id $id -Enabled $true)
            if ($errs.Count -eq 0) { Write-LtcOk "Servidor MCP '$id' activado."; return $script:LtcExit.OK }
        }
        'disable' {
            $errs = @(Set-LtcMcpEnabled -Id $id -Enabled $false)
            if ($errs.Count -eq 0) { Write-LtcOk "Servidor MCP '$id' desactivado."; return $script:LtcExit.OK }
        }
        'remove' {
            $errs = @(Remove-LtcMcpServer -Id $id)
            if ($errs.Count -eq 0) { Write-LtcOk "Servidor MCP '$id' eliminado (copia previa en backups/)."; return $script:LtcExit.OK }
        }
        'show' {
            $s = @(Read-LtcMcpStore | Where-Object { $_.id -eq $id })
            if ($s.Count -eq 0) { Write-LtcFail 'No existe un servidor con ese id.'; return $script:LtcExit.ERROR }
            Write-LtcJson -Object $s[0]; return $script:LtcExit.OK
        }
        default { return (Write-LtcPending -Command "mcp $Sub") }
    }
    foreach ($e in $errs) { Write-LtcFail $e }
    return $script:LtcExit.USAGE
}

# ---- src/Servers/LocalServers.psm1 ----
# Servidores locales estaticos. Solo escuchan en 127.0.0.1; no hay opcion para exponerlos en la red.
# Arranque en primer plano y con consentimiento (--yes). Ctrl+C para detenerlo.

$script:LtcServerTypes = @{
    '.html' = 'text/html; charset=utf-8'; '.htm' = 'text/html; charset=utf-8'; '.css' = 'text/css'
    '.js' = 'text/javascript'; '.json' = 'application/json'; '.txt' = 'text/plain; charset=utf-8'
    '.md' = 'text/plain; charset=utf-8'; '.svg' = 'image/svg+xml'; '.png' = 'image/png'
    '.jpg' = 'image/jpeg'; '.jpeg' = 'image/jpeg'; '.gif' = 'image/gif'; '.ico' = 'image/x-icon'
}

function New-LtcLocalServer {
    param([string]$Id, [int]$Port, [string]$Root, [string]$Name)
    if ([string]$Id -notmatch '^[a-z0-9][a-z0-9-]{1,31}$') { return 'id no valido (a-z, 0-9 y guion)' }
    if ($Port -lt 1024 -or $Port -gt 65535) { return 'puerto fuera de rango (1024-65535)' }
    if (-not $Root -or -not (Test-Path -LiteralPath $Root -PathType Container)) { return 'la carpeta --root no existe' }
    $file = Get-LtcPath ('servers/' + $Id + '.json')
    if (Test-Path -LiteralPath $file) { return 'ya existe un servidor con ese id' }
    $def = [ordered]@{ id = $Id; name = $(if ($Name) { $Name } else { $Id }); port = $Port; bind = '127.0.0.1'; root = (Resolve-Path -LiteralPath $Root).ProviderPath }
    $dir = Split-Path -Parent $file
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    [System.IO.File]::WriteAllText($file, (ConvertTo-Json -InputObject $def -Depth 4), (New-Object System.Text.UTF8Encoding($false)))
    return $null
}

function Get-LtcServerFile {
    param([string]$RequestPath, [string]$Root)
    $rel = [Uri]::UnescapeDataString(($RequestPath -split '\?')[0]).TrimStart('/')
    if ($rel -eq '' -or $rel.EndsWith('/')) { $rel += 'index.html' }
    $rootFull = [System.IO.Path]::GetFullPath($Root).TrimEnd([System.IO.Path]::DirectorySeparatorChar) + [System.IO.Path]::DirectorySeparatorChar
    $full = [System.IO.Path]::GetFullPath((Join-Path $rootFull ($rel -replace '/', [System.IO.Path]::DirectorySeparatorChar)))
    if (-not $full.StartsWith($rootFull, [StringComparison]::OrdinalIgnoreCase)) { return $null }
    if (Test-Path -LiteralPath $full -PathType Leaf) { return $full }
    return $null
}

function Start-LtcLocalServer {
    param([string]$Id, [switch]$Yes)
    $file = Get-LtcPath ('servers/' + $Id + '.json')
    if (-not (Test-Path -LiteralPath $file)) { Write-LtcFail 'No existe un servidor con ese id.'; return $script:LtcExit.ERROR }
    $def = Read-LtcJsonFile -Path $file
    if ([string]$def.bind -ne '127.0.0.1') { Write-LtcFail 'Bind no permitido: solo 127.0.0.1.'; return $script:LtcExit.USAGE }
    if (-not $Yes) { Write-LtcWarn "Se servira '$($def.root)' en http://127.0.0.1:$($def.port)/ . Confirme con --yes."; return $script:LtcExit.USAGE }
    $listener = New-Object System.Net.HttpListener
    $listener.Prefixes.Add("http://127.0.0.1:$($def.port)/")
    try { $listener.Start() } catch { Write-LtcFail ('No se pudo abrir el puerto ' + $def.port + ': ' + $_.Exception.Message); return $script:LtcExit.ERROR }
    Write-LtcOk "Servidor '$Id' en http://127.0.0.1:$($def.port)/ (Ctrl+C para detener)."
    Write-LtcLog -Level INFO -Message "Servidor local $Id iniciado en 127.0.0.1:$($def.port)"
    try {
        while ($listener.IsListening) {
            $ctx = $listener.GetContext()
            $path = Get-LtcServerFile -RequestPath $ctx.Request.Url.AbsolutePath -Root ([string]$def.root)
            if ($path) {
                $ext = [System.IO.Path]::GetExtension($path).ToLowerInvariant()
                $type = $script:LtcServerTypes[$ext]; if (-not $type) { $type = 'application/octet-stream' }
                $bytes = [System.IO.File]::ReadAllBytes($path)
                $ctx.Response.StatusCode = 200; $ctx.Response.ContentType = $type
            } else {
                $bytes = [System.Text.Encoding]::UTF8.GetBytes('404 no encontrado')
                $ctx.Response.StatusCode = 404; $ctx.Response.ContentType = 'text/plain; charset=utf-8'
            }
            $ctx.Response.ContentLength64 = $bytes.Length
            $ctx.Response.OutputStream.Write($bytes, 0, $bytes.Length)
            $ctx.Response.OutputStream.Close()
        }
    } finally {
        $listener.Stop(); $listener.Close()
        Write-LtcLog -Level INFO -Message "Servidor local $Id detenido"
    }
    return $script:LtcExit.OK
}

function Invoke-LtcServerSub {
    param([string]$Sub, $Rest, $Flags)
    $rest = @($Rest)
    $id = ''; if ($rest.Count -gt 0) { $id = [string]$rest[0] }
    switch ($Sub) {
        'new' {
            $port = 0; [void][int]::TryParse([string]$Flags['port'], [ref]$port)
            $err = New-LtcLocalServer -Id $id -Port $port -Root ([string]$Flags['root']) -Name ([string]$Flags['name'])
            if ($err) { Write-LtcFail $err; return $script:LtcExit.USAGE }
            Write-LtcOk "Servidor '$id' creado. Arranque: ltc server start $id --yes"
            return $script:LtcExit.OK
        }
        'start' { return (Start-LtcLocalServer -Id $id -Yes:$Flags.ContainsKey('yes')) }
        default { return (Write-LtcPending -Command "server $Sub") }
    }
}

# ---- src/Commands/Install.psm1 ----
# install / uninstall: copia LTC a una carpeta del usuario y anade su shim al PATH del usuario.
# Sin --yes solo se muestra el plan (dry-run). Nunca toca PATH de maquina ni requiere administrador.

function Get-LtcInstallBase {
    if ($env:LTC_INSTALL_DIR) { return $env:LTC_INSTALL_DIR }
    $base = $env:LOCALAPPDATA
    if (-not $base) { $base = [Environment]::GetFolderPath('UserProfile') }
    return (Join-Path $base 'LexairTunnelCommand')
}

function Test-LtcWindowsHost {
    return ([System.Environment]::OSVersion.Platform -eq [System.PlatformID]::Win32NT)
}

function Get-LtcInstallPlan {
    param([string]$Base, [string]$RepoRoot, [string]$DistFile)
    $app = Join-Path $Base 'app'; $bin = Join-Path $Base 'bin'
    $steps = @()
    if ($RepoRoot) {
        $steps += "Copiar ltc.ps1, ltc.cmd, src/ y config/ a $app"
    } else {
        $steps += "Copiar $DistFile como $app\ltc.ps1"
    }
    $steps += "Crear shim $bin\ltc.cmd que ejecuta $app\ltc.ps1"
    if (Test-LtcWindowsHost) { $steps += "Anadir $bin al PATH del usuario (copia previa de PATH en backups/)" }
    else { $steps += 'PATH no modificado (no es Windows)' }
    return [pscustomobject]@{ App = $app; Bin = $bin; Steps = $steps }
}

function Get-LtcInstallSource {
    # $script:LtcEntry lo fija ltc.ps1. Repositorio: existe src/Modules.psd1 junto a el.
    $entry = [string]$script:LtcEntry
    $dir = Split-Path -Parent $entry
    if (Test-Path -LiteralPath (Join-Path $dir 'src/Modules.psd1')) { return [pscustomobject]@{ RepoRoot = $dir; DistFile = $null } }
    return [pscustomobject]@{ RepoRoot = $null; DistFile = $entry }
}

function Invoke-LtcInstall {
    param([switch]$Yes)
    $base = Get-LtcInstallBase
    $src = Get-LtcInstallSource
    $RepoRoot = $src.RepoRoot; $DistFile = $src.DistFile
    $plan = Get-LtcInstallPlan -Base $base -RepoRoot $RepoRoot -DistFile $DistFile
    Write-LtcHeader 'INSTALACION'
    foreach ($s in $plan.Steps) { Write-LtcLine ('  - ' + $s) }
    if (-not $Yes) { Write-LtcInfo 'Simulacion. Ejecute de nuevo con --yes para aplicar.'; return $script:LtcExit.OK }

    New-Item -ItemType Directory -Path $plan.App, $plan.Bin -Force | Out-Null
    $isSelf = $RepoRoot -and ((Resolve-Path -LiteralPath $RepoRoot).ProviderPath -eq (Resolve-Path -LiteralPath $plan.App).ProviderPath)
    if ($isSelf) {
        Write-LtcInfo 'Ejecutando desde la copia instalada: no se copian archivos.'
    } elseif ($RepoRoot) {
        Copy-Item -LiteralPath (Join-Path $RepoRoot 'ltc.ps1'), (Join-Path $RepoRoot 'ltc.cmd') -Destination $plan.App -Force
        foreach ($d in @('src', 'config')) {
            $target = Join-Path $plan.App $d
            if (Test-Path -LiteralPath $target) { Remove-Item -LiteralPath $target -Recurse -Force }
            Copy-Item -LiteralPath (Join-Path $RepoRoot $d) -Destination $target -Recurse -Force
        }
    } else {
        Copy-Item -LiteralPath $DistFile -Destination (Join-Path $plan.App 'ltc.ps1') -Force
    }
    $shim = "@echo off`r`npowershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$($plan.App)\ltc.ps1`" %*`r`n"
    [System.IO.File]::WriteAllText((Join-Path $plan.Bin 'ltc.cmd'), $shim, (New-Object System.Text.UTF8Encoding($false)))
    Write-LtcOk "Archivos instalados en $($plan.App)"

    if (Test-LtcWindowsHost) {
        $cur = [Environment]::GetEnvironmentVariable('Path', 'User')
        if (-not $cur) { $cur = '' }
        if (@($cur -split ';') -contains $plan.Bin) {
            Write-LtcInfo 'El PATH del usuario ya contiene la carpeta bin.'
        } else {
            $backups = Join-Path $base 'backups'
            New-Item -ItemType Directory -Path $backups -Force | Out-Null
            $bak = Join-Path $backups ('path-user-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.txt')
            [System.IO.File]::WriteAllText($bak, $cur, (New-Object System.Text.UTF8Encoding($false)))
            $new = if ($cur) { $cur.TrimEnd(';') + ';' + $plan.Bin } else { $plan.Bin }
            [Environment]::SetEnvironmentVariable('Path', $new, 'User')
            Write-LtcOk "PATH del usuario actualizado (copia previa: $bak). Abra una terminal nueva."
        }
    }
    return $script:LtcExit.OK
}

function Invoke-LtcUninstall {
    param([switch]$Yes, [switch]$Purge)
    $base = Get-LtcInstallBase
    $app = Join-Path $base 'app'; $bin = Join-Path $base 'bin'
    Write-LtcHeader 'DESINSTALACION'
    Write-LtcLine "  - Quitar $bin del PATH del usuario"
    Write-LtcLine "  - Borrar $app y $bin"
    if ($Purge) { Write-LtcLine "  - Borrar datos, logs y copias en $base (--purge)" }
    else { Write-LtcLine '  - Conservar datos, logs y copias (use --purge para borrarlos)' }
    if (-not $Yes) { Write-LtcInfo 'Simulacion. Ejecute de nuevo con --yes para aplicar.'; return $script:LtcExit.OK }
    # Salvaguarda: solo se borra si la carpeta contiene una instalacion de LTC y no es una raiz.
    $isRoot = [string]::IsNullOrEmpty((Split-Path -Parent $base))
    if ($isRoot -or -not (Test-Path -LiteralPath (Join-Path $app 'ltc.ps1'))) { Write-LtcFail 'No se encuentra una instalacion de LTC valida; no se borra nada.'; return $script:LtcExit.ERROR }

    if (Test-LtcWindowsHost) {
        $cur = [Environment]::GetEnvironmentVariable('Path', 'User')
        if ($cur) {
            $kept = @(($cur -split ';') | Where-Object { $_ -and $_ -ne $bin })
            [Environment]::SetEnvironmentVariable('Path', ($kept -join ';'), 'User')
        }
    }
    foreach ($d in @($app, $bin)) { if (Test-Path -LiteralPath $d) { Remove-Item -LiteralPath $d -Recurse -Force } }
    if ($Purge) {
        foreach ($d in @('config', 'data', 'logs', 'backups', 'plugins', 'servers')) {
            $p = Join-Path $base $d
            if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Recurse -Force }
        }
    }
    Write-LtcOk 'LTC desinstalado.'
    return $script:LtcExit.OK
}

# ---- src/Agent/AgentInterface.psm1 ----
# Interfaz para agentes: configuracion y conexion sin preguntas, con salida JSON y codigos de salida estables.
# Nada de esto cambia el sistema: solo escribe archivos de LTC (data/, config/*.local.json) y lanza la app elegida.

$script:LtcLoopbackHosts = @('127.0.0.1', 'localhost')

function Set-LtcManualProxy {
    param([string]$HttpProxy, [string]$SocksProxy)
    $errs = @()
    $manual = [ordered]@{ http = $null; socks = $null }
    foreach ($pair in @(@('http', $HttpProxy), @('socks', $SocksProxy))) {
        $text = [string]$pair[1]
        if (-not $text) { continue }
        $ep = ConvertTo-LtcEndpoint -Text $text
        if (-not $ep) { $errs += "endpoint no valido para $($pair[0]): use host:puerto"; continue }
        if ($script:LtcLoopbackHosts -notcontains $ep.Host) { $errs += "$($pair[0]): solo se acepta 127.0.0.1 o localhost (proxy local de Psiphon)"; continue }
        $manual[$pair[0]] = ('{0}:{1}' -f $ep.Host, $ep.Port)
    }
    if ($errs.Count -gt 0) { return $errs }
    if (-not $manual.http -and -not $manual.socks) { return @('indique --http-proxy, --socks-proxy o ambos') }
    $file = Get-LtcPath 'data/settings.local.json'
    $dir = Split-Path -Parent $file
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $json = ConvertTo-Json -InputObject ([ordered]@{ schemaVersion = 1; psiphon = [ordered]@{ manualProxy = $manual } }) -Depth 6
    [System.IO.File]::WriteAllText($file, $json, (New-Object System.Text.UTF8Encoding($false)))
    return @()
}

function Clear-LtcManualProxy {
    $file = Get-LtcPath 'data/settings.local.json'
    if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file -Force }
}

function Set-LtcAppPath {
    param([string]$Id, [string]$Exe)
    $def = Find-LtcAppDefinition -Id $Id
    if (-not $def) { return @("aplicacion desconocida: '$Id'") }
    if (-not $Exe -or -not (Test-Path -LiteralPath $Exe -PathType Leaf)) { return @('el ejecutable indicado no existe') }
    $localPath = Get-LtcPath 'config/applications.local.json'
    $others = @()
    if (Test-Path -LiteralPath $localPath -PathType Leaf) {
        $others = @((Read-LtcJsonFile -Path $localPath).apps | Where-Object { $_.id -ne $Id })
    }
    # Copia completa de la definicion (las entradas locales sustituyen a la base).
    $copy = ConvertTo-Json -InputObject $def -Depth 8 | ConvertFrom-Json
    $copy | Add-Member -NotePropertyName paths -NotePropertyValue @((Resolve-Path -LiteralPath $Exe).ProviderPath) -Force
    $json = ConvertTo-Json -InputObject ([ordered]@{ apps = @($others) + @($copy) }) -Depth 8
    [System.IO.File]::WriteAllText($localPath, $json, (New-Object System.Text.UTF8Encoding($false)))
    return @()
}

function Get-LtcConnectStatus {
    param([int]$Code, [bool]$DryRun, [bool]$Socks)
    if ($Code -eq 0 -and $DryRun) { return 'DRY_RUN' }
    if ($Code -eq 0) { return 'LAUNCHED' }
    if ($Code -eq 4 -and $Socks) { return 'SOCKS_NOT_VERIFIED' }
    if ($Code -eq 4) { return 'PROXY_NOT_VERIFIED' }
    return 'ERROR'
}

function New-LtcConnectReport {
    param([string]$AppId, [int]$Code, [bool]$DryRun, [bool]$Socks, $Run)
    $http = $null; $sx = $null; $names = @(); $pid_ = $null
    if ($Run) {
        if ($Run.Http) { $http = $Run.Http.Endpoint }
        if ($Run.Socks) { $sx = $Run.Socks.Endpoint }
        $names = @($Run.EnvNames); $pid_ = $Run.Pid
    }
    return [pscustomobject]@{
        schemaVersion = 1; command = 'connect'; app = $AppId
        status = (Get-LtcConnectStatus -Code $Code -DryRun $DryRun -Socks $Socks); exitCode = $Code
        dryRun = $DryRun; pid = $pid_
        proxy = [pscustomobject]@{ http = $http; socks = $sx }
        envNames = $names
        trafficVerified = $false
        note = 'Configuracion aplicada al proceso. LTC no verifica el trafico de la aplicacion; compruebelo desde la propia app.'
    }
}

function Invoke-LtcCmdConnect {
    param([string]$AppId, $Flags)
    if (-not $AppId) { Write-LtcFail 'Uso: ltc connect <id> [--socks] [--dry-run] [--json]'; return $script:LtcExit.USAGE }
    $json = $Flags.ContainsKey('json'); $socks = $Flags.ContainsKey('socks'); $dry = $Flags.ContainsKey('dry-run')
    $script:LtcLastRun = $null
    $script:LtcQuiet = $json
    try {
        $code = Start-LtcApplication -AppId $AppId -Socks:$socks -DryRun:$dry
    } finally {
        $script:LtcQuiet = $false
    }
    if ($json) {
        Write-LtcJson -Object (New-LtcConnectReport -AppId $AppId -Code $code -DryRun $dry -Socks $socks -Run $script:LtcLastRun)
    }
    return $code
}

function Invoke-LtcCmdProxyManual {
    param([string]$Action, $Flags)
    if ($Action -eq 'clear-manual') { Clear-LtcManualProxy; Write-LtcOk 'Proxy manual eliminado. Se usara la deteccion automatica.'; return $script:LtcExit.OK }
    $errs = @(Set-LtcManualProxy -HttpProxy ([string]$Flags['http-proxy']) -SocksProxy ([string]$Flags['socks-proxy']))
    if ($errs.Count -gt 0) { foreach ($e in $errs) { Write-LtcFail $e }; return $script:LtcExit.USAGE }
    Write-LtcOk 'Proxy manual guardado en data\settings.local.json. Pruebe con: ltc proxy test'
    return $script:LtcExit.OK
}

function Invoke-LtcCmdAppSetPath {
    param($Rest)
    $r = @($Rest)
    if ($r.Count -lt 2) { Write-LtcFail 'Uso: ltc apps set-path <id> <ruta-al-ejecutable>'; return $script:LtcExit.USAGE }
    $errs = @(Set-LtcAppPath -Id ([string]$r[0]) -Exe ([string]$r[1]))
    if ($errs.Count -gt 0) { foreach ($e in $errs) { Write-LtcFail $e }; return $script:LtcExit.USAGE }
    Write-LtcOk "Ruta de '$($r[0])' guardada en config\applications.local.json."
    return $script:LtcExit.OK
}

function Invoke-LtcCmdCapabilities {
    $obj = [pscustomobject]@{
        schemaVersion = 1; tool = 'ltc'; version = (Get-LtcVersion)
        agentMode = [pscustomobject]@{ nonInteractive = $true; jsonFlag = '--json'; stdoutIsJsonOnly = $true; messagesTo = 'stderr' }
        commands = @(
            'status --json', 'doctor --json', 'proxy test --json', 'proxy discover --json',
            'proxy set-manual --http-proxy <127.0.0.1:puerto> [--socks-proxy <127.0.0.1:puerto>]',
            'proxy clear-manual', 'apps list --json', 'apps set-path <id> <ruta-exe>',
            'connect <id> [--socks] [--dry-run] --json', 'secret set <nombre> --stdin',
            'ai providers --json', 'ai test [id] --json', 'backup create [etiqueta]', 'restore <id> --dry-run', 'capabilities --json'
        )
        exitCodes = $script:LtcExit
        safety = @(
            'connect y launch solo lanzan con proxy validado (codigo 4 si no lo hay)',
            'proxy enable|disable solo con --dry-run; no hay cambios de sistema en esta version',
            'los secretos se leen por stdin y se guardan con DPAPI; nunca se imprimen',
            'proxy manual solo acepta 127.0.0.1 o localhost',
            'trafficVerified es siempre false en connect'
        )
    }
    Write-LtcJson -Object $obj
    return $script:LtcExit.OK
}

# ---- src/Status/StatusEngine.psm1 ----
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

# ---- src/Commands/Status.psm1 ----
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

# ---- src/Commands/Proxy.psm1 ----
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

# ---- src/Commands/Apps.psm1 ----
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

# ---- src/Commands/Services.psm1 ----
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

# ---- src/Commands/Menu.psm1 ----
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

#@LTC-LOAD-END

$ltcExitCode = 1
$ltcArgList = @()
if ($LtcArgs) { $ltcArgList = @($LtcArgs) }
try {
    Initialize-LtcRuntime -ScriptRoot $PSScriptRoot
    $ltcExitCode = [int](@(Invoke-LtcCommand -Arguments $ltcArgList) | Select-Object -Last 1)
} catch {
    Write-LtcFail ('Error inesperado: ' + $_.Exception.Message)
    Write-LtcLog -Level ERROR -Message ('Excepcion no controlada: ' + $_.Exception.ToString())
    $ltcExitCode = 1
}
exit $ltcExitCode
