# Guía de uso

Esta guía sigue un orden práctico: primero mirar, luego comprobar, después lanzar.

## 1. Ver el estado

```bat
ltc status
```

Lea la sección de proxy con cuidado. `PROXY HTTP : NO VALIDADO` significa que LTC no ha comprobado ningún proxy, aunque el sistema tenga uno configurado.

## 2. Diagnosticar

```bat
ltc doctor
```

Cada línea tiene un nivel:

- `[ OK  ]`: comprobado y correcto.
- `[AVISO]`: algo que conviene revisar. No bloquea.
- `[ERROR]`: un requisito falla. Por ejemplo, Psiphon no detectado.
- `[INFO ]`: dato informativo.

Para scripts, use `ltc doctor --json` y revise el código de salida.

## 3. Probar Psiphon

1. Abra Psiphon y conéctese.
2. Ejecute:

   ```bat
   ltc proxy discover
   ltc proxy test
   ```

3. Si un candidato aparece como `OK_VERIFIED`, LTC ya tiene un proxy validado. Si no, lea el motivo (`NO_HTTP_RESPONSE`, `PROXY_AUTH_REQUIRED`, etc.) en [PROXY_ROUTING.md](PROXY_ROUTING.md).

## 4. Lanzar una aplicación

```bat
ltc apps list
ltc launch claude-code --dry-run
ltc launch claude-code
```

- `--dry-run` muestra el ejecutable, el mecanismo, los endpoints y las variables que se aplicarían, sin iniciar nada.
- Sin proxy validado, `ltc launch` se niega (código 4). No se lanza en directo en silencio.
- Tras lanzar, verifique el tráfico desde la propia aplicación. LTC no lo comprueba por usted.

## 5. Proveedores de IA

```bat
ltc ai providers
ltc ai test arena
```

- **Arena** (`https://api.arena.ai`) usa la ruta Psiphon según `config\providers.json`.
- **FreeLLMAPI** (`http://127.0.0.1:31415`) es local y usa conexión directa.
- Guarde las claves con `ltc secret set arena-token`. LTC pedirá el valor sin mostrarlo. No mezcle el token de Arena con la clave de FreeLLMAPI.

## 6. Servidores MCP

```bat
ltc mcp add docs --transport stdio --command "npx -y mi-servidor" --name "Docs"
ltc mcp show docs
ltc mcp enable docs --yes
ltc mcp disable docs
```

Un servidor recién añadido queda **desactivado**. LTC no lo ejecuta: solo guarda la configuración. Activarlo permite que su cliente lo ejecute, por eso exige `--yes`.

## 7. Servidores locales

```bat
ltc server new sitio --port 8765 --root C:\ruta\a\carpeta --name "Mi sitio"
ltc server start sitio --yes
```

Se sirve en `http://127.0.0.1:8765/`. Solo es accesible desde su equipo. Ctrl+C lo detiene.

## 8. Copias de seguridad

```bat
ltc backup create antes-de-cambiar
ltc backup list
ltc restore <id> --dry-run
ltc restore <id>
```

Antes de restaurar, LTC guarda el estado actual para poder volver atrás.

## 9. Seguridad

```bat
ltc security audit
ltc report
```

`ltc report` genera un informe con los secretos ocultos. Aun así, revíselo antes de compartirlo.

## 10. Menú interactivo

Ejecute `ltc` sin argumentos en una consola para abrir el menú. En una tubería o tarea programada muestra la ayuda.

## Problemas frecuentes

| Síntoma | Qué hacer |
|---|---|
| `PSIPHON: NO DETECTADO` | Abra Psiphon, conéctese y repita `ltc proxy discover`. |
| `NO_HTTP_RESPONSE` en un candidato | El puerto no es HTTP. Pruebe el candidato SOCKS5 con `--socks`. |
| `PROXY_AUTH_REQUIRED` (407) | Ese proxy exige usuario y contraseña. LTC no los gestiona en esta versión. |
| La app ya estaba abierta | Ciérrela y vuélvala a abrir desde `ltc launch`. |
| `ltc` no se reconoce tras instalar | Abra una terminal nueva. |
