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

# Comprobacion: la captura debe tener varios colores distintos (no es una ventana en blanco o negra).
$colors = @{}
for ($i = 0; $i -lt 400; $i++) {
    $x = Get-Random -Minimum 0 -Maximum $w; $y = Get-Random -Minimum 0 -Maximum $h
    $c = $bmp.GetPixel($x, $y); $colors["$($c.ToArgb())"] = $true
}
$g.Dispose(); $bmp.Dispose()
$proc.Kill()
Write-Output "Captura guardada: $Out (${w}x${h}), colores distintos en muestra: $($colors.Count)"
if ($colors.Count -lt 5) { throw 'La captura parece en blanco: la interfaz no se pinto.' }
