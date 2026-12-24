//! Entrada de la terminal: texto pegado que parece codigo o tiene varias lineas, y archivos soltados.
//! Un pegado normal de una sola linea sigue siendo el de siempre (se inserta donde esta el cursor).
use crate::code;
use crate::dialogs::Pending;
use crate::terminal::TerminalState;
use eframe::egui::{self, Event, Id, Key, Modifiers, TextEdit};
use std::path::Path;

/// Identificador fijo del campo de comando.
pub fn input_id() -> Id {
    Id::new("gm-kalius-cmd")
}

/// Decide si un pegado merece el dialogo (varias lineas o codigo reconocible).
fn needs_dialog(text: &str) -> bool {
    text.contains('\n') || code::detect(text).is_some_and(|(_, pct)| pct >= 40)
}

/// Si el campo tiene el foco y se pega algo que necesita dialogo, lo retira de la entrada y lo devuelve.
fn take_paste(ctx: &egui::Context) -> Option<String> {
    if !ctx.memory(|m| m.has_focus(input_id())) {
        return None;
    }
    ctx.input_mut(|i| {
        let pos = i.events.iter().position(|e| matches!(e, Event::Paste(t) if needs_dialog(t)))?;
        match i.events.remove(pos) {
            Event::Paste(t) => Some(t),
            _ => None,
        }
    })
}

/// Rutas de los archivos soltados en la ventana desde el ultimo fotograma.
fn dropped(ctx: &egui::Context) -> Vec<std::path::PathBuf> {
    ctx.input_mut(|i| std::mem::take(&mut i.raw.dropped_files)).into_iter().filter_map(|f| f.path).collect()
}

/// Procesa pegado y soltado antes de dibujar el campo.
pub fn handle(ctx: &egui::Context, st: &mut TerminalState) {
    if let Some(text) = take_paste(ctx) {
        st.pending = Some(Pending::paste(text));
    }
    for path in dropped(ctx) {
        if crate::code::is_runnable(&path) {
            st.pending = Some(Pending::drop_file(path));
        } else {
            // Un archivo que no se puede ejecutar se escribe como ruta entre comillas.
            st.input.push_str(&format!("\"{}\" ", quoted(&path)));
        }
    }
}

fn quoted(path: &Path) -> String {
    path.display().to_string()
}

/// Fila del comando: prompt, campo de texto, historial con flechas y Tab.
pub fn input_row(ui: &mut egui::Ui, st: &mut TerminalState, mono: &egui::FontId, busy: bool) {
    ui.horizontal(|ui| {
        let prompt = if busy { "…" } else { ">" };
        ui.label(egui::RichText::new(format!("{} {prompt}", st.cwd.display())).font(mono.clone()).color(crate::terminal::OK));
        let edit = TextEdit::singleline(&mut st.input)
            .id(input_id())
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
                complete(st);
            }
            if ui.input_mut(|i| i.consume_key(Modifiers::CTRL, Key::R)) {
                st.search.open();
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

/// Tab: vacio = usar la prediccion; primera palabra = comando; despues = ruta (2.5).
fn complete(st: &mut TerminalState) {
    if st.input.trim().is_empty() {
        if let Some(p) = st.predicted.clone() {
            st.input = p;
        }
    } else if crate::hint::command_word(&st.input).is_some() {
        if let Some(suffix) = crate::hint::tab_completion(&st.input) {
            st.input.push_str(&suffix);
        }
    } else {
        match crate::paths::tab_path(&st.input, &st.cwd) {
            crate::paths::PathTab::Replace(line) => st.input = line,
            crate::paths::PathTab::Many(names) => st.note(&names.join("   ")),
            crate::paths::PathTab::Nothing => {}
        }
    }
}
