# Catálogo de mejoras — LTC como consola de comandos para Windows

Estado de partida (verificado en tu equipo): la app detecta Psiphon (`psiphon3.exe`, `psiphon-tunnel-core.exe`),
encuentra el SOCKS5 en 127.0.0.1:1086, lista adaptadores y la ruta por defecto. **No hay túnel activo.**
Este catálogo describe la siguiente generación: una consola nativa de Windows. El módulo de túnel queda como
un comando más, no como la pantalla principal.

Leyenda de viabilidad: **A** = viable con tecnología ya madura; **B** = viable con trabajo considerable;
**C** = limitado por naturaleza (heurístico o dependiente de terceros).

---

## 1. Núcleo de terminal (lo que hace que sea "de verdad")

| # | Mejora | Detalle técnico | Viabilidad |
|---|---|---|---|
| 1.1 | Terminal real con ConPTY | Ejecutar cmd, PowerShell 5.1/7, WSL y Git Bash dentro de un pseudo-terminal ConPTY (API de Windows 10 1809+). Crate `portable-pty` o llamadas directas a `CreatePseudoConsole`. | A |
| 1.2 | Render de terminal | `xterm.js` en la ventana (WebView2 de Tauri). Soporta colores, cursor, selección, scrollback, Unicode. | A |
| 1.3 | Secuencias ANSI y VT | Activar VT en consola (`ENABLE_VIRTUAL_TERMINAL_PROCESSING`) y tratar códigos de color, cursor y título. | A |
| 1.4 | Varias sesiones | Pestañas y paneles divididos, cada uno con su shell. Cerrar pestaña = matar el árbol de procesos (Job Object). | A |
| 1.5 | Job Objects | Agrupar procesos hijos en un Job Object para que al cerrar nada quede huérfano. | A |
| 1.6 | Historial persistente | SQLite local (`%LOCALAPPDATA%\LTC\history.db`) con directorio, código de salida, duración y marca de tiempo. Búsqueda `Ctrl+R`. | A |
| 1.7 | Redirección y pipes | `|`, `>`, `>>`, `2>&1` nativos para comandos internos de LTC; para externos, delegar al shell. | B |
| 1.8 | Variables de entorno por sesión | Editor de variables con vista de PATH y resolución de rutas duplicadas. Sin escribir en HKCU sin confirmación. | A |
| 1.9 | Alias y funciones | Archivo `ltc-aliases.toml` versionable, sin ejecutar código arbitrario al cargar. | A |
| 1.10 | Modo JSON en todo | Cada comando interno con `--json` (ya existe en la línea PowerShell) para agentes y scripts. | A |

## 2. Autocompletado y ayuda (el "autocorrector")

| # | Mejora | Detalle técnico | Viabilidad |
|---|---|---|---|
| 2.1 | Autocompletado en vivo | Sugerencias mientras escribes, con fuzzy matching (similitud por subsecuencia). | A |
| 2.2 | Autocorrector de errores | Si un comando no existe, sugerir el más cercano por distancia de Damerau-Levenshtein sobre el catálogo y el PATH (`gti` → `git`). Pedir confirmación antes de ejecutar la corrección. | A |
| 2.3 | Catálogo de comandos | Base de datos de comandos internos + externos conocidos (git, winget, npm, docker, wsl, netsh, etc.) con flags y ejemplos. Se alimenta de `--help` real. | B |
| 2.4 | Ayuda contextual | Al escribir un flag, mostrar su descripción (parseo de `--help` y de un catálogo curado). | B |
| 2.5 | Completado de rutas | Tabulador para rutas, con filtros por tipo (ejecutable, carpeta). | A |
| 2.6 | Completado de argumentos por herramienta | Plugins de completado (ver §9) para git, winget, npm, etc. | B |
| 2.7 | Historial predictivo | Sugerir el comando más usado en ese directorio y a esa hora. | B |
| 2.8 | Explicar un comando | Modo "¿qué hace esto?": desglosa el comando en partes, sin ejecutarlo. Ayuda a revisar antes de ejecutar. | B |

