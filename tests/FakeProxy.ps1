# Servidor proxy falso para pruebas de integracion locales (solo 127.0.0.1).
# Se ejecuta como Start-Job. Modos HTTP: http-204, http-200, http-401, http-403, http-407, http-silent, http-garbage.
# Modos SOCKS5: socks-204, socks-auth, socks-refused.
param([int]$Port, [string]$Mode, [int]$MaxSeconds = 25)

function Read-Until-Blank {
    param($Stream)
    $sb = New-Object System.Text.StringBuilder
    while ($true) {
        $b = $Stream.ReadByte()
        if ($b -lt 0) { break }
        [void]$sb.Append([char]$b)
        if ($sb.Length -ge 4 -and $sb.ToString().EndsWith("`r`n`r`n")) { break }
        if ($sb.Length -gt 8192) { break }
    }
    return $sb.ToString()
}

function Read-Exact {
    param($Stream, [int]$Count)
    $buf = New-Object byte[] $Count
    $off = 0
    while ($off -lt $Count) {
        $n = $Stream.Read($buf, $off, $Count - $off)
        if ($n -le 0) { throw 'eof' }
        $off += $n
    }
    return ,$buf
}

function Send-Text {
    param($Stream, [string]$Text)
    $b = [System.Text.Encoding]::ASCII.GetBytes($Text)
    $Stream.Write($b, 0, $b.Length)
    $Stream.Flush()
}

function Get-HttpReply {
    param([string]$M)
    switch ($M) {
        'http-204' { return "HTTP/1.1 204 No Content`r`nConnection: close`r`n`r`n" }
        'socks-204' { return "HTTP/1.1 204 No Content`r`nConnection: close`r`n`r`n" }
        'http-200' { return "HTTP/1.1 200 OK`r`nContent-Length: 0`r`nConnection: close`r`n`r`n" }
        'http-401' { return "HTTP/1.1 401 Unauthorized`r`nContent-Length: 0`r`nConnection: close`r`n`r`n" }
        'http-403' { return "HTTP/1.1 403 Forbidden`r`nContent-Length: 0`r`nConnection: close`r`n`r`n" }
        'http-407' { return "HTTP/1.1 407 Proxy Authentication Required`r`nProxy-Authenticate: Basic realm=`"ltc`"`r`nContent-Length: 0`r`nConnection: close`r`n`r`n" }
        'http-garbage' { return "SSH-2.0-fake`r`n" }
        default { return $null }
    }
}

$listener = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Loopback, $Port)
$listener.Start()
$deadline = (Get-Date).AddSeconds($MaxSeconds)
try {
    while ((Get-Date) -lt $deadline) {
        if (-not $listener.Pending()) { Start-Sleep -Milliseconds 50; continue }
        $client = $listener.AcceptTcpClient()
        try {
            $client.ReceiveTimeout = 4000
            $client.SendTimeout = 4000
            $s = $client.GetStream()
            if ($Mode -like 'socks-*') {
                $g = Read-Exact -Stream $s -Count 3
                if ($Mode -eq 'socks-auth') { Send-Text -Stream $s -Text ([string][char]5 + [string][char]2); break }
                $s.Write([byte[]](5, 0), 0, 2)
                $hdr = Read-Exact -Stream $s -Count 4
                if ($hdr[3] -eq 3) { $len = (Read-Exact -Stream $s -Count 1)[0]; $null = Read-Exact -Stream $s -Count ($len + 2) }
                elseif ($hdr[3] -eq 1) { $null = Read-Exact -Stream $s -Count 6 }
                if ($Mode -eq 'socks-refused') { $s.Write([byte[]](5, 5, 0, 1, 0, 0, 0, 0, 0, 0), 0, 10); break }
                $s.Write([byte[]](5, 0, 0, 1, 0, 0, 0, 0, 0, 0), 0, 10)
                $null = Read-Until-Blank -Stream $s
                Send-Text -Stream $s -Text (Get-HttpReply -M 'socks-204')
            } else {
                $null = Read-Until-Blank -Stream $s
                if ($Mode -eq 'http-silent') { Start-Sleep -Seconds 3; break }
                Send-Text -Stream $s -Text (Get-HttpReply -M $Mode)
            }
        } catch {
            $null = $_
        } finally {
            $client.Close()
        }
    }
} finally {
    $listener.Stop()
}
