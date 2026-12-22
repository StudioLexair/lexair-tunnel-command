# Modo agente

LTC puede configurarse y usarse sin intervención humana. Un agente (un script, un asistente de IA con acceso a la consola, o un proceso programado) trabaja con comandos no interactivos, recibe JSON por stdout y usa los códigos de salida para decidir.

## Contrato

- **Sin preguntas.** Ningún comando del flujo de agente pide datos por consola. (El menú interactivo solo aparece al ejecutar `ltc` sin argumentos en una consola.)
- **stdout = JSON.** Con `--json`, stdout contiene solo JSON. Los mensajes van a stderr.
- **Códigos de salida estables.** 0 correcto, 1 error, 2 uso, 3 Psiphon no detectado, 4 proxy no validado, 5 autenticación requerida, 6 no implementado, 7 cancelado.
- **Descubrimiento.** `ltc capabilities --json` devuelve los comandos, los códigos y las garantías de la versión instalada.

## Flujo completo

```sh
# 1. Descubrir la interfaz
ltc capabilities --json

# 2. Configurar (sin prompts)
ltc proxy set-manual --http-proxy 127.0.0.1:1087 --socks-proxy 127.0.0.1:1086
ltc apps set-path claude-code "C:\ruta\al\claude.exe"
echo "$ARENA_TOKEN" | ltc secret set arena-token --stdin

# 3. Validar el proxy
ltc proxy test --json

# 4. Conectar
ltc connect claude-code --dry-run --json
ltc connect claude-code --json
```

Ejemplo de respuesta de `connect --json` (los valores y la lista exacta de variables dependen de los endpoints validados):

```json
{
  "schemaVersion": 1,
  "command": "connect",
  "app": "claude-code",
  "status": "LAUNCHED",
  "exitCode": 0,
  "dryRun": false,
  "pid": 12345,
  "proxy": { "http": "127.0.0.1:1087", "socks": null },
  "envNames": ["HTTP_PROXY", "HTTPS_PROXY", "NO_PROXY"],
  "trafficVerified": false,
  "note": "Configuracion aplicada al proceso. LTC no verifica el trafico de la aplicacion; compruebelo desde la propia app."
}
```

Estados posibles de `status`: `DRY_RUN`, `LAUNCHED`, `PROXY_NOT_VERIFIED`, `SOCKS_NOT_VERIFIED`, `ERROR`.

## Lo que el agente puede hacer

- Definir el proxy manual de Psiphon, solo en 127.0.0.1 o localhost.
- Indicar el ejecutable de una aplicación.
- Validar proxies y leer el resultado en JSON.
- Lanzar una aplicación con variables de proxy, solo si hay un proxy validado.
- Guardar secretos por stdin (DPAPI).

## Lo que el agente no puede hacer

- Cambiar el proxy del sistema, WinHTTP o el registro: `ltc proxy enable|disable` solo simulan (`--dry-run`).
- Lanzar sin proxy validado: devuelve código 4 y no arranca nada.
- Apuntar el proxy a una dirección remota.
- Activar servidores MCP o arrancar servidores locales sin `--yes`.
- Afirmar que una aplicación está tunelizada: `trafficVerified` es siempre `false`.

## Límites actuales

- Verificado solo en Linux con proxies falsos (ver docs/TESTING.md). Psiphon real, DPAPI y las rutas de Windows no se han probado todavía en un equipo Windows.
- Si la aplicación ya estaba abierta, debe reiniciarse para recibir las variables.
