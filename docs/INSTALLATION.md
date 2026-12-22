# Instalación

LTC tiene tres formas de uso. Ninguna requiere administrador.

## 1. Descargar el archivo único (recomendado)

1. Descargue `ltc.ps1` desde la página de descarga o desde `dist/ltc.ps1` del repositorio.
2. Compruebe el hash SHA256 con `dist/ltc.ps1.sha256`:

   ```powershell
   Get-FileHash .\ltc.ps1 -Algorithm SHA256
   ```

3. Ejecútelo sin instalar:

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\ltc.ps1 status
   ```

Sin instalar, los datos (configuración, logs, copias) se guardan en `%LOCALAPPDATA%\LexairTunnelCommand`.

## 2. Instalar en el perfil de usuario

Desde la carpeta con `ltc.ps1`:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\ltc.ps1 install          # simulación: muestra el plan
powershell -NoProfile -ExecutionPolicy Bypass -File .\ltc.ps1 install --yes    # aplica
```

Qué hace `install --yes`:

- Copia LTC a `%LOCALAPPDATA%\LexairTunnelCommand\app`.
- Crea `%LOCALAPPDATA%\LexairTunnelCommand\bin\ltc.cmd`.
- Añade `...\bin` al **PATH del usuario** (no toca el PATH de la máquina). Guarda una copia del PATH anterior en `backups\`.
- Abra una terminal nueva para que el PATH surta efecto. Después podrá escribir `ltc status` en CMD o PowerShell.

Si ya hay una instalación, `install --yes` la actualiza sin duplicar la entrada del PATH.

## 3. Desinstalar

```powershell
ltc uninstall            # simulación
ltc uninstall --yes      # quita el PATH y borra app\ y bin\; conserva datos
ltc uninstall --yes --purge   # además borra configuración, logs, copias y servidores locales
```

Antes de borrar, LTC comprueba que exista una instalación válida (`app\ltc.ps1`). Si no la encuentra, no borra nada.

## Ejecución con CMD

`ltc.cmd` ejecuta `ltc.ps1` con `-ExecutionPolicy Bypass` solo para ese proceso. No cambia la política de ejecución del sistema.

```bat
ltc.cmd status
```

## Compilar el archivo único (desarrolladores)

```powershell
pwsh -NoProfile -File build\build.ps1
```

Genera `dist\ltc.ps1`, `dist\ltc.ps1.sha256` y copia ambos a `site\`.

## Desinstalación manual

Si prefiere no usar `uninstall`: borre `%LOCALAPPDATA%\LexairTunnelCommand`, y quite `...\LexairTunnelCommand\bin` de sus variables de entorno de usuario (Configuración > Sistema > Acerca de > Configuración avanzada del sistema > Variables de entorno).

## Requisitos de las pruebas en Windows

Para ejecutar la suite en Windows: `powershell -NoProfile -ExecutionPolicy Bypass -File tests\run-tests.ps1`. La prueba de DPAPI se omite fuera de Windows.
