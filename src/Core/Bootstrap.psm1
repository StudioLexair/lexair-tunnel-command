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
