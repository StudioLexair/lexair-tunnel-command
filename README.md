# LEXAIR TUNNEL COMMAND (LTC)

Herramienta de línea de comandos para Windows que **diagnostica** la red, detecta **Psiphon**, prueba los proxies de forma real y lanza aplicaciones con variables de proxy **solo cuando hay un proxy validado**. Pensada para usuarios de IA (Claude, Codex, Node/npm, Git, VS Code, WSL2) que necesitan saber si su tráfico sale por donde creen.

> **Principio central:** LTC distingue tres cosas: *configuración aplicada*, *proxy validado* y *tráfico verificado*. Una app solo se considera tunelizada cuando LTC ha comprobado la salida a través del proxy. Hasta entonces, LTC lo dice explícitamente.

## Características

- Estado global (`ltc status`) y comprobaciones con niveles OK / AVISO / ERROR (`ltc doctor`), con salida `--json`.
- Detección dinámica de Psiphon y de sus puertos (HTTP y SOCKS5). Los valores 1087 (HTTP) y 1086 (SOCKS5) son solo ejemplos de pista.
- Prueba real de cada candidato: HTTP (CONNECT y petición a un destino de comprobación) y SOCKS5.
- Lanzamiento de aplicaciones con variables de proxy (`ltc launch`), con `--dry-run`.
- **Interfaz para agentes** (`ltc connect --json`, `ltc capabilities --json`): configuración y conexión sin preguntas, salida JSON pura y códigos de salida estables. Ver [docs/AGENT_MODE.md](docs/AGENT_MODE.md).
- Gestión de proxy con copia previa y simulación (`ltc proxy enable|disable --dry-run`). Aplicar cambios reales aún no está implementado.
- WSL2: lectura de distribuciones y de la dirección de Windows vista desde WSL (puente 172.23.240.1:1088 de referencia, dinámico).
- Perfiles de proveedores de IA: Arena (`https://api.arena.ai`) y FreeLLMAPI (`http://127.0.0.1:31415`). Las claves se guardan cifradas con DPAPI; nunca se imprimen.
- Gestor MCP: registro validado de servidores (sin ejecutarlos) y activación con confirmación.
- Servidores locales estáticos: **solo `127.0.0.1`**, arranque con confirmación.
- Seguridad: auditoría de secretos en texto plano, copias de seguridad y restauración con copia previa, logs sin secretos.
- Instalación de usuario sin administrador (`ltc install`), con simulación por defecto.
- Sin dependencias externas. Módulos pequeños. Sin drivers ni código de kernel.

## Requisitos

- Windows 10/11 con **Windows PowerShell 5.1** (incluido) o PowerShell 7+.
- No requiere privilegios de administrador.

## Inicio rápido

```bat
ltc status
ltc doctor
ltc proxy test
ltc apps list
ltc launch claude-code --dry-run
```

Para instalarlo, consulte [docs/INSTALLATION.md](docs/INSTALLATION.md).

## Estado de verificación

| Área | Estado |
|---|---|
| Lógica de comandos, validaciones, secretos, copias, plugins, MCP, servidores locales, interfaz para agentes, build | Probada con `tests/run-tests.ps1` en PowerShell 7.4.6 (Linux): 113 comprobaciones OK |
| Flujo de agente de extremo a extremo (configurar, validar, conectar, JSON) | `tests/agent-e2e.sh` con proxies falsos: 23 de 23 OK |
| Clasificación de proxies HTTP y SOCKS5 | Probada contra proxies falsos en loopback (`tests/FakeProxy.ps1`) |
| Cmdlets y APIs exclusivas de Windows (DPAPI, WinHTTP, registro, PATH de usuario, netsh) | **No probadas en Windows** en esta versión |
| Tráfico real de Claude, Codex, VS Code, etc. a través de Psiphon | **No verificado.** Todas las aplicaciones tienen `mechanismVerified = false` |

Consulte [docs/TESTING.md](docs/TESTING.md) para el detalle.

## Aplicación de escritorio (en desarrollo)

LTC Desktop es una aplicación nativa para Windows (Rust + Tauri) que pide permisos de administrador al abrirse. La fase 1 (ventana, comprobación de Psiphon, registro) está lista. El túnel de todo el equipo es la fase 2 y todavía no está implementado. Ver [docs/DESKTOP.md](docs/DESKTOP.md).

## Documentación

- [Instalación](docs/INSTALLATION.md)
- [Guía de uso](docs/USER_GUIDE.md)
- [Referencia de comandos](docs/COMMAND_REFERENCE.md)
- [Enrutamiento de proxy](docs/PROXY_ROUTING.md)
- [Seguridad](docs/SECURITY.md)
- [Aplicación de escritorio](docs/DESKTOP.md)
- [Modo agente](docs/AGENT_MODE.md)
- [Pruebas](docs/TESTING.md)
- [Hoja de ruta](docs/ROADMAP.md)
- [Cambios](CHANGELOG.md)

## Estructura del proyecto

```
ltc.cmd / ltc.ps1      lanzadores (CMD y PowerShell)
src/                   módulos (orden de carga en src/Modules.psd1)
config/                configuración por defecto (sin secretos)
tests/                 suite sin dependencias y proxy falso
build/build.ps1        genera dist/ltc.ps1 (archivo único)
dist/                  distribución de un solo archivo
site/                  página de descarga
docs/                  documentación
```

## Licencia

MIT. Consulte [LICENSE](LICENSE).
