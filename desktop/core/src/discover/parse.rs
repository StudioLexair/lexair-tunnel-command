//! Interpretacion de la salida de herramientas del sistema.
//! Funciones puras: se prueban en Linux con salidas de ejemplo, sin ejecutar nada.
use serde::{Deserialize, Serialize};

/// Proceso listado por `tasklist`.
#[derive(Debug, Clone, PartialEq, Serialize)]
pub struct ProcInfo {
    pub name: String,
    pub pid: u32,
}

/// Puerto en escucha TCP con su proceso (de `netstat -ano`).
#[derive(Debug, Clone, PartialEq, Serialize)]
pub struct Listener {
    pub ip: String,
    pub port: u16,
    pub pid: u32,
}

/// Adaptador de red (de `Get-NetAdapter`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Adapter {
    #[serde(rename(deserialize = "Name"))]
    pub name: String,
    #[serde(rename(deserialize = "InterfaceDescription"))]
    pub description: String,
    #[serde(rename(deserialize = "Status"))]
    pub status: String,
    #[serde(rename(deserialize = "ifIndex"))]
    pub if_index: u32,
}

/// Ruta por defecto (de `Get-NetRoute`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct DefaultRoute {
    #[serde(rename(deserialize = "ifIndex"))]
    pub if_index: u32,
    #[serde(rename(deserialize = "NextHop"))]
    pub next_hop: String,
    #[serde(rename(deserialize = "RouteMetric"))]
    pub route_metric: u32,
}

/// Salida de `tasklist /FO CSV /NH`: cada linea es "nombre.exe","1234",...
pub fn parse_tasklist_csv(text: &str) -> Vec<ProcInfo> {
    text.lines()
        .filter_map(|line| {
            let fields: Vec<&str> = line.split("\",\"").collect();
            if fields.len() < 2 {
                return None;
            }
            let name = fields[0].trim_start_matches('"').to_string();
            let pid = fields[1].trim_matches('"').parse().ok()?;
            Some(ProcInfo { name, pid })
        })
        .collect()
}

/// Salida de `netstat -ano -p TCP`. Un escuchador tiene destino con puerto 0 (p. ej. "0.0.0.0:0" o "[::]:0").
/// No depende del idioma: no busca las palabras LISTENING ni ESCUCHANDO.
pub fn parse_netstat_listeners(text: &str) -> Vec<Listener> {
    text.lines()
        .filter_map(|line| {
            let f: Vec<&str> = line.split_whitespace().collect();
            if f.len() < 5 || !f[0].eq_ignore_ascii_case("TCP") {
                return None;
            }
            let (ip, port) = split_addr(f[1])?;
            let (_, foreign_port) = split_addr(f[2])?;
            if foreign_port != 0 {
                return None;
            }
            let pid = f[4].parse().ok()?;
            Some(Listener { ip, port, pid })
        })
        .collect()
}

/// Separa "host:puerto" o "[host]:puerto" (IPv6).
fn split_addr(s: &str) -> Option<(String, u16)> {
    let idx = s.rfind(':')?;
    let host = s[..idx].trim_matches(|c| c == '[' || c == ']').to_string();
    let port = s[idx + 1..].parse().ok()?;
    Some((host, port))
}

/// ConvertTo-Json da un objeto si hay un solo elemento y una lista si hay varios.
pub fn parse_json_list<T: serde::de::DeserializeOwned>(text: &str) -> Vec<T> {
    let t = text.trim();
    if t.is_empty() {
        return Vec::new();
    }
    if t.starts_with('[') {
        serde_json::from_str::<Vec<T>>(t).unwrap_or_default()
    } else {
        serde_json::from_str::<T>(t).map(|x| vec![x]).unwrap_or_default()
    }
}

/// Un nombre de proceso es de Psiphon si contiene "psiphon" (sin distinguir mayusculas).
pub fn is_psiphon(name: &str) -> bool {
    name.to_ascii_lowercase().contains("psiphon")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn tasklist_csv_is_parsed() {
        let t = "\"psiphon3.exe\",\"4312\",\"Console\",\"1\",\"40.112 K\"\r\n\"notepad.exe\",\"77\",\"Console\",\"1\",\"8 K\"\r\n";
        let v = parse_tasklist_csv(t);
        assert_eq!(v.len(), 2);
        assert_eq!(v[0], ProcInfo { name: "psiphon3.exe".into(), pid: 4312 });
        assert!(is_psiphon(&v[0].name));
        assert!(!is_psiphon(&v[1].name));
    }

    #[test]
    fn netstat_listeners_keep_only_listening_rows() {
        let t = "  Proto  Local Address          Foreign Address        State           PID\n\
                   TCP    127.0.0.1:1086         0.0.0.0:0              LISTENING       4312\n\
                   TCP    0.0.0.0:1087           0.0.0.0:0              ESCUCHANDO      4312\n\
                   TCP    127.0.0.1:50000        127.0.0.1:1086         ESTABLISHED     999\n\
                   TCP    [::]:135               [::]:0                 LISTENING       880\n";
        let v = parse_netstat_listeners(t);
        assert_eq!(v.len(), 3);
        assert_eq!(v[0], Listener { ip: "127.0.0.1".into(), port: 1086, pid: 4312 });
        assert_eq!(v[1].ip, "0.0.0.0");
        assert_eq!(v[2].ip, "::");
        assert_eq!(v[2].port, 135);
    }

    #[test]
    fn json_single_object_and_list() {
        let one = r#"{"Name":"Ethernet","InterfaceDescription":"Intel","Status":"Up","ifIndex":7}"#;
        let v: Vec<Adapter> = parse_json_list(one);
        assert_eq!(v.len(), 1);
        assert_eq!(v[0].if_index, 7);
        let many = r#"[{"Name":"Wi-Fi","InterfaceDescription":"W","Status":"Disconnected","ifIndex":3},{"Name":"Ethernet","InterfaceDescription":"I","Status":"Up","ifIndex":7}]"#;
        let w: Vec<Adapter> = parse_json_list(many);
        assert_eq!(w.len(), 2);
        assert_eq!(w[1].status, "Up");
    }

    #[test]
    fn json_default_route_and_garbage() {
        let r = r#"{"ifIndex":7,"NextHop":"192.168.1.1","RouteMetric":25}"#;
        let v: Vec<DefaultRoute> = parse_json_list(r);
        assert_eq!(v[0].next_hop, "192.168.1.1");
        let bad: Vec<DefaultRoute> = parse_json_list("no es json");
        assert!(bad.is_empty());
        let empty: Vec<DefaultRoute> = parse_json_list("  ");
        assert!(empty.is_empty());
    }
}
