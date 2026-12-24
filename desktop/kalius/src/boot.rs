//! Arranque real de GM Kalius. Cada linea de la pantalla de carga corresponde a una comprobacion
//! que se ejecuta de verdad en un hilo aparte (no es una animacion de relleno).
//! Solo lectura: no cambia rutas, proxies, registro ni archivos del sistema.
use ltc_core::discover::{discover, parse::Adapter, parse::DefaultRoute, Report};
use ltc_core::log::EventLog;
use ltc_core::settings::Settings;
use std::path::PathBuf;
use std::process::Command;
use std::sync::mpsc::{channel, Receiver, TryRecvError};
use std::thread;

/// Numero de pasos del arranque. Sirve para la barra de progreso.
pub const TOTAL_STEPS: usize = 7;

/// Mensajes del hilo de arranque hacia la interfaz.
pub enum Msg {
    Step { text: String, ok: bool },
    Finished { report: Report },
}

/// Estado del arranque visible en la pantalla de carga.
pub struct Boot {
    rx: Receiver<Msg>,
    pub lines: Vec<(String, bool)>,
    pub report: Option<Report>,
    pub done: bool,
}

/// Ruta del registro de GM Kalius: %LOCALAPPDATA%\GMKalius\logs\kalius.log
pub fn log_path() -> PathBuf {
    let base = std::env::var("LOCALAPPDATA")
        .map(PathBuf::from)
        .unwrap_or_else(|_| std::env::temp_dir());
    base.join("GMKalius").join("logs").join("kalius.log")
}

/// Comprueba si un programa existe en el PATH (sin abrir ventanas).
fn in_path(name: &str) -> bool {
    let finder = if cfg!(windows) { "where" } else { "which" };
    let mut cmd = Command::new(finder);
    cmd.arg(name);
    #[cfg(windows)]
    {
        use std::os::windows::process::CommandExt;
        cmd.creation_flags(0x0800_0000); // CREATE_NO_WINDOW
    }
    cmd.output().map(|o| o.status.success()).unwrap_or(false)
}

/// Rota el registro si pasa de `limit` bytes: el anterior queda como `kalius.1.log` (7.6).
/// Devuelve true si rotó.
pub fn rotate_if_big(path: &std::path::Path, limit: u64) -> bool {
    let big = std::fs::metadata(path).map(|m| m.len() > limit).unwrap_or(false);
    if !big {
        return false;
    }
    let old = path.with_file_name("kalius.1.log");
    let _ = std::fs::remove_file(&old);
    std::fs::rename(path, &old).is_ok()
}

impl Boot {
    /// Lanza el arranque en segundo plano.
    pub fn start() -> Self {
        let (tx, rx) = channel();
        thread::spawn(move || {
            let send = |text: String, ok: bool| {
                let _ = tx.send(Msg::Step { text, ok });
            };
            let log = EventLog::new(log_path());
            send(format!("Registro: {}", log_path().display()), true);
            log.write("INFO", "GM Kalius iniciado");
            for shell in ["cmd", "pwsh", "powershell", "wsl"] {
                let found = in_path(shell);
                send(format!("Shell {shell}: {}", if found { "encontrado" } else { "no encontrado" }), found);
            }
            send("Buscando Psiphon y redes (solo lectura)".into(), true);
            let report = discover(&Settings::default());
            send(
                format!("Psiphon: {} proceso(s), {} puerto(s) SOCKS5", report.processes.len(), report.candidates.len()),
                !report.processes.is_empty(),
            );
            log.write("INFO", "UI lista (GM Kalius)");
            let _ = tx.send(Msg::Finished { report });
        });
        Boot { rx, lines: Vec::new(), report: None, done: false }
    }

    /// Recoge los mensajes pendientes sin bloquear la interfaz.
    pub fn poll(&mut self) {
        loop {
            match self.rx.try_recv() {
                Ok(Msg::Step { text, ok }) => self.lines.push((text, ok)),
                Ok(Msg::Finished { report }) => {
                    self.report = Some(report);
                    self.done = true;
                }
                Err(TryRecvError::Empty) => break,
                Err(TryRecvError::Disconnected) => {
                    self.done = true;
                    break;
                }
            }
        }
    }

    /// Fraccion completada, de 0 a 1.
    pub fn progress(&self) -> f32 {
        if self.done {
            1.0
        } else {
            (self.lines.len() as f32 / TOTAL_STEPS as f32).min(0.95)
        }
    }
}

/// Texto de adaptadores para mostrar sin depender de mayusculas del origen.
pub fn adapter_line(a: &Adapter) -> String {
    format!("{} · {}", a.name, a.status)
}

pub fn route_line(r: &DefaultRoute) -> String {
    format!("salida {} (interfaz {})", r.next_hop, r.if_index)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn rotates_only_when_over_limit() {
        let dir = std::env::temp_dir().join(format!("gmk-rot-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let log = dir.join("kalius.log");
        std::fs::write(&log, "12345").unwrap();
        assert!(!rotate_if_big(&log, 10));
        assert!(log.exists());
        assert!(rotate_if_big(&log, 3));
        assert!(!log.exists());
        assert!(dir.join("kalius.1.log").exists());
        let _ = std::fs::remove_dir_all(&dir);
    }
}
