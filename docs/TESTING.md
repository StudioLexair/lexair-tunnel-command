# Pruebas

## Suite

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tests\run-tests.ps1
```

La suite no usa Pester ni dependencias externas. Usa una carpeta temporal para `LTC_HOME`, aísla `config\settings.json` (lo restaura al final) y sustituye las lecturas de proxy de Windows para no depender del equipo.

Cubre: utilidades, clasificación de HTTP y Psiphon, parseo de netstat, variables de entorno, proxies falsos, secretos, copias, plugins, auditoría, enrutamiento de comandos, doctor, MCP, servidores locales, instalación (simulación) y el build de `dist\ltc.ps1`.

Código de salida: 0 si todo pasa, 1 si alguna comprobación falla.

## Proxies falsos

`tests\FakeProxy.ps1` abre un proxy en `127.0.0.1` con modos:

| Modo | Comportamiento |
|---|---|
| `http-204` / `http-200` | Responde como proxy HTTP correcto. |
| `http-401` / `http-403` / `http-407` | Respuestas de rechazo. |
| `http-silent` | No responde. |
| `http-garbage` | Responde algo que no es HTTP. |
| `socks-204` / `socks-auth` / `socks-refused` | Comportamientos SOCKS5. |

## Resultados registrados

| Fecha | Entorno | Resultado |
|---|---|---|
| 2026-12-21 | PowerShell 7.4.6 en Linux (sandbox) | 98 correctas, 0 fallidas, 1 omitida (DPAPI, solo Windows) |

## Lo que NO está probado

- **Windows PowerShell 5.1** y **Windows** en general: no se ha ejecutado la suite en Windows en esta versión.
- DPAPI (`ltc secret`), registro de Windows, WinHTTP, PATH de usuario (`ltc install --yes`), `netsh`.
- Tráfico real de aplicaciones a través de Psiphon. Sin esta prueba, ninguna aplicación pasa a `mechanismVerified = true`.
- Psiphon real. Las pruebas usan proxies falsos en loopback.

Estas pruebas requieren un equipo Windows con Psiphon instalado. Cuando se ejecuten, añada aquí el resultado con fecha y entorno.

## Build

```powershell
pwsh -NoProfile -File build\build.ps1
```

Genera `dist\ltc.ps1` y su hash SHA256. La suite comprueba que el archivo contiene los módulos y la configuración incrustada y que no contiene tokens.
