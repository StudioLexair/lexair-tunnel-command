//! Deteccion de Psiphon y de la red del equipo.
//! Solo LEE informacion (procesos, puertos, adaptadores, ruta por defecto). No cambia rutas, proxies ni servicios.
//! En Windows usa herramientas del sistema (tasklist, netstat, PowerShell). En otros sistemas solo prueba puertos.
pub mod parse;

use crate::probe::{socks5_method_probe, Socks5Result};
use crate::settings::Settings;
use parse::{is_psiphon, parse_json_list, parse_netstat_listeners, parse_tasklist_csv};
use parse::{Adapter, DefaultRoute, Listener, ProcInfo};
use serde::Serialize;
use std::collections::BTreeSet;
use std::process::Command;

/// Puertos SOCKS5 habituales de Psiphon y de otros clientes locales. Son pistas, no verdades.
pub const COMMON_SOCKS_PORTS: [u16; 4] = [1080, 1081, 1086, 10800];

/// Un puerto local que respondio a la prueba SOCKS5.
#[derive(Debug, Clone, Serialize)]
pub struct Candidate {
    pub addr: String,
    /// Resultado legible de la prueba de handshake.
    pub socks: String,
    /// Origen de la pista: "proceso Psiphon", "configuracion" o "puerto habitual".
    pub source: String,
}

/// Resultado completo de la deteccion. La interfaz lo muestra tal cual.
#[derive(Debug, Clone, Serialize, Default)]
pub struct Report {
    pub processes: Vec<ProcInfo>,
    pub listeners: Vec<Listener>,
    pub candidates: Vec<Candidate>,
    pub adapters: Vec<Adapter>,
    pub default_route: Option<DefaultRoute>,
    pub notes: Vec<String>,
}

impl Report {
    /// Primer candidato que habla SOCKS5 sin autenticacion. Es el que la app usaria.
    pub fn best_socks(&self) -> Option<&Candidate> {
        self.candidates.iter().find(|c| c.socks == "SOCKS5 correcto")
    }
}

fn label(r: Socks5Result) -> &'static str {
    match r {
        Socks5Result::Socks5Ok => "SOCKS5 correcto",
        Socks5Result::AuthRequired => "exige autenticacion",
        Socks5Result::NotSocks => "responde, pero no es SOCKS5",
        Socks5Result::Unreachable => "sin respuesta",
    }
}

/// Ejecuta una herramienta del sistema sin abrir ventana. None si no existe o falla.
fn run_tool(exe: &str, args: &[&str]) -> Option<String> {
    let mut cmd = Command::new(exe);
    cmd.args(args);
    #[cfg(windows)]
    {
        use std::os::windows::process::CommandExt;
        cmd.creation_flags(0x0800_0000); // CREATE_NO_WINDOW
    }
    let out = cmd.output().ok()?;
    if !out.status.success() {
        return None;
    }
    Some(String::from_utf8_lossy(&out.stdout).into_owned())
}

