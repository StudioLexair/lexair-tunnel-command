//! Ejecucion de comandos sin abrir ninguna ventana: la salida llega a la app linea a linea.
//! En Windows el proceso se crea con CREATE_NO_WINDOW; la entrada estandar va cerrada,
//! asi que los programas que piden datos no se quedan colgados (no son interactivos).
use crate::shell::Route;
use std::io::{BufRead, BufReader, Read};
use std::path::Path;
use std::process::{Command, Stdio};
use std::sync::mpsc::{channel, Receiver, TryRecvError};
use std::thread::{self, JoinHandle};

/// Mensajes del proceso hacia la interfaz.
enum Msg {
    /// Una linea de salida. `true` = error (stderr).
    Line(bool, String),
    /// El proceso termino con este codigo (None si no lo dio el sistema).
    Done(Option<i32>),
}

/// Un comando en marcha.
pub struct Job {
    rx: Receiver<Msg>,
    /// Agrupa los procesos: al soltar el Job se cierra el arbol (catalogo 1.5).
    _guard: Option<crate::jobobj::JobGuard>,
}

/// Lo que devuelve `Job::poll`.
pub enum Event {
    Line { err: bool, text: String },
    Done(Option<i32>),
}

impl Job {
    /// Arranca la ruta indicada en la carpeta `cwd`. Cd, Clear y Empty no son procesos.
    pub fn start(route: &Route, cwd: &Path) -> Result<Job, String> {
        let mut cmd = build(route).ok_or_else(|| "esta linea no es un comando".to_string())?;
        cmd.current_dir(cwd).stdin(Stdio::null()).stdout(Stdio::piped()).stderr(Stdio::piped());
        let mut child = cmd.spawn().map_err(|e| format!("no se pudo ejecutar: {e}"))?;
        let guard = crate::jobobj::JobGuard::attach(&child);
        let (tx, rx) = channel();
        let out = child.stdout.take().ok_or("sin salida estandar")?;
        let err = child.stderr.take().ok_or("sin salida de error")?;
        let (tx_out, tx_err) = (tx.clone(), tx.clone());
        let readers: Vec<JoinHandle<()>> = vec![
            thread::spawn(move || pipe(out, false, tx_out)),
            thread::spawn(move || pipe(err, true, tx_err)),
        ];
        // Este hilo espera a que se lean todas las lineas y luego avisa del codigo de salida.
        thread::spawn(move || {
            for r in readers {
                let _ = r.join();
            }
            let code = child.wait().ok().and_then(|s| s.code());
            let _ = tx.send(Msg::Done(code));
        });
        Ok(Job { rx, _guard: guard })
    }

    /// Recoge lo que haya llegado. No bloquea.
    pub fn poll(&mut self) -> Vec<Event> {
        let mut events = Vec::new();
        loop {
            match self.rx.try_recv() {
                Ok(Msg::Line(err, text)) => events.push(Event::Line { err, text }),
                Ok(Msg::Done(code)) => {
                    events.push(Event::Done(code));
                    break;
                }
                Err(TryRecvError::Empty) | Err(TryRecvError::Disconnected) => break,
            }
        }
        events
    }
}

/// Lee un flujo linea a linea y la reenvia a la interfaz.
fn pipe<R: Read>(stream: R, err: bool, tx: std::sync::mpsc::Sender<Msg>) {
    let mut reader = BufReader::new(stream);
    let mut buf = Vec::new();
    loop {
        buf.clear();
        match reader.read_until(b'\n', &mut buf) {
            Ok(0) | Err(_) => break,
            Ok(_) => {
                let text = String::from_utf8_lossy(&buf).trim_end_matches(['\r', '\n']).to_string();
                if tx.send(Msg::Line(err, text)).is_err() {
                    break;
                }
            }
        }
    }
}

/// Construye el comando del sistema para cada ruta.
#[cfg(windows)]
fn build(route: &Route) -> Option<Command> {
    use std::os::windows::process::CommandExt;
    const CREATE_NO_WINDOW: u32 = 0x0800_0000;
    let mut cmd = match route {
        Route::Cmd(line) => {
            let mut c = Command::new("cmd.exe");
            // Sin escapes de Rust: cmd interpreta sus propias comillas.
            c.raw_arg(format!("/D /S /C \"{}\"", crate::shell::cmd_line(line)));
            c
        }
        Route::PowerShell(line) => {
            let mut c = Command::new("powershell.exe");
            let script = crate::shell::ps_script(line);
            c.args(["-NoProfile", "-NonInteractive", "-Command", script.as_str()]);
            c
        }
        Route::Wsl(line) => {
            let mut c = Command::new("wsl.exe");
            c.raw_arg(line);
            c
        }
        Route::Admin(line) => {
            // UAC: Windows pide permiso y abre una ventana elevada. Su salida no vuelve a esta consola.
            let inner = format!("/k {}", line).replace('\'', "''");
            let script = format!("Start-Process -FilePath cmd.exe -ArgumentList '{inner}' -Verb RunAs");
            let mut c = Command::new("powershell.exe");
            c.args(["-NoProfile", "-NonInteractive", "-Command", script.as_str()]);
            c
        }
        _ => return None,
    };
    cmd.creation_flags(CREATE_NO_WINDOW);
    Some(cmd)
}

/// En otros sistemas (solo para desarrollo y pruebas) se usa sh.
#[cfg(not(windows))]
fn build(route: &Route) -> Option<Command> {
    match route {
        Route::Cmd(line) | Route::PowerShell(line) | Route::Wsl(line) | Route::Admin(line) => {
            let mut c = Command::new("sh");
            c.args(["-c", line.as_str()]);
            Some(c)
        }
        _ => None,
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::time::{Duration, Instant};

    /// Ejecuta una linea y espera el final. Devuelve (salida, codigo).
    #[cfg_attr(windows, allow(dead_code))]
    fn run_and_wait(route: Route) -> (Vec<String>, Option<i32>) {
        let mut job = Job::start(&route, Path::new(".")).expect("arranque");
        let mut lines = Vec::new();
        let start = Instant::now();
        loop {
            for ev in job.poll() {
                match ev {
                    Event::Line { text, .. } => lines.push(text),
                    Event::Done(code) => return (lines, code),
                }
            }
            assert!(start.elapsed() < Duration::from_secs(15), "el comando no termino");
            thread::sleep(Duration::from_millis(20));
        }
    }

    #[cfg(not(windows))]
    #[test]
    fn captures_output_and_exit_code() {
        let (lines, code) = run_and_wait(Route::Cmd("echo hola; echo fin; exit 3".into()));
        assert_eq!(lines, vec!["hola".to_string(), "fin".to_string()]);
        assert_eq!(code, Some(3));
    }

    #[test]
    fn internal_routes_are_not_processes() {
        assert!(Job::start(&Route::Clear, Path::new(".")).is_err());
        assert!(Job::start(&Route::Empty, Path::new(".")).is_err());
    }
}

/// Ejecuta un programa corto y devuelve (exito, salida). Sin ventana en Windows.
pub fn capture(program: &str, args: &[&str]) -> Option<(bool, String)> {
    let mut cmd = Command::new(program);
    cmd.args(args).stdin(Stdio::null());
    #[cfg(windows)]
    {
        use std::os::windows::process::CommandExt;
        cmd.creation_flags(0x0800_0000);
    }
    let out = cmd.output().ok()?;
    let mut text = String::from_utf8_lossy(&out.stdout).to_string();
    text.push_str(&String::from_utf8_lossy(&out.stderr));
    Some((out.status.success(), text))
}
