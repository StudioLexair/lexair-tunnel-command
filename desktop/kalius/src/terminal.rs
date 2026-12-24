//! Terminal de GM Kalius: una sola consola propia. Escribes un comando, la app decide en que
//! interprete ejecutarlo (cmd, PowerShell, WSL) y la salida aparece aqui mismo. No abre otras ventanas.
use crate::alias;
use crate::ansi;
use crate::catalog;
use crate::code;
use crate::notify;
use crate::prefs;
use crate::history;
use crate::hsearch;
use crate::dialogs::{self, Action, Pending};
use crate::files;
use crate::hint;
use crate::intake;
use crate::run::{Event, Job};
use crate::shell::{self, Route};
use eframe::egui::{self, Color32, FontId, RichText, ScrollArea};
use std::collections::VecDeque;
use std::fs;
use std::path::{Path, PathBuf};
use std::time::Instant;

const TEXT: Color32 = Color32::from_rgb(201, 209, 217);
const ACCENT: Color32 = Color32::from_rgb(88, 166, 255);
const MUTED: Color32 = Color32::from_rgb(139, 148, 158);
const ERROR: Color32 = Color32::from_rgb(248, 81, 73);
pub const OK: Color32 = Color32::from_rgb(63, 185, 80);
/// Lineas maximas que se guardan en pantalla.
const MAX_LOG: usize = 5000;

/// Una linea de la salida.
pub enum Entry {
    Prompt(String),
    Out(String),
    Err(String),
    Info(String),
}

/// Estado de la terminal.
pub struct TerminalState {
    pub cwd: PathBuf,
    pub input: String,
    pub log: Vec<Entry>,
    pub pending: Option<Pending>,
    pub history: Vec<String>,
    hist_pos: Option<usize>,
    job: Option<Job>,
    pub focus_next: bool,
    pub search: hsearch::Search,
    hist_path: PathBuf,
    /// Comando en marcha, para guardarlo en el historial al terminar.
    record: Option<Running>,
    /// Comando mas usado en la carpeta actual (prediccion, 2.7) y la carpeta de la que se calculo.
    pub predicted: Option<String>,
    pred_dir: String,
    /// Comandos de un script (.ltc) pendientes, uno a la vez.
    queue: VecDeque<String>,
}

/// Datos del comando en marcha que se guardan al terminar.
struct Running {
    dir: String,
    line: String,
    start: Instant,
    when: u64,
}

impl Default for TerminalState {
    fn default() -> Self {
        let cwd = std::env::var_os("USERPROFILE")
            .or_else(|| std::env::var_os("HOME"))
            .map(PathBuf::from)
            .unwrap_or_else(|| PathBuf::from("."));
        TerminalState {
            cwd,
            input: String::new(),
            log: vec![Entry::Info("GM Kalius · escribe un comando. cmd, PowerShell y WSL se detectan solos.".into())],
            pending: None,
            history: Vec::new(),
            hist_pos: None,
            job: None,
            focus_next: true,
            search: hsearch::Search::default(),
            hist_path: history::path(),
            record: None,
            predicted: None,
            pred_dir: String::new(),
            queue: VecDeque::new(),
        }
    }
}

impl TerminalState {
    /// Recoge la salida pendiente del comando en marcha. Se llama en cada fotograma.
    pub fn pump(&mut self) {
        self.advance_queue();
        let Some(job) = self.job.as_mut() else { return };
        for ev in job.poll() {
            match ev {
                Event::Line { err: false, text } => self.push(Entry::Out(ansi::strip(&text))),
                Event::Line { err: true, text } => self.push(Entry::Err(ansi::strip(&text))),
                Event::Done(code) => {
                    self.save_record(code);
                    if code != Some(0) && !self.queue.is_empty() {
                        self.queue.clear();
                        self.push(Entry::Info("Script detenido: el comando anterior no terminó bien.".into()));
                    }
                    let msg = match code {
                        Some(0) => "listo".to_string(),
                        Some(c) => format!("terminó con código {c}"),
                        None => "terminó sin código de salida".to_string(),
                    };
                    self.push(Entry::Info(msg));
                    self.job = None;
                    break;
                }
            }
        }
    }

    /// Recalcula la prediccion si cambio la carpeta o el historial.
    pub fn refresh_predicted(&mut self) {
        let dir = self.cwd.display().to_string();
        self.predicted = history::predict(&history::load(&self.hist_path), &dir);
        self.pred_dir = dir;
    }

    /// Linea informativa en la salida (la usa la pestana para listar opciones de Tab).
    pub fn note(&mut self, text: &str) {
        self.push(Entry::Info(text.to_string()));
    }

