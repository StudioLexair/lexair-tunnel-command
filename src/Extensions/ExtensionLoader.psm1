# Plugins, servidores MCP y servidores locales: solo se LEEN y VALIDAN. Nada se ejecuta automaticamente.

$script:LtcPluginRequired = @('id', 'name', 'version', 'description', 'author', 'compatibility', 'permissions', 'entry', 'dependencies', 'sha256')
$script:LtcMcpTransports = @('stdio', 'streamable-http')

function Test-LtcPluginManifest {
    param($Manifest)
    $errors = @()
    foreach ($f in $script:LtcPluginRequired) {
        if (-not ($Manifest.PSObject.Properties.Name -contains $f)) { $errors += "Falta el campo '$f'." }
    }
    if ($Manifest.id -and ([string]$Manifest.id -notmatch '^[a-z0-9][a-z0-9\-]{1,62}$')) { $errors += "Identificador no valido: '$($Manifest.id)'." }
    return @($errors)
}

# Lista plugins en plugins\<nombre>\plugin.json y verifica el SHA-256 del punto de entrada.
function Get-LtcPlugins {
    $root = Get-LtcPath 'plugins'
    if (-not (Test-Path -LiteralPath $root)) { return @() }
    $out = @()
    foreach ($d in @(Get-ChildItem -LiteralPath $root -Directory -ErrorAction SilentlyContinue)) {
        $mpath = Join-Path $d.FullName 'plugin.json'
        if (-not (Test-Path -LiteralPath $mpath -PathType Leaf)) { continue }
        try {
            $m = Read-LtcJsonFile -Path $mpath
            $errs = @(Test-LtcPluginManifest -Manifest $m)
            $hashOk = $false
            $entryPath = Join-Path $d.FullName ([string]$m.entry)
            if ($m.sha256 -and (Test-Path -LiteralPath $entryPath -PathType Leaf)) {
                $actual = (Get-FileHash -LiteralPath $entryPath -Algorithm SHA256).Hash
                $hashOk = ($actual -eq [string]$m.sha256)
                if (-not $hashOk) { $errs += 'El SHA-256 del punto de entrada no coincide con el manifiesto.' }
            } elseif (-not (Test-Path -LiteralPath $entryPath -PathType Leaf)) {
                $errs += 'No existe el punto de entrada indicado.'
            }
            $out += [pscustomobject]@{ Id = [string]$m.id; Name = [string]$m.name; Version = [string]$m.version; Valid = ($errs.Count -eq 0); HashOk = $hashOk; Errors = $errs; Enabled = $false }
        } catch {
            $out += [pscustomobject]@{ Id = $d.Name; Name = $d.Name; Version = ''; Valid = $false; HashOk = $false; Errors = @($_.Exception.Message); Enabled = $false }
        }
    }
    return @($out)
}

function Get-LtcMcpServers {
    $cfg = Get-LtcConfig -Name 'mcp.json'
    $out = @()
    # Servidores de config/ (predefinidos) y de data/ (anadidos por el usuario).
    foreach ($s in @(@($cfg.servers) + @(Read-LtcMcpStore))) {
        $transport = [string]$s.transport
        $valid = ($script:LtcMcpTransports -contains $transport)
        $out += [pscustomobject]@{ Id = [string]$s.id; Name = [string]$s.name; Transport = $transport; Enabled = [bool]$s.enabled; Valid = $valid }
    }
    return @($out)
}

function Get-LtcLocalServers {
    $dir = Get-LtcPath 'servers'
    if (-not (Test-Path -LiteralPath $dir)) { return @() }
    $out = @()
    foreach ($f in @(Get-ChildItem -LiteralPath $dir -Filter '*.json' -File -ErrorAction SilentlyContinue)) {
        try {
            $s = Read-LtcJsonFile -Path $f.FullName
            $out += [pscustomobject]@{ Id = [string]$s.id; Name = [string]$s.name; Port = [int]$s.port; Bind = [string]$s.bind; Valid = ($s.bind -eq '127.0.0.1') }
        } catch {
            $out += [pscustomobject]@{ Id = $f.BaseName; Name = $f.BaseName; Port = 0; Bind = ''; Valid = $false }
        }
    }
    return @($out)
}

function Get-LtcPluginSummary {
    $p = @(Get-LtcPlugins)
    return [pscustomobject]@{ Installed = $p.Count; Valid = @($p | Where-Object { $_.Valid }).Count }
}

function Get-LtcMcpSummary {
    $s = @(Get-LtcMcpServers)
    return [pscustomobject]@{ Configured = $s.Count; Enabled = @($s | Where-Object { $_.Enabled }).Count }
}