Nota: el autocorrector es heurístico. Siempre pedirá confirmación; nunca reescribe y ejecuta solo.

## 3. Pegar código y detectar lenguaje

| # | Mejora | Detalle técnico | Viabilidad |
|---|---|---|---|
| 3.1 | Detectar lenguaje al pegar | Heurística en capas: extensión sugerida, shebang (`#!`), palabras clave y puntuación; luego un clasificador ligero local. Mostrar "Parece Python (72 %)". | B |
| 3.2 | Resaltado de sintaxis | `Shiki` o `highlight.js` en el panel de código pegado. | A |
| 3.3 | Guardar pegado como archivo | Pegar bloque → "Guardar como…" con extensión detectada, en carpeta elegida. | A |
| 3.4 | Ejecutar código pegado | Pegar → elegir intérprete detectado → ejecución en sandbox de carpeta temporal, con confirmación obligatoria y límite de tiempo. | B |
| 3.5 | Detección de intérprete instalado | Buscar `python`, `node`, `dotnet`, `pwsh`, `cargo`, etc. en PATH y en rutas típicas de winget. | A |
| 3.6 | Pedir instalación de lo necesario | Si falta un intérprete, proponer el comando `winget install ...` y pedir confirmación. Ver §4. | A |
| 3.7 | Detección de lenguajes en un proyecto | Contar extensiones y archivos de manifiesto (`package.json`, `Cargo.toml`, `pyproject.toml`). | A |

Límite honesto: la detección por contenido nunca es exacta para fragmentos cortos. Se muestra la confianza.

## 4. Ejecutar archivos y dependencias

| # | Mejora | Detalle técnico | Viabilidad |
|---|---|---|---|
| 4.1 | Arrastrar y soltar para ejecutar | Soltar un archivo en la consola escribe su ruta entre comillas; con Enter lo ejecuta con el manejador adecuado (`.ps1`→pwsh, `.py`→python, `.exe`→directo). | A |
| 4.2 | Confirmación antes de ejecutar | Para archivos nuevos o no firmados: diálogo con ruta, hash SHA-256, tamaño y tipo. Recordar la decisión por hash, no por nombre. | A |
| 4.3 | Verificación de firma | `Get-AuthenticodeSignature` para `.exe`, `.ps1`, `.dll`; mostrar firmante. | A |
| 4.4 | Análisis previo de scripts | Marcar comandos peligrosos en `.ps1`/`.bat` (`Invoke-WebRequest | iex`, `del /s`, `reg add`, `Set-ExecutionPolicy`). Solo aviso, no bloqueo. | B |
| 4.5 | Instalación con winget | `winget install --id <id> --exact`, con lista de paquetes aprobados por el usuario y resultado mostrado. | A |
| 4.6 | Descargas verificadas | Cualquier descarga exige URL fija, SHA-256 declarado y registro en el diario. Sin descargas silenciosas. | A |
| 4.7 | Entornos aislados | Crear `venv`/`node_modules` por proyecto con comandos explícitos; no tocar el Python global. | B |
| 4.8 | Lanzar como administrador | Elevación solo para el comando que lo pide, mediante UAC; la consola normal sigue sin privilegios. | A |

Restricción permanente: nada descargado se ejecuta sin consentimiento explícito del usuario.

## 5. Integración profunda con Windows

