#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]
//! Interfaz de LTC. La logica vive en ltc-core; aqui solo se conecta con la ventana.
//! Regla: el tunel solo se muestra como activo cuando el motor confirma las rutas. Hoy no existe ese motor.

use ltc_core::{
    engine::{PendingEngine, TunnelEngine},
    log::EventLog,
    probe::{socks5_method_probe, Socks5Result},
    discover::{discover, Report},
    settings::{validate_local, Settings},
    state::TunnelState,
};
use serde::Serialize;
use std::{path::PathBuf, process::Stdio, sync::Mutex};
use tauri::State;

pub struct AppCore {
    settings: Settings,
    state: Mutex<TunnelState>,
    log: EventLog,
    engine: Mutex<Box<dyn TunnelEngine + Send>>,
}

#[derive(Serialize)]
pub struct StatusDto {
    state: TunnelState,
    label: String,
    elevated: bool,
    psiphon_socks: String,
    engine: String,
    wintun_dll: String,
    log_path: String,
    log_tail: Vec<String>,
}

/// wintun.dll debe estar junto al .exe. Se comprueba solo su presencia; la verificacion de firma y hash la hace CI.
fn wintun_dll_status() -> String {
    let present = std::env::current_exe()
        .ok()
        .and_then(|p| p.parent().map(|d| d.join("wintun.dll")))
        .map(|p| p.is_file())
        .unwrap_or(false);
    if present { "presente".into() } else { "ausente".into() }
}

fn log_path() -> PathBuf {
    let base = std::env::var("LOCALAPPDATA")
        .map(PathBuf::from)
        .unwrap_or_else(|_| std::env::temp_dir());
    base.join("LexairTunnelCommand").join("logs").join("desktop.log")
}

/// En Windows, `net session` solo termina bien si el proceso es administrador.
fn is_elevated() -> bool {
    std::process::Command::new("net")
        .arg("session")
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status()
        .map(|s| s.success())
        .unwrap_or(false)
}

impl AppCore {
    fn dto(&self) -> StatusDto {
        let state = self.state.lock().unwrap().clone();
        let engine = self.engine.lock().unwrap().name().to_string();
        StatusDto {
            label: state.label().to_string(),
            state,
            elevated: is_elevated(),
            psiphon_socks: self.settings.psiphon_socks.addr(),
            engine,
            wintun_dll: wintun_dll_status(),
            log_path: self.log.path().display().to_string(),
            log_tail: self.log.tail(30),
        }
    }

    fn set_state(&self, s: TunnelState) {
        *self.state.lock().unwrap() = s;
    }
}

#[tauri::command]
fn status(core: State<AppCore>) -> StatusDto {
    core.dto()
}

/// Comprueba Psiphon con un handshake SOCKS5 real. No cambia ninguna ruta.
#[tauri::command]
fn probe_psiphon(core: State<AppCore>) -> StatusDto {
    let ep = core.settings.psiphon_socks.clone();
    if let Err(e) = validate_local(&ep) {
        core.set_state(TunnelState::Error { message: e.clone() });
        core.log.write("ERROR", &e);
        return core.dto();
    }
    let result = socks5_method_probe(&ep.host, ep.port, core.settings.timeout_ms);
    let next = match result {
        Socks5Result::Socks5Ok => {
            core.log.write("INFO", &format!("Psiphon responde como SOCKS5 en {}", ep.addr()));
            TunnelState::PsiphonReady { port: ep.port }
        }
        Socks5Result::AuthRequired => TunnelState::Error {
            message: format!("{} exige autenticacion SOCKS5 que LTC no soporta", ep.addr()),
        },
        Socks5Result::NotSocks => TunnelState::Error {
            message: format!("{} responde pero no habla SOCKS5", ep.addr()),
        },
        Socks5Result::Unreachable => TunnelState::Idle,
    };
    if let TunnelState::Error { message } = &next {
        core.log.write("WARN", message);
    }
    core.set_state(next);
    core.dto()
}

/// Activar el tunel. En esta version el motor no existe: devuelve error honesto y no cambia rutas.
#[tauri::command]
fn set_tunnel(enabled: bool, core: State<AppCore>) -> StatusDto {
    if !enabled {
        core.log.write("INFO", "Tunel desactivado por el usuario");
        core.set_state(TunnelState::Idle);
        return core.dto();
    }
    let ep = core.settings.psiphon_socks.clone();
    let probe = socks5_method_probe(&ep.host, ep.port, core.settings.timeout_ms);
    if probe != Socks5Result::Socks5Ok {
        let msg = format!("No se puede activar: Psiphon no responde como SOCKS5 en {}.", ep.addr());
        core.log.write("ERROR", &msg);
        core.set_state(TunnelState::Error { message: msg });
        return core.dto();
    }
    // Sin plan de rutas (faltan puerta de enlace y adaptador) y sin motor, no se toca el sistema.
    let msg = "Psiphon responde, pero el motor de tunel aun no esta implementado (fase 2). No se ha cambiado ninguna ruta.".to_string();
    core.log.write("ERROR", &msg);
    core.set_state(TunnelState::Error { message: msg });
    core.dto()
}

/// Busca Psiphon (procesos, puertos) y la red del equipo. Solo lectura: no cambia rutas ni proxies.
#[tauri::command]
fn discover_network(core: State<AppCore>) -> Report {
    let rep = discover(&core.settings);
    core.log.write("INFO", &format!("Deteccion: {} procesos Psiphon, {} candidatos SOCKS5, {} adaptadores", rep.processes.len(), rep.candidates.len(), rep.adapters.len()));
    rep
}

/// La interfaz avisa al cargar. Sirve para saber si el JavaScript llego a ejecutarse.
#[tauri::command]
fn ui_ready(core: State<AppCore>) {
    core.log.write("INFO", "UI lista (JavaScript cargado)");
}

fn main() {
    // Modo sin ventana para CI y diagnostico: escribe el informe de deteccion en JSON y sale.
    let args: Vec<String> = std::env::args().collect();
    if let Some(pos) = args.iter().position(|a| a == "--discover") {
        let out = args.get(pos + 1).cloned().unwrap_or_else(|| "discover.json".into());
        let rep = discover(&Settings::default());
        let json = serde_json::to_string_pretty(&rep).unwrap_or_else(|e| format!("{{\"error\":\"{e}\"}}"));
        if std::fs::write(&out, json).is_err() {
            std::process::exit(1);
        }
        return;
    }
    let core = AppCore {
        settings: Settings::default(),
        state: Mutex::new(TunnelState::Idle),
        log: EventLog::new(log_path()),
        engine: Mutex::new(Box::new(PendingEngine)),
    };
    core.log.write("INFO", "LTC desktop iniciado");
    let page_log_path = log_path();
    tauri::Builder::default()
        // Diagnostico: registra cada etapa de carga de la pagina (inicio, fin) y su URL.
        .on_page_load(move |_webview, payload| {
            let log = ltc_core::log::EventLog::new(page_log_path.clone());
            log.write("INFO", &format!("Pagina {:?}: {}", payload.event(), payload.url()));
        })
        .manage(core)
        .invoke_handler(tauri::generate_handler![status, probe_psiphon, set_tunnel, ui_ready, discover_network])
        .run(tauri::generate_context!())
        .expect("error al iniciar LTC");
}
