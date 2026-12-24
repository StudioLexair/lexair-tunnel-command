//! Busqueda en el historial con Ctrl+R (catalogo 1.6): lista los comandos que contienen el texto.
use crate::history::{self, Entry};
use eframe::egui::{self, Align2, Key, RichText, TextEdit};

/// Estado de la busqueda. Se abre con Ctrl+R en la terminal.
#[derive(Default)]
pub struct Search {
    pub open: bool,
    query: String,
    entries: Vec<Entry>,
}

impl Search {
    pub fn open(&mut self) {
        self.open = true;
        self.query.clear();
        self.entries = history::load(&history::path());
    }
}

/// Dibuja la busqueda. Devuelve el comando elegido (y cierra la busqueda).
pub fn show(ctx: &egui::Context, st: &mut Search) -> Option<String> {
    if !st.open {
        return None;
    }
    let mut chosen = None;
    let mut close = ctx.input(|i| i.key_pressed(Key::Escape));
    egui::Window::new("Buscar en el historial (Ctrl+R)")
        .collapsible(false)
        .anchor(Align2::CENTER_TOP, [0.0, 80.0])
        .fixed_size([620.0, 360.0])
        .show(ctx, |ui| {
            let resp = ui.add(TextEdit::singleline(&mut st.query).desired_width(f32::INFINITY).hint_text("texto a buscar…"));
            resp.request_focus();
            let matches = history::search(&st.entries, &st.query, 12);
            if ctx.input(|i| i.key_pressed(Key::Enter)) {
                chosen = matches.first().map(|e| e.line.clone());
            }
            if matches.is_empty() {
                ui.label(RichText::new("Sin coincidencias.").weak());
            }
            for e in matches {
                let code = e.code.map(|c| format!(" · código {c}")).unwrap_or_default();
                if ui.selectable_label(false, format!("{}  ({}{code})", e.line, e.dir)).clicked() {
                    chosen = Some(e.line.clone());
                }
            }
        });
    if chosen.is_some() {
        close = true;
    }
    if close {
        st.open = false;
    }
    chosen
}