| # | Mejora | Detalle técnico | Viabilidad |
|---|---|---|---|
| 5.1 | Menú contextual "Abrir aquí con LTC" | Entrada en el clic derecho de carpetas (HKCU, sin admin). Se muestra en la lista de cambios y se puede revertir con un comando. | A |
| 5.2 | Perfil de Windows Terminal | Generar fragmento JSON para `settings.json` de Windows Terminal (no editar el archivo sin copia). | A |
| 5.3 | Registro de manejadores | Asociar `.ltc` (scripts de LTC) mediante registro HKCU reversible. | A |
| 5.4 | Notificaciones | Notificaciones de Windows al terminar procesos largos (WinRT toast). | A |
| 5.5 | Credenciales | Secretos en DPAPI o Administrador de credenciales; nunca en texto plano. Ya es requisito del proyecto. | A |
| 5.6 | Servicios y tareas | Ver y gestionar servicios (`sc`, `Get-Service`) y tareas programadas con confirmación. | B |
| 5.7 | Registro de eventos | Escribir en el Visor de eventos de Windows (fuente propia) además del log local. | B |
| 5.8 | Integración WSL | Lanzar distribuciones WSL, ver puente de red y puertos reenviados. Ya hay análisis previo en el proyecto. | B |
| 5.9 | Arranque con sesión | Opción de iniciar al entrar en Windows (entrada HKCU\Run), desactivable. | A |
| 5.10 | Accesos y atajos | Atajo global, anclaje a la barra de tareas y "Enviar a" en el explorador. | A |

## 6. Diseño visual

| # | Mejora | Detalle | Viabilidad |
|---|---|---|---|
| 6.1 | Aspecto de terminal, no de panel | Fondo de consola, fuente monoespaciada (Cascadia Mono, incluida en Windows 11), cursor configurable. | A |
| 6.2 | Temas | Oscuro, claro y alto contraste; importar temas de Windows Terminal (JSON). | A |
| 6.3 | Material de Windows 11 | Mica o acrílico en la barra de título (solo Windows 11; fallback sólido en Windows 10). | B |
| 6.4 | Panel de sugerencias | Lista flotante bajo el cursor, con teclado y ratón, sin tapar el texto. | A |
| 6.5 | Barra de estado | Directorio, rama de git, código de salida del último comando, duración, usuario y elevación. | A |
| 6.6 | Bloques de comando | Cada comando y su salida como bloque plegable, con copiar y repetir. | B |
| 6.7 | Accesibilidad | Lector de pantalla (UI Automation), contraste WCAG AA, escala de texto del sistema, sin dependencia solo del color. | B |
| 6.8 | Idioma | Interfaz en español e inglés; la salida de herramientas no se traduce. | A |
| 6.9 | Modo compacto y de presentación | Ocultar barras, fuente grande para demos. | A |

## 7. Mecánica, rendimiento y robustez

| # | Mejora | Detalle | Viabilidad |
|---|---|---|---|
| 7.1 | Arranque rápido | Medir arranque en frío; objetivo: ventana visible en menos de 1 s. | A |
| 7.2 | Salida en streaming | Mostrar salida mientras llega, sin esperar al final; límite de scrollback con paginación. | A |
| 7.3 | Cancelar | Ctrl+C envía el evento correcto al árbol de procesos (Job Object). | A |
| 7.4 | Recuperación | Si la app se cierra a mitad de un cambio, el diario de cambios permite deshacer (ya existe en el núcleo). | A |
| 7.5 | Actualizaciones | Comprobar versión firmada y hash antes de instalar; nunca instalar sin confirmación. | B |
| 7.6 | Registro con rotación | Límite de tamaño y rotación de `desktop.log`. | A |
| 7.7 | Telemetría | Ninguna por defecto. Si existiera, opt-in y sin secretos. | A |

## 8. Agentes y servidor MCP

| # | Mejora | Detalle | Viabilidad |
|---|---|---|---|
| 8.1 | Modo agente | Todo comando con `--json` y códigos de salida estables. | A |
| 8.2 | Servidor MCP | `ltc-mcp.exe` ya existe (solo lectura). Ampliar con herramientas de ejecución **solo** tras confirmación humana. | B |
| 8.3 | Permisos por herramienta | Cada herramienta MCP declara si es de lectura o escritura; las de escritura piden confirmación en la consola. | A |
| 8.4 | Auditoría | Cada acción de un agente queda registrada con agente, comando y resultado. | A |

