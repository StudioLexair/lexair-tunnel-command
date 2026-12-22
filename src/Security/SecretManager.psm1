# Secretos protegidos con DPAPI (ConvertFrom-SecureString sin clave = cifrado del usuario actual de Windows).
# Los valores nunca se escriben en texto plano, en logs ni en configuracion. Solo los nombres se listan.

function Test-LtcSecretName {
    param([string]$Name)
    return ($Name -match '^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$')
}

function Get-LtcSecretFile {
    param([Parameter(Mandatory = $true)][string]$Name)
    if (-not (Test-LtcSecretName -Name $Name)) { throw "Nombre de secreto no valido: '$Name'" }
    return (Get-LtcPath ('data/secrets/' + $Name + '.dat'))
}

function Test-LtcSecret {
    param([Parameter(Mandatory = $true)][string]$Name)
    if (-not (Test-LtcSecretName -Name $Name)) { return $false }
    return (Test-Path -LiteralPath (Get-LtcSecretFile -Name $Name) -PathType Leaf)
}

function Set-LtcSecret {
    param([Parameter(Mandatory = $true)][string]$Name)
    $file = Get-LtcSecretFile -Name $Name
    $secure = Read-Host -Prompt ("Valor para '" + $Name + "' (no se mostrara)") -AsSecureString
    if ($secure.Length -eq 0) { throw 'El valor esta vacio; no se guarda nada.' }
    $encrypted = ConvertFrom-SecureString -SecureString $secure
    [System.IO.File]::WriteAllText($file, $encrypted, (New-Object System.Text.UTF8Encoding($false)))
    return $file
}

# Devuelve el texto en claro solo para cabeceras de peticion en memoria. Nunca llamar desde codigo de salida.
function Get-LtcSecretPlain {
    param([Parameter(Mandatory = $true)][string]$Name)
    $file = Get-LtcSecretFile -Name $Name
    $enc = [System.IO.File]::ReadAllText($file).Trim()
    $secure = ConvertTo-SecureString -String $enc
    $bstr = [IntPtr]::Zero
    try {
        $bstr = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
        return [System.Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr)
    } finally {
        if ($bstr -ne [IntPtr]::Zero) { [System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
    }
}

function Get-LtcSecretNames {
    $dir = Get-LtcPath 'data/secrets'
    if (-not (Test-Path -LiteralPath $dir)) { return @() }
    return @(Get-ChildItem -LiteralPath $dir -Filter '*.dat' -File | ForEach-Object { $_.BaseName })
}

function Remove-LtcSecret {
    param([Parameter(Mandatory = $true)][string]$Name)
    $file = Get-LtcSecretFile -Name $Name
    if (-not (Test-Path -LiteralPath $file)) { return $false }
    Remove-Item -LiteralPath $file -Force
    return $true
}