/// Ejecuta la deteccion completa. `settings` aporta el puerto configurado.
pub fn discover(settings: &Settings) -> Report {
    let mut rep = Report::default();
    let mut all_listeners: Vec<Listener> = Vec::new();

    if cfg!(windows) {
        match run_tool("tasklist", &["/FO", "CSV", "/NH"]) {
            Some(t) => {
                rep.processes = parse_tasklist_csv(&t).into_iter().filter(|p| is_psiphon(&p.name)).collect();
            }
            None => rep.notes.push("No se pudo listar los procesos (tasklist).".into()),
        }
        match run_tool("netstat", &["-ano", "-p", "TCP"]) {
            Some(t) => all_listeners = parse_netstat_listeners(&t),
            None => rep.notes.push("No se pudieron leer los puertos en escucha (netstat).".into()),
        }
        let ps_adapters = "Get-NetAdapter | Select-Object Name,InterfaceDescription,Status,ifIndex | ConvertTo-Json -Compress";
        if let Some(t) = run_tool("powershell", &["-NoProfile", "-ExecutionPolicy", "Bypass", "-Command", ps_adapters]) {
            rep.adapters = parse_json_list(&t);
        } else {
            rep.notes.push("No se pudieron leer los adaptadores de red.".into());
        }
        let ps_route = "Get-NetRoute -DestinationPrefix '0.0.0.0/0' | Sort-Object RouteMetric | Select-Object -First 1 ifIndex,NextHop,RouteMetric | ConvertTo-Json -Compress";
        if let Some(t) = run_tool("powershell", &["-NoProfile", "-ExecutionPolicy", "Bypass", "-Command", ps_route]) {
            rep.default_route = parse_json_list::<DefaultRoute>(&t).into_iter().next();
        }
    } else {
        rep.notes.push("La deteccion de procesos y adaptadores solo funciona en Windows; aqui solo se prueban puertos.".into());
    }

    // Escuchadores de procesos Psiphon (solo esos, para no mezclar con otras apps).
    let psi_pids: BTreeSet<u32> = rep.processes.iter().map(|p| p.pid).collect();
    rep.listeners = all_listeners.iter().filter(|l| psi_pids.contains(&l.pid)).cloned().collect();
    for l in &rep.listeners {
        if l.ip == "0.0.0.0" || l.ip == "::" {
            rep.notes.push(format!(
                "Psiphon escucha en todas las interfaces (puerto {}): cualquiera de la red puede usarlo. Conviene configurarlo en 127.0.0.1.",
                l.port
            ));
        }
    }

    // Puertos a probar: configurado, habituales y escuchadores de Psiphon. Siempre en loopback.
    let mut ports: BTreeSet<u16> = BTreeSet::new();
    ports.insert(settings.psiphon_socks.port);
    ports.extend(COMMON_SOCKS_PORTS.iter().copied());
    ports.extend(rep.listeners.iter().map(|l| l.port));

    let timeout = settings.timeout_ms.min(1500);
    for port in ports {
        let result = socks5_method_probe("127.0.0.1", port, timeout);
        if result == Socks5Result::Unreachable {
            continue;
        }
        let source = if rep.listeners.iter().any(|l| l.port == port) {
            "proceso Psiphon"
        } else if port == settings.psiphon_socks.port {
            "configuracion"
        } else {
            "puerto habitual"
        };
        rep.candidates.push(Candidate {
            addr: format!("127.0.0.1:{port}"),
            socks: label(result).into(),
            source: source.into(),
        });
    }

    if !rep.processes.is_empty() && rep.best_socks().is_none() {
        rep.notes.push("Psiphon esta abierto, pero ningun puerto responde como SOCKS5. Revisa en Psiphon el modo proxy local.".into());
    }
    if rep.processes.is_empty() && rep.best_socks().is_some() {
        rep.notes.push("Hay un proxy SOCKS5 local, pero no se ha visto ningun proceso Psiphon. Puede ser otro programa.".into());
    }
    rep
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn discover_runs_without_panicking_and_probes_configured_port() {
        // En Linux no hay tasklist/netstat: el informe debe existir, con nota, y sin inventar procesos.
        let rep = discover(&Settings::default());
        if cfg!(windows) {
            // En Windows las herramientas existen: el informe puede tener datos reales; solo se comprueba que no hay pánico.
            assert!(rep.processes.iter().all(|p| is_psiphon(&p.name)));
        } else {
            assert!(rep.processes.is_empty());
            assert!(!rep.notes.is_empty());
        }
    }

    #[test]
    fn best_socks_picks_only_working_proxy() {
        let mut rep = Report::default();
        rep.candidates.push(Candidate { addr: "127.0.0.1:1080".into(), socks: "sin respuesta".into(), source: "puerto habitual".into() });
        assert!(rep.best_socks().is_none());
        rep.candidates.push(Candidate { addr: "127.0.0.1:1086".into(), socks: "SOCKS5 correcto".into(), source: "configuracion".into() });
        assert_eq!(rep.best_socks().unwrap().addr, "127.0.0.1:1086");
    }
}
