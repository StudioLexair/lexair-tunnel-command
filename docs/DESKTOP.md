# LTC Desktop: arquitectura y estado

LTC Desktop es la aplicación de Windows que el usuario abre con doble clic. Es un `.exe` nativo hecho con **Rust** y **Tauri** (ventana de WebView2 del propio Windows). Se compila en GitHub Actions. Pide permisos de **administrador** al abrirse (UAC).

> Estado actual (versión 0.3.0): fase 1. La ventana, el manifiesto de administrador, la comprobación de Psiphon y el registro funcionan. **El túnel de todo el equipo todavía no está implementado.** Activarlo hoy devuelve un error explícito y no cambia ninguna ruta.

## Decisiones

- **Túnel de todo el equipo con adaptador virtual (Wintun).** Es el único modo que captura todo el tráfico, incluido el de apps que ignoran el proxy de Windows. Requiere un driver. Esto anula la restricción original de la especificación ("sin drivers ni código de kernel"), según tu decisión explícita.
- **Interfaz con Tauri.** Ventana nativa del sistema, con la interfaz en HTML/CSS/JS. La lógica está en Rust.
- **Administrador siempre.** El manifiesto `requireAdministrator` se incrusta en el `.exe`. El pipeline comprueba que está presente.
- **Primer agente: Claude Code.** El soporte para cualquier agente vendrá por una interfaz común (ver docs/AGENT_MODE.md).

## Mapa del código

```
desktop/
├── core/                      Rust puro (ltc-core). Compila y prueba en Linux y Windows.
│   └── src/
│       ├── settings.rs        Puertos de referencia (Psiphon SOCKS5 1086, HTTP 1087). Solo loopback.
│       ├── probe.rs           Handshake SOCKS5 real (versión 5, sin autenticación). Clasifica la respuesta.
│       ├── state.rs           Estados: Idle, PsiphonReady, Active, Error. "Active" solo con motor real.
│       ├── log.rs             Registro con marca de tiempo. Redacta tokens antes de escribir.
│       ├── plan.rs            Plan de rutas (solo texto): excepción para Psiphon, 0/1 + 128/1, DNS.
│       └── engine.rs          Contrato del motor de túnel. PendingEngine siempre devuelve error.
├── app/
│   ├── ui/index.html          Interfaz: estado, botones, registro, permisos.
│   └── src-tauri/
│       ├── src/main.rs        Comandos: status, probe_psiphon, set_tunnel. Une UI y core.
│       ├── build.rs           Incrusta app.manifest (administrador) en el .exe.
│       ├── app.manifest       requireAdministrator + DPI + controles comunes.
│       ├── tauri.conf.json    Ventana, identificador, carpeta de interfaz.
│       └── icons/             Icono generado (icon.ico, icon.png).
└── ci/capture.ps1             Lanza el .exe, espera la ventana, captura y comprueba que no está en blanco.
```

Flujo de comandos: la UI llama a `invoke('probe_psiphon')`. Rust valida el endpoint (solo loopback), hace el handshake SOCKS5 y devuelve el estado. Cada evento se escribe en `%LOCALAPPDATA%\LexairTunnelCommand\logs\desktop.log`.

## Qué significa cada estado

| Estado | Significado | Qué NO significa |
|---|---|---|
| Inactivo | Nada en marcha. | |
| Psiphon listo | El puerto responde como SOCKS5. | Que el equipo esté tunelizado. |
| Tunel activo | Reservado: solo cuando el motor confirme rutas y DNS. | (hoy no se alcanza) |
| Error | Mensaje explicativo. | |

## Lo probado

- `desktop/core`: 12 pruebas unitarias (SOCKS5 con servidores reales en loopback, clasificación, redacción de tokens, plan de rutas, motor pendiente). Ejecutadas en Linux: **12/12 OK**.
- `desktop/app`: **sin compilar todavía en este sandbox**. Se compila en GitHub Actions (`windows-latest`). El resultado del workflow `desktop-windows` es el que cuenta.

## Lo que falta (fase 2: túnel real)

1. Detectar la puerta de enlace física y el adaptador, y construir el `TunnelPlan` real.
2. Motor: adaptador Wintun, pila TCP/IP en espacio de usuario que reenvía a SOCKS5 de Psiphon, DNS del adaptador.
3. Aplicar y revertir rutas con copia previa y confirmación. Restaurar siempre al salir, incluso si la app se cierra.
4. Pruebas en un Windows real con Psiphon. CI no puede probar tráfico real.

## Sobre "se corta al cambiar de ventana"

No puedo reproducirlo aquí. Causas posibles que hay que comprobar con el registro: que Psiphon cierre o cambie de puerto, que la sesión del agente se pause por inactividad, o que cambie la red al suspender el equipo. El registro de LTC Desktop guarda estos eventos con marca de tiempo para cotejarlos.

## Estado del motor de túnel (Wintun) — fase 2 en curso

Autorizado por el usuario: construir el motor. **No está activo.** Ninguna ruta ni DNS se cambia todavía.

Hecho:
- `core/src/journal.rs`: diario de cambios con escritura anticipada. Cada cambio se registra con cómo deshacerlo antes de ejecutarse; al deshacer se ejecutan todos los pasos en orden inverso. DNS: se restauran los servidores anteriores o DHCP.
- Pruebas en Linux y en windows-latest (CI).

Pendiente (no hecho):
- Carga de `wintun.dll` y creación del adaptador (requiere verificar la versión y la licencia de Wintun).
- Reenvío de paquetes del adaptador a SOCKS5 de Psiphon (pila TCP/IP en espacio de usuario, DNS).
- Prueba controlada en un equipo real con copia de seguridad de la red y restauración automática.

Hasta que esto esté probado en el equipo del usuario, la app no debe afirmar que el tráfico pasa por Psiphon.
