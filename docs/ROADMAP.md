# Hoja de ruta

Estado de la versión 0.1.0 frente a la especificación.

## Implementado

- Estado, diagnóstico (`status`, `doctor`, `report`) con salida `--json`.
- Red: adaptadores, puerta de enlace, DNS y rutas.
- Psiphon: detección dinámica y prueba real HTTP y SOCKS5.
- Lanzamiento de aplicaciones con variables de proxy y `--dry-run`.
- WSL: lectura de distribuciones y dirección de Windows.
- Proveedores de IA (Arena y FreeLLMAPI) sin claves en texto plano.
- Secretos con DPAPI, auditoría, copias y restauración con copia previa.
- MCP: registro validado, activación con `--yes`.
- Servidores locales estáticos en `127.0.0.1`, con `--yes`.
- Plugins: lectura y validación.
- Instalación de usuario y desinstalación, con simulación por defecto.
- Build de `dist\ltc.ps1` y página de descarga.
- Interfaz para agentes (v0.2.0): `connect --json`, `capabilities --json`, `proxy set-manual`, `apps set-path`, `secret set --stdin`. Ver docs/AGENT_MODE.md.

## Pendiente

- **Aplicar** cambios de proxy de Windows, WinHTTP y variables persistentes (`proxy enable|disable` sin `--dry-run`). Requiere copia previa y confirmación.
- Verificación de tráfico por aplicación (`mechanismVerified`).
- Autenticación en proxies (407).
- Ejecución de servidores locales en segundo plano y `server stop`.
- Ejecución de plugins con consentimiento explícito.
- Pruebas en Windows PowerShell 5.1 y Windows real (ver TESTING.md).
- Perfiles de proveedores adicionales en `config\profiles\`.

Los comandos pendientes devuelven el código 6 (no implementado) o muestran un aviso claro.
