//! Prueba real de un proxy SOCKS5: negociacion de metodo. No prueba trafico de ninguna app.
use std::io::{Read, Write};
use std::net::{TcpStream, ToSocketAddrs};
use std::time::Duration;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Socks5Result {
    /// El puerto responde como SOCKS5 y acepta el metodo sin autenticacion.
    Socks5Ok,
    /// Responde como SOCKS5 pero exige autenticacion que no soportamos.
    AuthRequired,
    /// Responde, pero no habla SOCKS5.
    NotSocks,
    /// No hay nadie escuchando o no responde a tiempo.
    Unreachable,
}

/// Envia el saludo SOCKS5 (version 5, un metodo: sin autenticacion) y clasifica la respuesta.
pub fn socks5_method_probe(host: &str, port: u16, timeout_ms: u64) -> Socks5Result {
    let timeout = Duration::from_millis(timeout_ms);
    let addr = match (host, port).to_socket_addrs().ok().and_then(|mut a| a.next()) {
        Some(a) => a,
        None => return Socks5Result::Unreachable,
    };
    let mut stream = match TcpStream::connect_timeout(&addr, timeout) {
        Ok(s) => s,
        Err(_) => return Socks5Result::Unreachable,
    };
    let _ = stream.set_read_timeout(Some(timeout));
    let _ = stream.set_write_timeout(Some(timeout));
    if stream.write_all(&[0x05, 0x01, 0x00]).is_err() {
        return Socks5Result::Unreachable;
    }
    let mut reply = [0u8; 2];
    if stream.read_exact(&mut reply).is_err() {
        return Socks5Result::Unreachable;
    }
    classify_reply(reply)
}

/// Clasificacion pura de la respuesta de 2 bytes (separada para poder probarla sin red).
pub fn classify_reply(reply: [u8; 2]) -> Socks5Result {
    match reply {
        [0x05, 0x00] => Socks5Result::Socks5Ok,
        [0x05, _] => Socks5Result::AuthRequired,
        _ => Socks5Result::NotSocks,
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::net::TcpListener;
    use std::thread;

    fn serve_once(reply: Vec<u8>) -> u16 {
        let listener = TcpListener::bind("127.0.0.1:0").unwrap();
        let port = listener.local_addr().unwrap().port();
        thread::spawn(move || {
            if let Ok((mut s, _)) = listener.accept() {
                let mut buf = [0u8; 3];
                let _ = s.read_exact(&mut buf);
                let _ = s.write_all(&reply);
            }
        });
        port
    }

    #[test]
    fn classifies_replies() {
        assert_eq!(classify_reply([0x05, 0x00]), Socks5Result::Socks5Ok);
        assert_eq!(classify_reply([0x05, 0xFF]), Socks5Result::AuthRequired);
        assert_eq!(classify_reply([0x48, 0x54]), Socks5Result::NotSocks);
    }

    #[test]
    fn real_loopback_socks5_server_is_detected() {
        let port = serve_once(vec![0x05, 0x00]);
        assert_eq!(socks5_method_probe("127.0.0.1", port, 2000), Socks5Result::Socks5Ok);
    }

    #[test]
    fn http_server_is_not_socks() {
        let port = serve_once(b"HT".to_vec());
        assert_eq!(socks5_method_probe("127.0.0.1", port, 2000), Socks5Result::NotSocks);
    }

    #[test]
    fn closed_port_is_unreachable() {
        let l = TcpListener::bind("127.0.0.1:0").unwrap();
        let port = l.local_addr().unwrap().port();
        drop(l);
        assert_eq!(socks5_method_probe("127.0.0.1", port, 500), Socks5Result::Unreachable);
    }
}
