# Servidor MCP de LTC (para agentes)

`ltc-mcp.exe` es un servidor MCP por **stdio** (JSON-RPC, una línea por mensaje).
Es **solo lectura**: no cambia rutas, DNS, proxies ni archivos, y no abre puertos de red.

## Conectar un agente (Claude Code)

Tras compilar (o descargar el artefacto de CI), ejecuta una vez:

    claude mcp add ltc -- "C:\ruta\a\ltc-mcp.exe"

Otros agentes que admiten MCP por stdio: usa la misma ruta como comando, sin argumentos.

## Herramientas

| Nombre | Qué hace |
|---|---|
| `ltc_status` | Versión, motor de túnel (pendiente) y `tunnel_active: false` siempre. |
| `ltc_discover` | Procesos de Psiphon, puertos SOCKS5 en 127.0.0.1, adaptadores y ruta por defecto. |
| `ltc_probe_socks` | Handshake SOCKS5 en `127.0.0.1:<port>`. No envía tráfico de apps. |
| `ltc_plan_tunnel` | Muestra los comandos de ruta/DNS previstos. **No los ejecuta.** |

## Garantías

- Un SOCKS5 que responde no demuestra que el equipo esté tunelizado.
- Las entradas se validan (puerto 1–65535, IPv4, nombre de adaptador con caracteres seguros).
- Nada se guarda en disco ni se registran secretos.

## Prueba manual

    echo {"jsonrpc":"2.0","id":1,"method":"initialize","params":{}} | ltc-mcp.exe
