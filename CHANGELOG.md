# Cambios

## 0.3.0 (2026-12-22)

Aplicación de escritorio (en desarrollo).
- Detección de Psiphon (procesos, puertos en escucha, SOCKS5 habituales), adaptadores y ruta por defecto. Solo lectura. Se lanza al abrir la app.
- Servidor MCP por stdio (`ltc-mcp.exe`) con 4 herramientas de solo lectura. Ver `docs/MCP.md`.
- El motor Wintun sigue pendiente: no cambia rutas ni DNS.

- `desktop/core` (Rust): prueba SOCKS5 real, estados, registro con redacción, plan de rutas y contrato del motor. 12 pruebas OK en Linux.
- `desktop/app` (Tauri): ventana nativa con manifiesto de administrador (`requireAdministrator`).
- CI `desktop-windows`: pruebas del núcleo, compilación en Windows, comprobación del manifiesto y captura de la ventana.
- **Túnel de todo el equipo: pendiente (fase 2).** Activarlo devuelve un error y no cambia rutas.
- Decisión del usuario: adaptador Wintun para todo el equipo; esto supera la restricción original "sin drivers".

## 0.2.0 (2026-12-22)

Interfaz para agentes.

- `ltc connect <id> [--socks] [--dry-run] [--json]`: valida el proxy, lanza la app con las variables de proxy y devuelve un JSON con `trafficVerified: false`.
- `ltc capabilities --json`: contrato de la interfaz (comandos, códigos de salida, garantías).
- `ltc proxy set-manual` y `ltc proxy clear-manual`: proxy manual de Psiphon, solo loopback.
- `ltc apps set-path <id> <ruta>`: ejecutable de una aplicación sin editar JSON.
- `ltc secret set <nombre> --stdin`: valor de secreto por stdin, sin prompt.
- Modo `--json`: stdout solo con JSON; mensajes a stderr.
- Ayuda actualizada con todos los comandos (incluidos MCP, servidores, instalación).
- `tests/agent-e2e.sh`: prueba de extremo a extremo con proxies falsos.

## 0.1.0 (2026-12-21)

Primera versión pública.

- Comandos de estado, diagnóstico, red, proxy, aplicaciones, WSL, IA, MCP, plugins, servidores locales, secretos, auditoría, copias, instalación y ayuda.
- Pruebas reales de proxies HTTP y SOCKS5 contra proxies falsos en loopback.
- Build de archivo único `dist\ltc.ps1`.
- Correcciones de la primera revisión: códigos de salida en la ruta de error, precedencia de operadores al construir el puerto SOCKS5, espacio de nombres de adaptadores de red y regla de respaldo del modo AUTO.
- Limitaciones: ver docs/ROADMAP.md y docs/TESTING.md.
