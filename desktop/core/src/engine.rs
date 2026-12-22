//! Contrato del motor de tunel. El motor real (adaptador Wintun + pila TCP/IP en espacio de usuario
//! que reenvia a SOCKS5) es la fase 2. Mientras tanto, activar el tunel devuelve un error claro.
use crate::plan::TunnelPlan;

pub trait TunnelEngine {
    fn start(&mut self, plan: &TunnelPlan) -> Result<(), String>;
    fn stop(&mut self) -> Result<(), String>;
    fn name(&self) -> &'static str;
}

/// Motor de marcador: no crea adaptadores ni cambia rutas. Siempre falla al iniciar.
pub struct PendingEngine;

impl TunnelEngine for PendingEngine {
    fn start(&mut self, _plan: &TunnelPlan) -> Result<(), String> {
        Err("El motor de tunel (Wintun) aun no esta implementado. No se ha cambiado ninguna ruta.".into())
    }
    fn stop(&mut self) -> Result<(), String> {
        Ok(())
    }
    fn name(&self) -> &'static str {
        "pendiente"
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::settings::Endpoint;

    #[test]
    fn pending_engine_never_claims_success() {
        let plan = TunnelPlan {
            adapter_name: "LTC".into(),
            adapter_ip: "10.66.0.2".into(),
            physical_gateway: "192.168.1.1".into(),
            psiphon_socks: Endpoint::loopback(1086),
            dns: vec![],
        };
        let mut e = PendingEngine;
        assert!(e.start(&plan).is_err());
    }
}
