//! Estados del tunel. La interfaz muestra estos estados; nunca "activo" sin motor real.
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(tag = "kind", content = "detail")]
pub enum TunnelState {
    /// Nada en marcha.
    Idle,
    /// Psiphon responde como SOCKS5 en el puerto indicado. Aun no hay tunel.
    PsiphonReady { port: u16 },
    /// Todo el equipo pasa por el tunel (solo cuando el motor confirma rutas y DNS).
    Active { port: u16 },
    /// Algo fallo. El texto es apto para mostrar.
    Error { message: String },
}

impl TunnelState {
    pub fn label(&self) -> &'static str {
        match self {
            TunnelState::Idle => "Inactivo",
            TunnelState::PsiphonReady { .. } => "Psiphon listo (tunel no activo)",
            TunnelState::Active { .. } => "Tunel activo",
            TunnelState::Error { .. } => "Error",
        }
    }
}
