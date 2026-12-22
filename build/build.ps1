# Genera dist/ltc.ps1: un unico archivo con todos los modulos y la configuracion por defecto.
# Uso: pwsh -NoProfile -File build/build.ps1
# Sin dependencias externas. Compatible con Windows PowerShell 5.1 y PowerShell 7.

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object System.Text.UTF8Encoding($false)

$manifest = Import-PowerShellDataFile -LiteralPath (Join-Path $root 'src/Modules.psd1')
$sb = New-Object System.Text.StringBuilder

[void]$sb.AppendLine('# ---- Configuracion por defecto incrustada (generada por build/build.ps1) ----')
[void]$sb.AppendLine('$script:LtcEmbeddedConfig = @{')
foreach ($f in @(Get-ChildItem -LiteralPath (Join-Path $root 'config') -Filter '*.json' -File | Sort-Object Name)) {
    $text = [System.IO.File]::ReadAllText($f.FullName, [System.Text.Encoding]::UTF8)
    if ($text -match "(?m)^'@") { throw "El archivo $($f.Name) contiene una linea que rompe la cadena incrustada." }
    [void]$sb.AppendLine("    '$($f.Name)' = @'")
    [void]$sb.AppendLine($text.TrimEnd())
    [void]$sb.AppendLine("'@")
}
[void]$sb.AppendLine('}')
[void]$sb.AppendLine('')

foreach ($rel in $manifest.Load) {
    $path = Join-Path (Join-Path $root 'src') $rel
    [void]$sb.AppendLine("# ---- src/$($rel -replace '\\', '/') ----")
    [void]$sb.AppendLine([System.IO.File]::ReadAllText($path, [System.Text.Encoding]::UTF8).TrimEnd())
    [void]$sb.AppendLine('')
}
$modules = $sb.ToString()

$entry = [System.IO.File]::ReadAllText((Join-Path $root 'ltc.ps1'), [System.Text.Encoding]::UTF8)
$beginTag = '#@LTC-LOAD-BEGIN'; $endTag = '#@LTC-LOAD-END'
$iBegin = $entry.IndexOf($beginTag); $iEnd = $entry.IndexOf($endTag)
if ($iBegin -lt 0 -or $iEnd -lt 0) { throw 'No se encontro el bloque LTC-LOAD en ltc.ps1.' }
$block = $beginTag + "`r`n" + '# Build de distribucion: modulos incrustados.' + "`r`n" + $modules
$dist = $entry.Substring(0, $iBegin) + $block + $endTag + $entry.Substring($iEnd + $endTag.Length)

$outDir = Join-Path $root 'dist'
New-Item -ItemType Directory -Path $outDir -Force | Out-Null
$outFile = Join-Path $outDir 'ltc.ps1'
[System.IO.File]::WriteAllText($outFile, $dist, $utf8)
$hash = (Get-FileHash -LiteralPath $outFile -Algorithm SHA256).Hash.ToLowerInvariant()
[System.IO.File]::WriteAllText((Join-Path $outDir 'ltc.ps1.sha256'), ($hash + '  ltc.ps1' + "`n"), $utf8)
Write-Output "dist/ltc.ps1 generado ($((Get-Item -LiteralPath $outFile).Length) bytes) SHA256=$hash"

# Copia la distribucion a site/ para la pagina de descarga.
$siteDir = Join-Path $root 'site'
New-Item -ItemType Directory -Path $siteDir -Force | Out-Null
Copy-Item -LiteralPath $outFile, (Join-Path $outDir 'ltc.ps1.sha256') -Destination $siteDir -Force
Write-Output "Copiado a site/."
