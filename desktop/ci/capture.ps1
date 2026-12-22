# Lanza la aplicacion, espera a su ventana, captura su area y comprueba que no esta en blanco.
# Uso: pwsh -File desktop/ci/capture.ps1 -Exe ruta\ltc-desktop.exe -Out screenshot.png
param(
    [Parameter(Mandatory = $true)][string]$Exe,
    [string]$Out = 'screenshot.png',
    [string]$Title = 'LEXAIR TUNNEL COMMAND',
    [int]$TimeoutSec = 60,
    [string]$LogPath = (Join-Path $env:LOCALAPPDATA 'LexairTunnelCommand\logs\desktop.log')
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

[void][LtcWin32]::SetForegroundWindow($hwnd)
$rect = New-Object LtcWin32+RECT
[void][LtcWin32]::GetWindowRect($hwnd, [ref]$rect)
$w = $rect.Right - $rect.Left; $h = $rect.Bottom - $rect.Top
if ($w -lt 200 -or $h -lt 200) { $proc.Kill(); throw "Ventana con tamano no valido: ${w}x${h}" }

# Espera a que la interfaz se pinte (WebView2 puede tardar en un runner frio). Mide el fondo oscuro (#0d1117).
function Get-DarkRatio([System.Drawing.Bitmap]$b) {
    $dark = 0; $total = 0; $colors = @{}
    for ($i = 0; $i -lt 600; $i++) {
        $x = Get-Random -Minimum 20 -Maximum ($b.Width - 20); $y = Get-Random -Minimum 60 -Maximum ($b.Height - 20)
        $c = $b.GetPixel($x, $y); $total++; $colors["$($c.ToArgb())"] = $true
        if ($c.R -lt 40 -and $c.G -lt 40 -and $c.B -lt 50) { $dark++ }
    }
    return @{ Ratio = $dark / $total; Colors = $colors.Count }
}

$logFile = $LogPath
$ratio = 0; $colorCount = 0; $waited = 0
$deadline2 = (Get-Date).AddSeconds(60)
do {
    Start-Sleep -Seconds 2
    $bmp = New-Object System.Drawing.Bitmap $w, $h
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.CopyFromScreen($rect.Left, $rect.Top, 0, 0, $bmp.Size)
    $m = Get-DarkRatio $bmp
    $ratio = $m.Ratio; $colorCount = $m.Colors
    $bmp.Save((Join-Path (Get-Location) $Out), [System.Drawing.Imaging.ImageFormat]::Png)
    $g.Dispose(); $bmp.Dispose()
    $waited += 2
    $ready = (Test-Path $logFile) -and (Select-String -Path $logFile -Pattern 'UI lista' -Quiet)
} while (-not ($ratio -ge 0.30 -and $ready) -and (Get-Date) -lt $deadline2)

$proc.Kill()
$pct = [math]::Round(100 * $ratio, 1)
Write-Output "Captura guardada: $Out (${w}x${h}) tras ${waited} s. Pixeles oscuros de la UI: $pct%. Colores distintos: $colorCount"
if (-not $ready) { throw "La interfaz no registro 'UI lista' tras ${waited} s (el estado no se pinto)." }
if ($ratio -lt 0.30) { throw "La captura no muestra la interfaz tras ${waited} s (pixeles oscuros $pct%). Ventana en blanco o sin pintar." }
