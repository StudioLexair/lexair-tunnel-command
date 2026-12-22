# Referencia de comandos

Sintaxis: `ltc <comando> [subcomando] [opciones]`. Todos los comandos de diagnóstico aceptan `--json` cuando se indica.

## Códigos de salida

| Código | Significado |
|---|---|
| 0 | Correcto |
| 1 | Error general o verificación fallida |
| 2 | Uso incorrecto de comando o parámetros |
| 3 | Psiphon no detectado |
| 4 | No hay proxy validado con salida comprobada |
| 5 | El proxy exige autenticación (407) |
| 6 | Función no implementada en esta versión |
| 7 | Cancelado por el usuario |

## Estado y diagnóstico

| Comando | Descripción |
|---|---|
| `ltc status [--json]` | Estado real: sistema, red, Psiphon, proxies, WSL, IA, MCP. |
| `ltc doctor [--json]` | Comprobaciones con OK / AVISO / ERROR. |
| `ltc scan [--json]` | Estado y aplicaciones en ejecución. |
| `ltc network status` | Adaptadores, IP, puerta de enlace, DNS y rutas. |
| `ltc network diagnose` | Igual, con diagnóstico adicional. |
| `ltc monitor [--interval=30] [--count=N]` | Vigilancia en primer plano. Intervalo mínimo: 5 s. Ctrl+C para salir. |
| `ltc report` | Informe de diagnóstico en `logs\`, con secretos ocultos. |

## Proxy y Psiphon

| Comando | Descripción |
|---|---|
| `ltc proxy status` | Proxy de Windows, WinHTTP y candidatos. Es configuración, **no** prueba de tráfico. |
| `ltc proxy discover` | Busca Psiphon y sus puertos. |
| `ltc proxy test [--json]` | Prueba real de cada candidato (HTTP y SOCKS5). Esta es la única fuente de "proxy validado". |
| `ltc proxy enable --dry-run` | Muestra el cambio previsto. **Sin `--dry-run` no aplica nada** (no implementado). |
| `ltc proxy disable --dry-run` | Igual, para desactivar. |
| `ltc proxy restore` | Lista los cambios de proxy registrados por LTC. |
| `ltc proxy set-manual --http-proxy <127.0.0.1:p> [--socks-proxy <127.0.0.1:p>]` | Define los endpoints de Psiphon a usar (solo loopback). Se guarda en `data\settings.local.json`. Sustituye la detección por puertos. |
| `ltc proxy clear-manual` | Elimina el proxy manual. |

## Aplicaciones

| Comando | Descripción |
|---|---|
| `ltc apps list` | Lista las aplicaciones definidas y su estado. |
| `ltc apps scan` | Escanea procesos. |
| `ltc apps inspect <id>` | Detalle: categoría, mecanismo, ejecutable, notas. |
| `ltc apps set-path <id> <ruta-exe>` | Indica el ejecutable de una aplicación en `config\applications.local.json`. Comprueba que el archivo exista. |
| `ltc connect <id> [--socks] [--dry-run] [--json]` | Como `launch`, pero con salida JSON estable para agentes (ver [AGENT_MODE.md](AGENT_MODE.md)). |
| `ltc launch <id> [--socks] [--dry-run]` | Lanza la aplicación con variables de proxy. Requiere proxy validado (código 4 si no). `--socks` usa SOCKS5. `--dry-run` no inicia nada. |

Tras lanzar, LTC indica "configuración aplicada, tráfico NO verificado por LTC". Para verificar, use la propia aplicación o un servicio de comprobación.

## WSL, IA y extensiones

| Comando | Descripción |
|---|---|
| `ltc wsl status` | Distribuciones y dirección de Windows vista desde WSL. Solo lectura. |
| `ltc ai providers` | Proveedores configurados (URL base, ruta, si hay clave). |
| `ltc ai test [id]` | Hace una petición GET a la URL base del proveedor (no a endpoints de modelos). Si el proveedor tiene clave guardada, la envía en la cabecera de autenticación **solo a esa URL base**. Con ruta `psiphon` exige proxy validado. |
| `ltc mcp list [--json]` | Servidores MCP registrados (de `config\` y `data\`). |
| `ltc mcp add <id> --transport stdio --command "<cmd> <args>" [--name N]` | Registra un servidor stdio. Queda **desactivado**. |
| `ltc mcp add <id> --transport streamable-http --url <url>` | Registra un servidor HTTP. `http://` solo a localhost; si no, `https://`. |
| `ltc mcp enable <id> --yes` | Activa un servidor. Requiere `--yes`, porque el cliente podrá ejecutarlo. |
| `ltc mcp disable <id>` | Desactiva. |
| `ltc mcp show <id>` | Muestra la configuración guardada. |
| `ltc mcp remove <id>` | Elimina (con copia previa en `backups\`). |
| `ltc plugin list` / `ltc plugin inspect <id>` | Plugins de `plugins\`. Solo lectura y validación. Nunca se ejecutan sin consentimiento. |
| `ltc server list` | Servidores locales de `servers\`. |
| `ltc server new <id> --port <n> --root <carpeta> [--name N]` | Crea un servidor estático. Puerto 1024-65535. Bind fijo a `127.0.0.1`. |
| `ltc server start <id> --yes` | Sirve la carpeta en `http://127.0.0.1:<puerto>/` en primer plano. Ctrl+C para detener. Sin `--yes` solo avisa. |

## Secretos y seguridad

| Comando | Descripción |
|---|---|
| `ltc secret set <nombre>` | Guarda un secreto cifrado con DPAPI (usuario actual). Pide el valor sin mostrarlo. |
| `ltc secret set <nombre> --stdin` | Lee el valor de una línea por stdin, sin preguntas. Para agentes. |
| `ltc secret list` | Solo nombres. |
| `ltc secret delete <nombre>` | Elimina el secreto. |
| `ltc security audit` | Busca secretos en texto plano dentro de LTC_HOME. |
| `ltc security scan [ruta]` | Busca secretos en una ruta. Muestra tipo y ubicación, nunca el valor. |
| `ltc backup [create [etiqueta]]` | Crea una copia de la configuración. |
| `ltc backup list` | Lista copias. |
| `ltc restore <id> [--dry-run]` | Restaura una copia. Antes guarda el estado actual. `--dry-run` solo muestra qué haría. |

## Instalación

| Comando | Descripción |
|---|---|
| `ltc install [--yes]` | Instala en el perfil del usuario. Sin `--yes`, solo muestra el plan. |
| `ltc uninstall [--yes] [--purge]` | Desinstala. `--purge` borra también datos y copias. |

## Agentes

| Comando | Descripción |
|---|---|
| `ltc capabilities --json` | Contrato de la interfaz: comandos disponibles, códigos de salida y garantías. |

## Otros

| Comando | Descripción |
|---|---|
| `ltc version` | Versión. |
| `ltc help` | Ayuda. |
| `ltc` (sin argumentos) | Menú interactivo en consola; en tuberías muestra la ayuda. |

## Variables de entorno

| Variable | Uso |
|---|---|
| `LTC_HOME` | Carpeta de datos (configuración, logs, copias). Por defecto: la carpeta del repositorio, o `%LOCALAPPDATA%\LexairTunnelCommand`. |
| `LTC_INSTALL_DIR` | Carpeta de instalación alternativa (para pruebas). |
