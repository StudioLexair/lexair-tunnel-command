# Enrutamiento de proxy

Este documento explica cómo LTC encuentra Psiphon, cómo prueba los proxies y qué significa cada estado. Es importante leerlo antes de confiar en un resultado.

## Tres niveles de certeza

1. **Configuración aplicada**: un valor está escrito en el sistema (proxy de Windows, WinHTTP o variables de entorno). Lo muestra `ltc proxy status`. **No prueba nada sobre el tráfico.**
2. **Proxy validado**: LTC se conectó al proxy y obtuvo una respuesta real del destino de comprobación a través de él. Lo muestra `ltc proxy test`.
3. **Tráfico verificado**: se ha comprobado la salida de una aplicación concreta a través del proxy. **LTC no hace esta comprobación automáticamente para ninguna aplicación.**

Ninguna salida de LTC debe leerse como "la app está tunelizada" sin un nivel 3.

## Detección de Psiphon

- Psiphon no tiene un puerto fijo. LTC busca candidatos en los puertos de referencia y en los que aparecen en procesos y conexiones en escucha de `127.0.0.1`.
- Los valores de referencia son: **HTTP 1087** y **SOCKS5 1086**. Son ejemplos de pista, no supuestos fijos.
- Cada candidato se marca como "candidato" hasta que `ltc proxy test` lo valida.
- Sin Psiphon detectado, `ltc status` muestra `PSIPHON: NO DETECTADO` y `ltc doctor` da un ERROR de Psiphon y un AVISO de proxy no validado.

## Prueba de cada candidato

`ltc proxy test` hace lo siguiente para cada candidato:

- **HTTP**: envía un CONNECT (y una petición) a un destino de comprobación. Clasifica la respuesta:
  - `OK_VERIFIED`: se recibió el 204 esperado a través del proxy.
  - `NO_HTTP_RESPONSE`: el puerto responde, pero no habla HTTP.
  - `NO_RESPONSE`: no hay respuesta.
  - `PROXY_AUTH_REQUIRED` (407): el proxy exige autenticación. LTC no la gestiona; código de salida 5.
  - Otros códigos de error HTTP se muestran tal cual.
- **SOCKS5**: negociación de método y CONNECT. Clasifica en `OK_VERIFIED`, `SOCKS_CONNECTION_REFUSED`, `SOCKS_AUTH_REQUIRED` y otros.

Se usa solo un proxy validado con salida comprobada. Si ninguno lo está, `ltc launch` se niega a arrancar (código 4).

## Modo AUTO

Si el candidato responde como HTTP, prevalece la prueba HTTP. Solo se usa el resultado SOCKS5 si el puerto habla SOCKS5, aunque sea para rechazar. Esto evita confundir un puerto HTTP con un SOCKS5.

## Variables de entorno de las aplicaciones

Al lanzar una aplicación con proxy validado, LTC define en su proceso (no de forma permanente):

- `HTTP_PROXY`, `HTTPS_PROXY`, `ALL_PROXY` (con el endpoint validado; para SOCKS5 con `--socks`).
- `NO_PROXY` con `localhost`, `127.0.0.1` y la configuración de `localBypass` de `config\settings.json`.

Muchas aplicaciones no respetan estas variables. Por eso cada aplicación tiene un mecanismo declarado en `config\applications.json`:

| Mecanismo | Significado |
|---|---|
| `ENV_PROXY` | Usa variables de entorno. Depende de la aplicación y de su versión. |
| `NATIVE_PROXY` | Usa la configuración de proxy de Windows. Hay que comprobarlo en la app. |
| `UNKNOWN` | No se sabe. |

**Todas las aplicaciones de la versión 0.1.0 tienen `mechanismVerified = false`.** LTC lo indica al lanzarlas: "configuración aplicada, tráfico NO verificado por LTC".

Las variables se aplican al proceso que lanza LTC. Las aplicaciones ya abiertas no las reciben: deben reiniciarse. LTC no cierra aplicaciones.

## Proxy de Windows, WinHTTP y WSL

- `ltc proxy enable|disable` solo simulan (`--dry-run`) en esta versión. No cambian el proxy de Windows, WinHTTP ni el registro.
- `ltc proxy restore` solo lista cambios previos registrados por LTC. No hay cambios que restaurar en una instalación nueva.
- WSL2: `ltc wsl status` lee la dirección de Windows vista desde WSL (la puerta de enlace de la distribución) y las distribuciones instaladas. El puente de referencia es `172.23.240.1:1088`, pero la dirección se detecta cada vez, no se fija.

## Lo que LTC no hace

- No cambia configuraciones de red, de Claude (`.claude\settings.json`), de FreeLLMAPI, de Arena ni de WSL sin copia de seguridad y autorización explícita.
- No abre puertos públicos. Los servidores locales escuchan solo en `127.0.0.1`.
- No usa conexiones directas en silencio cuando se pide Psiphon: si Psiphon no está, lo dice.
- No instala ni ejecuta drivers, ni código de kernel, ni plugins, ni servidores MCP sin consentimiento.
