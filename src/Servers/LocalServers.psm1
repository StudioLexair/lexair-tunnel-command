# Servidores locales estaticos. Solo escuchan en 127.0.0.1; no hay opcion para exponerlos en la red.
# Arranque en primer plano y con consentimiento (--yes). Ctrl+C para detenerlo.

$script:LtcServerTypes = @{
    '.html' = 'text/html; charset=utf-8'; '.htm' = 'text/html; charset=utf-8'; '.css' = 'text/css'
    '.js' = 'text/javascript'; '.json' = 'application/json'; '.txt' = 'text/plain; charset=utf-8'
    '.md' = 'text/plain; charset=utf-8'; '.svg' = 'image/svg+xml'; '.png' = 'image/png'
    '.jpg' = 'image/jpeg'; '.jpeg' = 'image/jpeg'; '.gif' = 'image/gif'; '.ico' = 'image/x-icon'
}

function New-LtcLocalServer {
    param([string]$Id, [int]$Port, [string]$Root, [string]$Name)
    if ([string]$Id -notmatch '^[a-z0-9][a-z0-9-]{1,31}$') { return 'id no valido (a-z, 0-9 y guion)' }
    if ($Port -lt 1024 -or $Port -gt 65535) { return 'puerto fuera de rango (1024-65535)' }
    if (-not $Root -or -not (Test-Path -LiteralPath $Root -PathType Container)) { return 'la carpeta --root no existe' }
    $file = Get-LtcPath ('servers/' + $Id + '.json')
    if (Test-Path -LiteralPath $file) { return 'ya existe un servidor con ese id' }
    $def = [ordered]@{ id = $Id; name = $(if ($Name) { $Name } else { $Id }); port = $Port; bind = '127.0.0.1'; root = (Resolve-Path -LiteralPath $Root).ProviderPath }
    $dir = Split-Path -Parent $file
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    [System.IO.File]::WriteAllText($file, (ConvertTo-Json -InputObject $def -Depth 4), (New-Object System.Text.UTF8Encoding($false)))
    return $null
}

function Get-LtcServerFile {
    param([string]$RequestPath, [string]$Root)
    $rel = [Uri]::UnescapeDataString(($RequestPath -split '\?')[0]).TrimStart('/')
    if ($rel -eq '' -or $rel.EndsWith('/')) { $rel += 'index.html' }
    $rootFull = [System.IO.Path]::GetFullPath($Root).TrimEnd([System.IO.Path]::DirectorySeparatorChar) + [System.IO.Path]::DirectorySeparatorChar
    $full = [System.IO.Path]::GetFullPath((Join-Path $rootFull ($rel -replace '/', [System.IO.Path]::DirectorySeparatorChar)))
    if (-not $full.StartsWith($rootFull, [StringComparison]::OrdinalIgnoreCase)) { return $null }
    if (Test-Path -LiteralPath $full -PathType Leaf) { return $full }
    return $null
}

function Start-LtcLocalServer {
    param([string]$Id, [switch]$Yes)
    $file = Get-LtcPath ('servers/' + $Id + '.json')
    if (-not (Test-Path -LiteralPath $file)) { Write-LtcFail 'No existe un servidor con ese id.'; return $script:LtcExit.ERROR }
    $def = Read-LtcJsonFile -Path $file
    if ([string]$def.bind -ne '127.0.0.1') { Write-LtcFail 'Bind no permitido: solo 127.0.0.1.'; return $script:LtcExit.USAGE }
    if (-not $Yes) { Write-LtcWarn "Se servira '$($def.root)' en http://127.0.0.1:$($def.port)/ . Confirme con --yes."; return $script:LtcExit.USAGE }
    $listener = New-Object System.Net.HttpListener
    $listener.Prefixes.Add("http://127.0.0.1:$($def.port)/")
    try { $listener.Start() } catch { Write-LtcFail ('No se pudo abrir el puerto ' + $def.port + ': ' + $_.Exception.Message); return $script:LtcExit.ERROR }
    Write-LtcOk "Servidor '$Id' en http://127.0.0.1:$($def.port)/ (Ctrl+C para detener)."
    Write-LtcLog -Level INFO -Message "Servidor local $Id iniciado en 127.0.0.1:$($def.port)"
    try {
        while ($listener.IsListening) {
            $ctx = $listener.GetContext()
            $path = Get-LtcServerFile -RequestPath $ctx.Request.Url.AbsolutePath -Root ([string]$def.root)
            if ($path) {
                $ext = [System.IO.Path]::GetExtension($path).ToLowerInvariant()
                $type = $script:LtcServerTypes[$ext]; if (-not $type) { $type = 'application/octet-stream' }
                $bytes = [System.IO.File]::ReadAllBytes($path)
                $ctx.Response.StatusCode = 200; $ctx.Response.ContentType = $type
            } else {
                $bytes = [System.Text.Encoding]::UTF8.GetBytes('404 no encontrado')
                $ctx.Response.StatusCode = 404; $ctx.Response.ContentType = 'text/plain; charset=utf-8'
            }
            $ctx.Response.ContentLength64 = $bytes.Length
            $ctx.Response.OutputStream.Write($bytes, 0, $bytes.Length)
            $ctx.Response.OutputStream.Close()
        }
    } finally {
        $listener.Stop(); $listener.Close()
        Write-LtcLog -Level INFO -Message "Servidor local $Id detenido"
    }
    return $script:LtcExit.OK
}

function Invoke-LtcServerSub {
    param([string]$Sub, $Rest, $Flags)
    $rest = @($Rest)
    $id = ''; if ($rest.Count -gt 0) { $id = [string]$rest[0] }
    switch ($Sub) {
        'new' {
            $port = 0; [void][int]::TryParse([string]$Flags['port'], [ref]$port)
            $err = New-LtcLocalServer -Id $id -Port $port -Root ([string]$Flags['root']) -Name ([string]$Flags['name'])
            if ($err) { Write-LtcFail $err; return $script:LtcExit.USAGE }
            Write-LtcOk "Servidor '$id' creado. Arranque: ltc server start $id --yes"
            return $script:LtcExit.OK
        }
        'start' { return (Start-LtcLocalServer -Id $id -Yes:$Flags.ContainsKey('yes')) }
        default { return (Write-LtcPending -Command "server $Sub") }
    }
}
