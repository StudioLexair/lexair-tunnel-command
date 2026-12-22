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
