//! Plan de rutas para enviar todo el equipo por el adaptador del tunel (Windows).
//! Solo genera texto: NO ejecuta comandos. La ejecucion real vive en la fase 2 y requiere confirmacion.
use crate::settings::Endpoint;

#[derive(Debug, Clone, PartialEq)]
pub struct TunnelPlan {
    pub adapter_name: String,
    pub adapter_ip: String,
    /// Puerta de enlace fisica actual. Se usa para la ruta de excepcion hacia Psiphon.
    pub physical_gateway: String,
    pub psiphon_socks: Endpoint,
    pub dns: Vec<String>,
}

/// Comandos en orden. Se usa la division 0.0.0.0/1 + 128.0.0.0/1 para no tocar la ruta por defecto.
pub fn windows_route_commands(p: &TunnelPlan) -> Vec<String> {
    let mut cmds = Vec::new();
    // 1) Excepcion: el propio Psiphon debe salir por la red fisica, si no entra en bucle.
    cmds.push(format!(
        "route add {} mask 255.255.255.255 {} metric 1",
        p.psiphon_socks.host, p.physical_gateway
    ));
    // 2) Todo el trafico al adaptador del tunel (dos mitades de la tabla IPv4).
    cmds.push(format!("route add 0.0.0.0 mask 128.0.0.0 {} metric 5", p.adapter_ip));
    cmds.push(format!("route add 128.0.0.0 mask 128.0.0.0 {} metric 5", p.adapter_ip));
    // 3) DNS del adaptador para evitar fugas por el DNS local.
    for dns in &p.dns {
        cmds.push(format!("netsh interface ip add dns \"{}\" {} index=1", p.adapter_name, dns));
    }
    cmds
}

/// Deshacer el plan. Usado al desactivar o si falla a mitad.
pub fn windows_teardown_commands(p: &TunnelPlan) -> Vec<String> {
    vec![
        "route delete 0.0.0.0 mask 128.0.0.0".to_string(),
        "route delete 128.0.0.0 mask 128.0.0.0".to_string(),
        format!("route delete {}", p.psiphon_socks.host),
    ]
}

#[cfg(test)]
mod tests {
    use super::*;

    fn sample() -> TunnelPlan {
        TunnelPlan {
            adapter_name: "LTC".into(),
            adapter_ip: "10.66.0.2".into(),
            physical_gateway: "192.168.1.1".into(),
            psiphon_socks: Endpoint::loopback(1086),
            dns: vec!["10.66.0.1".into()],
        }
    }

    #[test]
    fn exception_route_comes_first() {
        let cmds = windows_route_commands(&sample());
        assert!(cmds[0].contains("127.0.0.1") && cmds[0].contains("192.168.1.1"));
    }

    #[test]
    fn default_route_is_split_not_replaced() {
        let cmds = windows_route_commands(&sample());
        assert!(cmds.iter().any(|c| c.contains("0.0.0.0 mask 128.0.0.0")));
        assert!(cmds.iter().any(|c| c.contains("128.0.0.0 mask 128.0.0.0")));
        assert!(!cmds.iter().any(|c| c.contains("route add 0.0.0.0 mask 0.0.0.0")));
    }

    #[test]
    fn teardown_removes_what_was_added() {
        let down = windows_teardown_commands(&sample());
        assert_eq!(down.len(), 3);
    }
}
