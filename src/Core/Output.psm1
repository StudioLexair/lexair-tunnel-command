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
