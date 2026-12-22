@echo off
rem LEXAIR TUNNEL COMMAND (LTC) - lanzador para CMD.
rem Ejecuta el nucleo PowerShell sin cambiar la politica de ejecucion del sistema.
setlocal
set "LTC_SCRIPT=%~dp0ltc.ps1"
if not exist "%LTC_SCRIPT%" (
  echo [ERROR] No se encuentra ltc.ps1 junto a ltc.cmd: %LTC_SCRIPT%
  exit /b 1
)
where powershell.exe >nul 2>&1
if errorlevel 1 (
  echo [ERROR] Windows PowerShell no esta disponible en el PATH.
  exit /b 1
)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%LTC_SCRIPT%" %*
exit /b %ERRORLEVEL%
