//! Terminal de GM Kalius: una sola consola propia. Escribes un comando, la app decide en que
//! interprete ejecutarlo (cmd, PowerShell, WSL) y la salida aparece aqui mismo. No abre otras ventanas.
use crate::hint;
use crate::run::{Event, Job};
use crate::shell::{self, Route};
use eframe::egui::{self, Color32, FontId, Key, Modifiers, RichText, ScrollArea, TextEdit};
use std::path::PathBuf;

const TEXT: Color32 = Color32::from_rgb(201, 209, 217);
const ACCENT: Color32 = Color32::from_rgb(88, 166, 255);
const MUTED: Color32 = Color32::from_rgb(139, 148, 158);
const ERROR: Color32 = Color32::from_rgb(248, 81, 73);
const OK: Color32 = Color32::from_rgb(63, 185, 80);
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
    history: Vec<String>,
    hist_pos: Option<usize>,
    job: Option<Job>,
    focus_next: bool,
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
            history: Vec::new(),
            hist_pos: None,
            job: None,
            focus_next: true,
        }
    }
}

impl TerminalState {
    /// Recoge la salida pendiente del comando en marcha. Se llama en cada fotograma.
    pub fn pump(&mut self) {
        let Some(job) = self.job.as_mut() else { return };
        for ev in job.poll() {
            match ev {
                Event::Line { err: false, text } => self.push(Entry::Out(text)),
                Event::Line { err: true, text } => self.push(Entry::Err(text)),
                Event::Done(code) => {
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

    fn push(&mut self, e: Entry) {
        self.log.push(e);
        if self.log.len() > MAX_LOG {
            let excess = self.log.len() - MAX_LOG;
            self.log.drain(..excess);
        }
    }

    /// Ejecuta la linea del campo de comando y la deja en el historial.
    fn submit(&mut self) {
        let line = self.input.trim().to_string();
        self.input.clear();
        self.hist_pos = None;
        if line.is_empty() {
            return;
        }
        self.history.push(line.clone());
        self.push(Entry::Prompt(format!("{} > {line}", self.cwd.display())));
        match shell::route(&line) {
            Route::Empty => {}
            Route::Clear => self.log.clear(),
            Route::Cd(arg) => self.change_dir(&arg),
            route => {
                if self.job.is_some() {
                    self.push(Entry::Info("Espera a que termine el comando actual.".into()));
                    return;
                }
                match Job::start(&route, &self.cwd) {
                    Ok(job) => self.job = Some(job),
                    Err(e) => self.push(Entry::Err(e)),
                }
            }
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
    fn history_step(&mut self, older: bool) {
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
}

/// Dibuja la terminal: salida con desplazamiento, ayuda y campo de comando.
pub fn show(ui: &mut egui::Ui, st: &mut TerminalState) {
    ui.add_space(4.0);
    let footer = 64.0;
    let mono = FontId::monospace(14.0);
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
                ui.label(text);
            }
        });
    hint::show(ui, &mut st.input);
    input_row(ui, st, &mono);
}

fn input_row(ui: &mut egui::Ui, st: &mut TerminalState, mono: &FontId) {
    let busy = st.job.is_some();
    ui.horizontal(|ui| {
        let prompt = if busy { "…" } else { ">" };
        ui.label(RichText::new(format!("{} {prompt}", st.cwd.display())).font(mono.clone()).color(OK));
        let edit = TextEdit::singleline(&mut st.input)
            .font(mono.clone())
            .desired_width(f32::INFINITY)
            .hint_text("escribe un comando…");
        let resp = ui.add(edit);
        if st.focus_next {
            resp.request_focus();
            st.focus_next = false;
        }
        if resp.has_focus() {
            if ui.input_mut(|i| i.consume_key(Modifiers::NONE, Key::Tab)) {
                if let Some(suffix) = hint::tab_completion(&st.input) {
                    st.input.push_str(&suffix);
                }
            }
            if ui.input_mut(|i| i.consume_key(Modifiers::NONE, Key::ArrowUp)) {
                st.history_step(true);
            }
            if ui.input_mut(|i| i.consume_key(Modifiers::NONE, Key::ArrowDown)) {
                st.history_step(false);
            }
        }
        if resp.lost_focus() && ui.input(|i| i.key_pressed(Key::Enter)) {
            st.submit();
            st.focus_next = true;
        }
    });
}
