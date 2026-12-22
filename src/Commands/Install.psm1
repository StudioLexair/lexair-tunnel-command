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