    /// Lanza el siguiente comando del script, si no hay otro en marcha.
    fn advance_queue(&mut self) {
        if self.job.is_none() {
            if let Some(next) = self.queue.pop_front() {
                self.run_line(&next);
            }
        }
    }

    /// Carga un script .ltc: un comando por linea (las lineas con # son comentarios).
    pub fn queue_script(&mut self, path: &Path) {
        match fs::read_to_string(path) {
            Ok(text) => {
                self.queue = text
                    .lines()
                    .map(str::trim)
                    .filter(|l| !l.is_empty() && !l.starts_with('#'))
                    .map(String::from)
                    .collect();
                let n = self.queue.len();
                self.push(Entry::Info(format!("Script {} ({n} comandos)", path.display())));
            }
            Err(e) => self.push(Entry::Err(format!("No se pudo leer el script: {e}"))),
        }
    }

    /// Guarda el comando terminado en el historial persistente y avisa si fue largo.
    fn save_record(&mut self, code: Option<i32>) {
        let Some(r) = self.record.take() else { return };
        let e = history::Entry { when: r.when, dir: r.dir, line: r.line, code, ms: r.start.elapsed().as_millis() as u64 };
        // Si no se puede escribir el historial, el comando igualmente ya se ejecuto: no se interrumpe nada.
        let _ = history::append(&self.hist_path, &e);
        if e.ms >= 10_000 && prefs::flag("notify") {
            notify::toast("GM Kalius", &format!("Terminó: {}", e.line));
        }
    }

    fn push(&mut self, e: Entry) {
        self.log.push(e);
        if self.log.len() > MAX_LOG {
            let excess = self.log.len() - MAX_LOG;
            self.log.drain(..excess);
        }
    }

    /// Ejecuta la linea del campo de comando y la deja en el historial.
    pub fn submit(&mut self) {
        let line = self.input.trim().to_string();
        self.input.clear();
        self.hist_pos = None;
        // El historial cambia con cada comando: la prediccion se recalcula al mostrar.
        self.pred_dir.clear();
        if line.is_empty() {
            return;
        }
        let line = alias::expand(&line, &alias::load(&files::data_dir().join("aliases.txt")));
        self.history.push(line.clone());
        self.push(Entry::Prompt(format!("{} > {line}", self.cwd.display())));
        match shell::route(&line) {
            Route::Empty => {}
            Route::Clear => self.log.clear(),
            Route::Cd(arg) => self.change_dir(&arg),
            Route::History(json) => self.show_history(json),
            Route::Explain(text) => {
                for l in catalog::explain(&text) {
                    self.push(Entry::Out(l));
                }
            }
            // Administrador: nunca se ejecuta sin el dialogo de confirmacion.
            Route::Admin(cmd) => self.pending = Some(Pending::admin(cmd)),
            route => self.run_route(route, &line),
        }
    }

    /// Ejecuta una linea ya preparada (por ejemplo, la instalacion de winget que el usuario aprobo).
    pub fn run_line(&mut self, line: &str) {
        self.input = line.to_string();
        self.submit();
    }

    fn run_route(&mut self, route: Route, label: &str) {
        if self.job.is_some() {
            self.push(Entry::Info("Espera a que termine el comando actual.".into()));
            return;
        }
        match Job::start(&route, &self.cwd) {
            Ok(job) => {
                self.job = Some(job);
                self.record = Some(Running {
                    dir: self.cwd.display().to_string(),
                    line: label.to_string(),
                    start: Instant::now(),
                    when: std::time::SystemTime::now()
                        .duration_since(std::time::UNIX_EPOCH)
                        .map(|d| d.as_secs())
                        .unwrap_or(0),
                });
            }
            Err(e) => self.push(Entry::Err(e)),
        }
    }

    /// `historial`: ultimos 50 comandos, o todo en JSON con --json.
    fn show_history(&mut self, json: bool) {
        let entries = history::load(&self.hist_path);
        if json {
            self.push(Entry::Out(history::as_json(&entries)));
            return;
        }
        if entries.is_empty() {
            self.push(Entry::Info("Sin historial todavía.".into()));
        }
        let start = entries.len().saturating_sub(50);
        for e in &entries[start..] {
            let code = e.code.map(|c| format!(" · código {c}")).unwrap_or_default();
            self.push(Entry::Out(format!("{}  {} > {}{code}", e.when, e.dir, e.line)));
        }
    }

    fn change_dir(&mut self, arg: &str) {
        if arg.is_empty() {
            let shown = self.cwd.display().to_string();
            self.push(Entry::Info(shown));
            return;
        }
        let target = shell::resolve_cd(&self.cwd, arg);
        if target.is_dir() {
            self.cwd = target;
        } else {
            self.push(Entry::Err(format!("No se encuentra la carpeta: {}", target.display())));
        }
    }

