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
