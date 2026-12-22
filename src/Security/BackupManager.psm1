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
