# Cambios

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
