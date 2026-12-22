//! Seccion Terminal: dibuja la pantalla virtual de una sesion y envia el teclado al proceso.
use crate::hint;
use crate::keys::{key_bytes, to_rgb};
use crate::session::Session;
use eframe::egui::{self, Align2, Color32, Event, FontId, Key, Pos2, Rect, Sense, Stroke, Vec2};

const FONT_SIZE: f32 = 14.0;
const CURSOR: Color32 = Color32::from_rgb(88, 166, 255);
const MUTED: Color32 = Color32::from_rgb(139, 148, 158);

/// Estado de la seccion: una sesion activa y el ultimo error al arrancar.
#[derive(Default)]
pub struct TerminalState {
    pub session: Option<Session>,
    pub last_error: Option<String>,
    /// Texto que el usuario ha escrito en la linea actual (para autocompletar y corregir).
    pub line: String,
}

impl TerminalState {
    /// Lee la salida pendiente de la sesion activa. Se llama en cada fotograma.
    pub fn pump(&mut self) {
        if let Some(s) = self.session.as_mut() {
            s.pump();
        }
    }

    /// Arranca un programa en una sesion nueva (reemplaza la anterior, que se cierra).
    pub fn start(&mut self, program: &str, args: &[&str]) {
        self.line.clear();
        // Tamano inicial razonable; se ajusta al tamano real de la ventana en el primer fotograma.
        match Session::spawn(program, args, 30, 120) {
            Ok(s) => {
                self.session = Some(s);
                self.last_error = None;
            }
            Err(e) => {
                self.session = None;
                self.last_error = Some(e);
            }
        }
    }
}

/// Dibuja la seccion Terminal completa.
pub fn show(ui: &mut egui::Ui, state: &mut TerminalState) {
    ui.add_space(4.0);
    if state.session.is_none() {
        start_menu(ui, state);
        return;
    }
    let exited = state.session.as_ref().map(|s| s.exited).unwrap_or(true);
    if let Some(session) = state.session.as_mut() {
        toolbar(ui, session);
        if !exited {
            hint::show(ui, session, &mut state.line);
        }
    }
    if exited {
        ui.colored_label(MUTED, "La sesión terminó. Elige otra shell o reinicia esta.");
        if let Some(err) = &state.last_error {
            ui.colored_label(Color32::from_rgb(248, 81, 73), err);
        }
        return;
    }
    if let Some(session) = state.session.as_mut() {
        view(ui, session, &mut state.line);
    }
}

fn start_menu(ui: &mut egui::Ui, state: &mut TerminalState) {
    ui.heading("Terminal");
    ui.add_space(6.0);
    ui.label(egui::RichText::new("Elige una shell. Se abre dentro de la ventana, con su propio pseudo-terminal.").color(MUTED));
    ui.add_space(10.0);
    if ui.button("Abrir cmd").clicked() {
        state.start("cmd.exe", &[]);
    }
    if ui.button("Abrir PowerShell (Windows PowerShell 5.1)").clicked() {
        state.start("powershell.exe", &["-NoLogo"]);
    }
    if ui.button("Abrir PowerShell 7 (pwsh, si está instalado)").clicked() {
        state.start("pwsh.exe", &["-NoLogo"]);
    }
    if ui.button("Abrir WSL").clicked() {
        state.start("wsl.exe", &[]);
    }
    if let Some(err) = &state.last_error {
        ui.add_space(8.0);
        ui.colored_label(Color32::from_rgb(248, 81, 73), err);
    }
}

fn toolbar(ui: &mut egui::Ui, session: &mut Session) {
    ui.horizontal(|ui| {
        if ui.button("Cerrar sesión").clicked() {
            session.kill();
        }
        if ui.button("Ir al final").clicked() {
            session.parser.set_scrollback(0);
        }
        ui.label(egui::RichText::new(format!("{} x {}", session.size.1, session.size.0)).color(MUTED).small());
    });
    ui.add_space(4.0);
}

