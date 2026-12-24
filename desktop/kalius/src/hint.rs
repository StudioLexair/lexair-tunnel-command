//! Ayuda bajo el campo de comando: sugerencias, correccion con boton, parecidos, ayuda de opciones
//! y prediccion por carpeta. Solo muestra texto; la correccion cambia el campo solo al pulsar el boton.
use crate::catalog;
use crate::paths;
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

/// Texto que Tab escribe para el comando: la parte que falta del primer comando sugerido.
pub fn tab_completion(line: &str) -> Option<String> {
    let word = command_word(line)?;
    let cand = suggest::suggestions(word, 1).into_iter().next()?;
    suggest::completion_suffix(word, cand)
}

/// Muestra la ayuda de la linea actual. `predicted` es el comando mas usado en esta carpeta.
pub fn show(ui: &mut egui::Ui, input: &mut String, predicted: Option<&str>) {
    let text = input.trim().to_string();
    if text.is_empty() {
        if let Some(p) = predicted {
            ui.label(RichText::new(format!("Tab: usar «{p}» (lo que más usas en esta carpeta)")).small().color(MUTED));
        }
        return;
    }
    let words: Vec<&str> = text.split_whitespace().collect();
    let argument_position = words.len() >= 2 || input.ends_with(char::is_whitespace);
    if argument_position {
        // Opciones de un comando conocido (-m, /all...). Las rutas las completa Tab.
        if let Some(last) = words.last().filter(|w| (w.starts_with('-') || w.starts_with('/')) && words.len() >= 2) {
            if let Some(h) = catalog::flag_help(words[0], last) {
                ui.label(RichText::new(format!("{last}: {h}")).small().color(MUTED));
            }
        }
        return;
    }
    let word = words[0];
    if let Some(cand) = suggest::suggestions(word, 1).into_iter().next() {
        ui.label(RichText::new(format!("Tab para completar: {cand}")).small().color(MUTED));
        return;
    }
    if let Some(fix) = suggest::correction_in(word, paths::path_programs()) {
        ui.horizontal(|ui| {
            ui.label(RichText::new(format!("¿Quisiste decir «{fix}»?")).small().color(MUTED));
            if ui.small_button(RichText::new(format!("Corregir a {fix}")).color(ACCENT)).clicked() {
                *input = fix;
            }
        });
        return;
    }
    let similar = suggest::fuzzy(word, 4);
    if !similar.is_empty() {
        ui.label(RichText::new(format!("Parecidos: {}", similar.join(", "))).small().color(MUTED));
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
