//! Configuracion por defecto. Los puertos son valores de referencia; se pueden cambiar.
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Endpoint {
    pub host: String,
    pub port: u16,
}

impl Endpoint {
    pub fn loopback(port: u16) -> Self {
        Endpoint { host: "127.0.0.1".into(), port }
    }
    pub fn addr(&self) -> String {
        format!("{}:{}", self.host, self.port)
    }
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Settings {
    /// Endpoint SOCKS5 de Psiphon (referencia: 1086).
    pub psiphon_socks: Endpoint,
    /// Endpoint HTTP de Psiphon (referencia: 1087). Informativo en esta fase.
    pub psiphon_http: Endpoint,
    /// Tiempo de espera de las pruebas de red, en milisegundos.
    pub timeout_ms: u64,
}

impl Default for Settings {
    fn default() -> Self {
        Settings {
            psiphon_socks: Endpoint::loopback(1086),
            psiphon_http: Endpoint::loopback(1087),
            timeout_ms: 3000,
        }
    }
}

/// Solo se aceptan endpoints de loopback para Psiphon local. Evita apuntar el tunel a hosts remotos sin querer.
pub fn validate_local(ep: &Endpoint) -> Result<(), String> {
    match ep.host.as_str() {
        "127.0.0.1" | "localhost" => {}
        other => return Err(format!("host no permitido para Psiphon local: {other}")),
    }
    if ep.port == 0 {
        return Err("puerto 0 no valido".into());
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn defaults_are_loopback() {
        let s = Settings::default();
        assert!(validate_local(&s.psiphon_socks).is_ok());
        assert!(validate_local(&s.psiphon_http).is_ok());
    }

    #[test]
    fn remote_hosts_are_rejected() {
        let ep = Endpoint { host: "10.0.0.5".into(), port: 1086 };
        assert!(validate_local(&ep).is_err());
    }
}
