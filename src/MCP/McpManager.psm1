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
