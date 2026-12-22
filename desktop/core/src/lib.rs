//! Nucleo de LTC (sin GUI). Compila y se prueba en Linux y Windows.
//! - settings: valores por defecto y validacion de endpoints locales.
//! - discover: deteccion de Psiphon (procesos, puertos) y de la red (adaptadores, ruta). Solo lectura.
//! - probe: comprobacion real de un proxy SOCKS5 (handshake), sin afirmar trafico.
//! - state: maquina de estados del tunel.
//! - log: registro de eventos con marca de tiempo y redaccion de secretos.
//! - mcp: servidor MCP minimo por stdio (solo lectura).
//! - journal: diario de cambios de red para poder deshacerlos (escritura anticipada).
//! - plan: plan de rutas (solo texto; no se ejecuta aqui).
//! - engine: contrato del motor de tunel. El motor real aun no existe (fase 2).

pub mod discover;
pub mod engine;
pub mod journal;
pub mod log;
pub mod mcp;
pub mod plan;
pub mod probe;
pub mod settings;
pub mod state;
