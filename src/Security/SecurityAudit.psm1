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
