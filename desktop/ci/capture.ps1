# Lanza la aplicacion, espera a su ventana, captura su area y comprueba que no esta en blanco.
# Uso: pwsh -File desktop/ci/capture.ps1 -Exe ruta\ltc-desktop.exe -Out screenshot.png
param(
    [Parameter(Mandatory = $true)][string]$Exe,
    [string]$Out = 'screenshot.png',
    [string]$Title = 'LEXAIR TUNNEL COMMAND',
    [int]$TimeoutSec = 60
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
Add-Type @"
using System;
using System.Runtime.InteropServices;
public class LtcWin32 {
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT rect);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
}
"@

$proc = Start-Process -FilePath $Exe -PassThru
$hwnd = [IntPtr]::Zero
$deadline = (Get-Date).AddSeconds($TimeoutSec)
while ((Get-Date) -lt $deadline -and $hwnd -eq [IntPtr]::Zero) {
    Start-Sleep -Milliseconds 500
    $proc.Refresh()
    if ($proc.HasExited) { throw "La aplicacion termino antes de mostrar ventana (codigo $($proc.ExitCode))." }
    if ($proc.MainWindowHandle -ne [IntPtr]::Zero -and $proc.MainWindowTitle -eq $Title) { $hwnd = $proc.MainWindowHandle }
}
if ($hwnd -eq [IntPtr]::Zero) { $proc.Kill(); throw "No aparecio la ventana '$Title' en $TimeoutSec s." }

Start-Sleep -Seconds 4   # tiempo para que WebView2 pinte la interfaz
[void][LtcWin32]::SetForegroundWindow($hwnd)
Start-Sleep -Milliseconds 500
$rect = New-Object LtcWin32+RECT
[void][LtcWin32]::GetWindowRect($hwnd, [ref]$rect)
$w = $rect.Right - $rect.Left; $h = $rect.Bottom - $rect.Top
if ($w -lt 200 -or $h -lt 200) { $proc.Kill(); throw "Ventana con tamano no valido: ${w}x${h}" }

$bmp = New-Object System.Drawing.Bitmap $w, $h
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.CopyFromScreen($rect.Left, $rect.Top, 0, 0, $bmp.Size)
$bmp.Save((Join-Path (Get-Location) $Out), [System.Drawing.Imaging.ImageFormat]::Png)

# Comprobacion: la interfaz usa un fondo oscuro (#0d1117). Si la ventana sale blanca, la UI no se pinto.
$dark = 0; $total = 0; $colors = @{}
for ($i = 0; $i -lt 600; $i++) {
    $x = Get-Random -Minimum 20 -Maximum ($w - 20); $y = Get-Random -Minimum 60 -Maximum ($h - 20)
    $c = $bmp.GetPixel($x, $y); $total++; $colors["$($c.ToArgb())"] = $true
    if ($c.R -lt 40 -and $c.G -lt 40 -and $c.B -lt 50) { $dark++ }
}
$g.Dispose(); $bmp.Dispose()
$proc.Kill()
$ratio = [math]::Round(100 * $dark / $total, 1)
Write-Output "Captura guardada: $Out (${w}x${h}). Pixeles oscuros de la UI: $ratio%. Colores distintos: $($colors.Count)"
if ($dark / $total -lt 0.30) { throw "La captura no muestra la interfaz (pixeles oscuros $ratio%). Ventana en blanco o sin pintar." }
