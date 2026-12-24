//! Pestanas (catalogo 1.4): varias sesiones de la terminal, cada una con su carpeta y su comando.
use crate::terminal::{self, TerminalState};
use eframe::egui::{self, RichText};

/// Barra de pestanas y la pestana activa.
pub fn show(ui: &mut egui::Ui, tabs: &mut Vec<TerminalState>, active: &mut usize) {
    ui.horizontal(|ui| {
        let mut close = None;
        for (i, t) in tabs.iter().enumerate() {
            let name = t.cwd.file_name().map(|n| n.to_string_lossy().to_string()).unwrap_or_else(|| t.cwd.display().to_string());
            if ui.selectable_label(i == *active, name).clicked() {
                *active = i;
            }
            if ui.small_button("×").on_hover_text("Cerrar pestaña (termina sus procesos)").clicked() {
                close = Some(i);
            }
            ui.add_space(6.0);
        }
        if ui.button(RichText::new("+ nueva").strong()).clicked() {
            let cwd = tabs.get(*active).map(|t| t.cwd.clone());
            let mut t = TerminalState::default();
            if let Some(c) = cwd {
                t.cwd = c;
            }
            tabs.push(t);
            *active = tabs.len() - 1;
        }
        if let Some(i) = close {
            // Soltar la pestana cierra sus procesos (JobGuard). Siempre queda al menos una.
            tabs.remove(i);
            if tabs.is_empty() {
                tabs.push(TerminalState::default());
            }
            *active = (*active).min(tabs.len() - 1);
        }
    });
    ui.separator();
    if let Some(tab) = tabs.get_mut(*active) {
        terminal::show(ui, tab);
    }
}
