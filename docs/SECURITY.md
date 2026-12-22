# Seguridad

## Modelo de amenazas

LTC corre con los privilegios del usuario y tiene acceso a su configuración de red, sus aplicaciones y sus claves de IA. Por eso sigue estas reglas:

- **Sin administrador.** No se pide elevación. Ninguna función necesita privilegios.
- **Sin secretos en texto plano.** Las claves se guardan con **DPAPI** (`ltc secret set`), ligadas al usuario de Windows. Solo se guardan los nombres en listados.
- **Entrada de claves sin prompt para agentes.** `ltc secret set <nombre> --stdin` lee una línea por stdin. El valor no se escribe en logs ni en la salida, pero sí existe en memoria durante un instante; el agente debe leerlo de su propio almacén, no de un archivo sin proteger.
- **Sin impresión de claves.** Ningún comando muestra valores. Los logs y los informes pasan por un filtro (`Hide-LtcSecrets`) que oculta cabeceras `Authorization`, tokens de GitHub (`gh*_`, `github_pat_`) y tokens de Cloudflare.
- **Envío de claves acotado.** `ltc ai test` envía la clave de un proveedor solo a su URL base configurada, nunca a otros hosts.
- **Sin mezcla de credenciales.** El token de Arena y la clave de FreeLLMAPI tienen nombres distintos y no se reutilizan.
- **Sin puertos públicos.** Los servidores locales solo aceptan `127.0.0.1`. La validación lo impide aunque se edite el archivo de definición.
- **Sin ejecución silenciosa.** Activar un servidor MCP o arrancar un servidor local exige `--yes`. Los plugins se leen y validan, pero no se ejecutan.
- **Sin cambios de red a ciegas.** `proxy enable|disable` solo simulan. Cualquier cambio futuro requerirá copia previa y confirmación.

## Auditoría

```bat
ltc security audit
ltc security scan <ruta>
```

Buscan patrones de secretos en texto plano dentro de LTC_HOME o en una ruta. Muestran el tipo y el archivo, nunca el valor.

## Copias y restauración

- `ltc backup create` guarda la configuración en `backups\`.
- `ltc restore <id>` guarda primero el estado actual; `--dry-run` solo lista.
- Las copias pueden contener rutas personales. No las publique.

## Qué no protege LTC

- Un equipo comprometido puede leer los secretos del mismo usuario (DPAPI protege frente a otros usuarios y frente a copiar el archivo a otra máquina, no frente a código que corra como usted).
- La clasificación de mecanismos de las aplicaciones es una hipótesis hasta que se verifique.
- LTC no audita el contenido de Psiphon, de los servidores MCP ni de los plugins.

## Notificar un problema

Abra un issue en el repositorio sin incluir secretos. Si el problema puede exponer credenciales, póngase en contacto con el mantenedor por un canal privado.
