#![allow(dead_code)] // Reservado para el modo interactivo (pantalla completa de programas como vim).
//! Sesion de terminal real: un proceso (cmd, PowerShell, WSL...) dentro de un pseudo-terminal.
//! En Windows el pseudo-terminal es ConPTY (Windows 10 1809 o posterior). Un hilo lee la salida
//! del proceso y la entrega a la interfaz; el analizador VT (vt100) mantiene la pantalla.
use portable_pty::{native_pty_system, Child, CommandBuilder, MasterPty, PtySize};
use std::io::{Read, Write};
use std::sync::mpsc::{channel, Receiver, TryRecvError};
use std::thread;

/// Lineas de historial que conserva el analizador para desplazarse hacia atras.
pub const SCROLLBACK: usize = 5000;

pub struct Session {
    master: Box<dyn MasterPty + Send>,
    writer: Box<dyn Write + Send>,
    child: Box<dyn Child + Send + Sync>,
    rx: Receiver<Vec<u8>>,
    pub parser: vt100::Parser,
    /// (filas, columnas) actuales del pseudo-terminal.
    pub size: (u16, u16),
    /// true cuando el proceso ya termino o la salida se cerro.
    pub exited: bool,
}

impl Session {
    /// Arranca `program` con `args` dentro de un pseudo-terminal de `rows` x `cols`.
    pub fn spawn(program: &str, args: &[&str], rows: u16, cols: u16) -> Result<Session, String> {
        let pty = native_pty_system();
        let pair = pty
            .openpty(PtySize { rows, cols, pixel_width: 0, pixel_height: 0 })
            .map_err(|e| format!("no se pudo abrir el pseudo-terminal: {e}"))?;
        let mut cmd = CommandBuilder::new(program);
        for a in args {
            cmd.arg(a);
        }
        let child = pair
            .slave
            .spawn_command(cmd)
            .map_err(|e| format!("no se pudo iniciar {program}: {e}"))?;
        // Cerrar el lado esclavo aqui hace que la lectura termine cuando el proceso salga.
        drop(pair.slave);
        let mut reader = pair.master.try_clone_reader().map_err(|e| e.to_string())?;
        let writer = pair.master.take_writer().map_err(|e| e.to_string())?;
        let (tx, rx) = channel();
        thread::spawn(move || {
            let mut buf = [0u8; 8192];
            loop {
                match reader.read(&mut buf) {
                    Ok(0) | Err(_) => break,
                    Ok(n) => {
                        if tx.send(buf[..n].to_vec()).is_err() {
                            break;
                        }
                    }
                }
            }
        });
        Ok(Session {
            master: pair.master,
            writer,
            child,
            rx,
            parser: vt100::Parser::new(rows, cols, SCROLLBACK),
            size: (rows, cols),
            exited: false,
        })
    }

    /// Recoge la salida pendiente y comprueba si el proceso termino. No bloquea.
    pub fn pump(&mut self) {
        loop {
            match self.rx.try_recv() {
                Ok(bytes) => self.parser.process(&bytes),
                Err(TryRecvError::Empty) => break,
                Err(TryRecvError::Disconnected) => {
                    self.exited = true;
                    break;
                }
            }
        }
        if let Ok(Some(_)) = self.child.try_wait() {
            self.exited = true;
        }
    }

    /// Envia bytes al proceso (teclado, pegado). Vuelve la vista al final del historial.
    pub fn write(&mut self, bytes: &[u8]) {
        if self.exited {
            return;
        }
        self.parser.set_scrollback(0);
        let _ = self.writer.write_all(bytes);
        let _ = self.writer.flush();
    }

    /// Ajusta el tamano del pseudo-terminal y de la pantalla virtual, solo si cambio.
    pub fn resize(&mut self, rows: u16, cols: u16) {
        if rows == 0 || cols == 0 || (rows, cols) == self.size {
            return;
        }
        let _ = self.master.resize(PtySize { rows, cols, pixel_width: 0, pixel_height: 0 });
        self.parser.set_size(rows, cols);
        self.size = (rows, cols);
    }

    /// Mueve la vista por el historial. Positivo = hacia atras.
    pub fn scroll(&mut self, lines: i32) {
        let current = self.parser.screen().scrollback() as i32;
        self.parser.set_scrollback((current + lines).max(0) as usize);
    }

    /// Termina el proceso (Cerrar sesion).
    pub fn kill(&mut self) {
        let _ = self.child.kill();
        self.exited = true;
    }
}

impl Drop for Session {
    fn drop(&mut self) {
        // No dejar procesos huerfanos al cerrar la aplicacion.
        let _ = self.child.kill();
    }
}

#[cfg(all(test, windows))]
mod tests {
    use super::*;
    use std::time::{Duration, Instant};

    /// Comprueba el camino completo: ConPTY arranca cmd, ejecuta un comando y la salida llega al analizador.
    #[test]
    fn conpty_runs_cmd_and_reads_output() {
        let mut s = Session::spawn("cmd.exe", &["/C", "echo LTC_OK"], 24, 80).expect("no se pudo arrancar ConPTY");
        let start = Instant::now();
        loop {
            s.pump();
            let text = s.parser.screen().contents();
            if text.contains("LTC_OK") {
                break;
            }
            if start.elapsed() > Duration::from_secs(15) {
                panic!("ConPTY no devolvio la salida esperada. Pantalla: {text:?}");
            }
            std::thread::sleep(Duration::from_millis(50));
        }
    }
}
