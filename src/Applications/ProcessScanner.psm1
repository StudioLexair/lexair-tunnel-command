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
