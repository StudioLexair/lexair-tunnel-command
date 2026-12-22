//! Barra de ayuda de la terminal: autocompletado (Tab) y correccion con confirmacion.
//! Solo se sugiere la primera palabra (el comando). Nada se escribe en la shell sin accion del usuario.
use crate::session::Session;
use crate::suggest;
use eframe::egui::{self, Color32, RichText};

const MUTED: Color32 = Color32::from_rgb(139, 148, 158);
const ACCENT: Color32 = Color32::from_rgb(88, 166, 255);

/// La linea actual, si es una sola palabra (sin espacios) y no esta vacia.
pub fn command_word(line: &str) -> Option<&str> {
    if line.is_empty() || line.contains(char::is_whitespace) {
        None
    } else {
        Some(line)
    }
}

/// Texto que Tab escribe: la parte que falta del primer comando sugerido.
pub fn tab_completion(line: &str) -> Option<String> {
    let word = command_word(line)?;
    let cand = suggest::suggestions(word, 1).into_iter().next()?;
    suggest::completion_suffix(word, cand)
}

/// Muestra la sugerencia o la correccion. La correccion solo escribe al pulsar el boton.
pub fn show(ui: &mut egui::Ui, session: &mut Session, line: &mut String) {
    let Some(word) = command_word(line).map(str::to_string) else {
        return;
    };
    if let Some(cand) = suggest::suggestions(&word, 1).into_iter().next() {
        ui.label(RichText::new(format!("Tab para completar: {cand}")).small().color(MUTED));
        return;
    }
    if let Some(fix) = suggest::correction(&word) {
        ui.horizontal(|ui| {
            ui.label(RichText::new(format!("¿Quisiste decir «{fix}»?")).small().color(MUTED));
            if ui.small_button(RichText::new(format!("Corregir a {fix}")).color(ACCENT)).clicked() {
                // Borra la palabra escrita (retroceso por cada caracter) y escribe la correccion.
                let mut bytes = vec![0x08u8; word.chars().count()];
                bytes.extend_from_slice(fix.as_bytes());
                session.write(&bytes);
                *line = fix.to_string();
            }
        });
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_first_word_is_considered() {
        assert_eq!(command_word("gi"), Some("gi"));
        assert_eq!(command_word("git status"), None);
        assert_eq!(command_word(""), None);
    }

    #[test]
    fn tab_completes_with_missing_suffix() {
        assert_eq!(tab_completion("ech").as_deref(), Some("o"));
        assert_eq!(tab_completion("echo hola"), None);
        assert_eq!(tab_completion("zzz"), None);
    }
}