## 9. Extensiones y plugins

| # | Mejora | Detalle | Viabilidad |
|---|---|---|---|
| 9.1 | Plugins de comandos | Carpeta de plugins con manifiesto (`plugin.toml`), hash y permisos declarados. Desactivados hasta consentimiento. | B |
| 9.2 | Plugins de completado | Ver 2.6. | B |
| 9.3 | Catálogo de plugins | Lista curada y firmada; sin instalación desde URLs arbitrarias. | B |

## 10. Seguridad y privacidad

| # | Mejora | Detalle | Viabilidad |
|---|---|---|---|
| 10.1 | Sin puertos abiertos por defecto | Cualquier servidor local en 127.0.0.1 y bajo demanda. | A |
| 10.2 | Redacción de secretos | Filtro en log e historial para tokens conocidos (ya existe) y patrones genéricos. | A |
| 10.3 | Modelo de amenazas | Documento `SECURITY.md` actualizado: qué protege y qué no (un equipo comprometido no queda protegido). | A |
| 10.4 | Cambios reversibles | Todo cambio de sistema pasa por el diario y tiene su deshacer. | A |
| 10.5 | Revisión de terceros | Auditoría externa antes de publicar una versión 1.0. | — |

## 11. Calidad, pruebas y publicación

| # | Mejora | Detalle | Viabilidad |
|---|---|---|---|
| 11.1 | Pruebas en Windows en CI | Ya existe el flujo `desktop-windows`. Ampliar con pruebas de ConPTY y de arrastrar/soltar simulado. | A |
| 11.2 | Pruebas de interfaz | Capturas automáticas por escenario (ya existe), y comparación contra referencias. | B |
| 11.3 | Pruebas de detección con Psiphon | Escenario con Psiphon real: solo manual, con informe `--discover`. | — |
| 11.4 | Firma de código | Certificado de firma de código para el `.exe` (reduce avisos de SmartScreen). Coste y trámite a decidir. | B |
| 11.5 | Instalador | MSI o MSIX con desinstalación limpia y restauración de cambios de registro. | B |

## 12. Documentación

| # | Mejora | Detalle | Viabilidad |
|---|---|---|---|
| 12.1 | Manual de usuario | Guía visual con capturas reales del CI. | A |
| 12.2 | Guía del código | Mapa de módulos y decisiones (ya hay `docs/DESKTOP.md`). | A |
| 12.3 | Guía de plugins | Cómo crear un plugin, con ejemplo. | B |

---

## Fases propuestas

1. **Fase A — Terminal real:** ConPTY, xterm.js, una sesión, historial y cancelación (§1, §6.1, §7.3).
2. **Fase B — Inteligencia:** autocompletado, autocorrector, catálogo y explicación de comandos (§2).
3. **Fase C — Archivos y código:** arrastrar y soltar, detección de lenguaje, verificación de firma, dependencias con consentimiento (§3, §4).
4. **Fase D — Windows profundo:** menú contextual, perfil de Windows Terminal, notificaciones (§5).
5. **Fase E — Túnel como comando:** `ltc tunnel` integrado con el motor Wintun, solo tras la prueba controlada (§5, núcleo actual).
6. **Fase F — Plugins, agentes y publicación.**

Criterio de aceptación de cada fase: pruebas en CI y prueba manual en el equipo del usuario. Ninguna fase se da
por terminada sin ambas.

## Preguntas abiertas

- ¿Mantenemos el nombre LTC o uno nuevo para la consola?
- ¿Prioridad: primero la terminal (Fase A) o primero la detección de código y arrastrar/soltar?
- ¿Aceptas que el menú contextual y el perfil de Windows Terminal modifiquen el registro de usuario (HKCU), con opción de revertir?