    /// Flechas arriba/abajo recorren el historial de comandos.
    pub fn history_step(&mut self, older: bool) {
        if self.history.is_empty() {
            return;
        }
        let next = match (self.hist_pos, older) {
            (None, true) => self.history.len() - 1,
            (None, false) => return,
            (Some(i), true) => i.saturating_sub(1),
            (Some(i), false) if i + 1 < self.history.len() => i + 1,
            (Some(_), false) => {
                self.hist_pos = None;
                self.input.clear();
                return;
            }
        };
        self.hist_pos = Some(next);
        self.input = self.history[next].clone();
    }

    /// Aplica la decision del usuario en un dialogo.
    fn apply(&mut self, action: Action) {
        match action {
            Action::RunText(text, lang) => {
                let dir = files::scratch_dir();
                match files::save_snippet(&dir, &text, lang.ext()) {
                    Ok(path) => match code::script_route(&path) {
                        Some(route) => {
                            self.push(Entry::Info(format!("Ejecutando {} desde {}", lang.name(), path.display())));
                            self.run_route(route, &path.display().to_string());
                        }
                        None => self.push(Entry::Err("No hay intérprete para este lenguaje.".into())),
                    },
                    Err(e) => self.push(Entry::Err(format!("No se pudo guardar el fragmento: {e}"))),
                }
            }
            Action::SaveText(text, ext) => match files::save_snippet(&self.cwd, &text, ext) {
                Ok(path) => self.push(Entry::Info(format!("Guardado en {}", path.display()))),
                Err(e) => self.push(Entry::Err(format!("No se pudo guardar: {e}"))),
            },
            Action::InsertText(text) => self.input.push_str(&text),
            Action::RunAdmin(line) => match Job::start(&Route::Admin(line.clone()), &self.cwd) {
                Ok(_) => self.push(Entry::Info(format!("Pedido permiso de administrador para: {line}"))),
                Err(e) => self.push(Entry::Err(e)),
            },
            Action::RunFile(path) => match code::script_route(&path) {
                Some(route) => {
                    self.push(Entry::Info(format!("Ejecutando {}", path.display())));
                    self.run_route(route, &path.display().to_string());
                }
                None => self.push(Entry::Err("Este tipo de archivo no se puede ejecutar.".into())),
            },
        }
    }

    /// Texto de toda la salida, para copiarlo.
    fn log_text(&self) -> String {
        self.log
            .iter()
            .map(|e| match e {
                Entry::Prompt(t) | Entry::Out(t) | Entry::Err(t) | Entry::Info(t) => t.as_str(),
            })
            .collect::<Vec<_>>()
            .join("\n")
    }
}

/// Dibuja la terminal: dialogos, salida con desplazamiento y campo de comando.
pub fn show(ui: &mut egui::Ui, st: &mut TerminalState) {
    let ctx = ui.ctx().clone();
    intake::handle(&ctx, st);
    if let Some(line) = hsearch::show(&ctx, &mut st.search) {
        st.input = line;
        st.focus_next = true;
    }
    if let Some(action) = dialogs::show(&ctx, &mut st.pending) {
        st.apply(action);
    }
    ui.add_space(4.0);
    let mono = FontId::monospace(14.0);
    let busy = st.job.is_some();
    if st.pred_dir != st.cwd.display().to_string() {
        st.refresh_predicted();
    }
    ui.horizontal(|ui| {
        if ui.small_button("Copiar salida").clicked() {
            ctx.copy_text(st.log_text());
        }
        ui.label(RichText::new(if busy { "ejecutando…" } else { "" }).small().color(MUTED));
    });
    let footer = 64.0;
    ScrollArea::vertical()
        .stick_to_bottom(true)
        .auto_shrink([false, false])
        .max_height((ui.available_height() - footer).max(60.0))
        .show(ui, |ui| {
            for e in &st.log {
                let text = match e {
                    Entry::Prompt(t) => RichText::new(t).font(mono.clone()).color(ACCENT).strong(),
                    Entry::Out(t) => RichText::new(t).font(mono.clone()).color(TEXT),
                    Entry::Err(t) => RichText::new(t).font(mono.clone()).color(ERROR),
                    Entry::Info(t) => RichText::new(t).font(mono.clone()).color(MUTED),
                };
                // Texto seleccionable con el raton (y copiable con Ctrl+C).
                ui.add(egui::Label::new(text).selectable(true));
            }
        });
    hint::show(ui, &mut st.input, st.predicted.as_deref());
    intake::input_row(ui, st, &mono, busy);
}
