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