/// Pinta la pantalla virtual y recoge el teclado mientras el widget tiene el foco.
fn view(ui: &mut egui::Ui, session: &mut Session, line: &mut String) {
    let font = FontId::monospace(FONT_SIZE);
    let cell_w = ui.fonts(|f| f.glyph_width(&font, 'M'));
    let cell_h = ui.fonts(|f| f.row_height(&font));
    let avail = ui.available_size();
    let rows = ((avail.y / cell_h).floor() as u16).max(4);
    let cols = ((avail.x / cell_w).floor() as u16).max(20);
    session.resize(rows, cols);

    let size = Vec2::new(cols as f32 * cell_w, rows as f32 * cell_h);
    let (rect, resp) = ui.allocate_exact_size(size, Sense::click());
    if resp.clicked() || !resp.has_focus() {
        resp.request_focus();
    }
    paint(ui, rect, session, cell_w, cell_h, &font);
    handle_input(ui, session, &resp, cell_h, line);
}

fn paint(ui: &egui::Ui, rect: Rect, session: &Session, cell_w: f32, cell_h: f32, font: &FontId) {
    let painter = ui.painter_at(rect);
    let screen = session.parser.screen();
    let (rows, cols) = screen.size();
    painter.rect_filled(rect, 0.0, Color32::from_rgb(12, 12, 12));
    for r in 0..rows {
        for c in 0..cols {
            let Some(cell) = screen.cell(r, c) else { continue };
            let min = Pos2::new(rect.left() + c as f32 * cell_w, rect.top() + r as f32 * cell_h);
            let cell_rect = Rect::from_min_size(min, Vec2::new(cell_w, cell_h));
            let bg = to_rgb(cell.bgcolor(), false);
            if bg != Color32::from_rgb(12, 12, 12) {
                painter.rect_filled(cell_rect, 0.0, bg);
            }
            let text = cell.contents();
            if !text.is_empty() {
                painter.text(min, Align2::LEFT_TOP, text, font.clone(), to_rgb(cell.fgcolor(), true));
            }
        }
    }
    if !screen.hide_cursor() && screen.scrollback() == 0 {
        let (cr, cc) = screen.cursor_position();
        let min = Pos2::new(rect.left() + cc as f32 * cell_w, rect.top() + cr as f32 * cell_h);
        painter.rect_stroke(Rect::from_min_size(min, Vec2::new(cell_w, cell_h)), 0.0, Stroke::new(1.5, CURSOR));
    }
}

/// Teclado, pegado y rueda del raton. Solo actua si el widget tiene el foco.
fn handle_input(ui: &egui::Ui, session: &mut Session, resp: &egui::Response, cell_h: f32, line: &mut String) {
    if !resp.has_focus() {
        return;
    }
    let events = ui.input(|i| i.events.clone());
    for ev in events {
        match ev {
            Event::Text(text) => {
                line.push_str(&text);
                session.write(text.as_bytes());
            }
            Event::Paste(text) => {
                line.push_str(&text);
                session.write(text.as_bytes());
            }
            Event::Key { key: Key::Tab, pressed: true, .. } => {
                // Tab completa el comando sugerido; si no hay sugerencia, va a la shell tal cual.
                match hint::tab_completion(line) {
                    Some(suffix) => {
                        line.push_str(&suffix);
                        session.write(suffix.as_bytes());
                    }
                    None => session.write(b"\t"),
                }
            }
            Event::Key { key, pressed: true, modifiers, .. } => {
                match key {
                    Key::Enter => line.clear(),
                    Key::Backspace => {
                        line.pop();
                    }
                    _ if modifiers.ctrl => line.clear(),
                    _ => {}
                }
                if let Some(bytes) = key_bytes(key, modifiers.ctrl) {
                    session.write(&bytes);
                }
            }
            _ => {}
        }
    }
    let scroll = ui.input(|i| i.raw_scroll_delta.y);
    if resp.hovered() && scroll.abs() > 0.0 {
        let lines = (scroll / cell_h).round() as i32;
        if lines != 0 {
            session.scroll(-lines * 3);
        }
    }
}
