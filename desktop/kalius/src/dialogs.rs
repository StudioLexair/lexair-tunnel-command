//! Dialogos de confirmacion de la terminal: nada se ejecuta ni se guarda sin pulsar un boton.
use crate::code::{self, Lang};
use crate::files;
use crate::risk;
use eframe::egui::{self, Align2, Color32, RichText};
use std::path::PathBuf;


/// Lo que espera una decision del usuario.
pub enum Pending {
    /// Texto pegado que parece codigo (o tiene varias lineas).
    Paste { text: String, found: Option<(Lang, u8)> },
    /// Archivo soltado en la consola.
    Drop { path: PathBuf, hash: Option<String>, signature: Option<String>, risks: Vec<String> },
    /// Comando que pide permiso de administrador (UAC).
    Admin { line: String },
}

/// Decision tomada en un dialogo.
pub enum Action {
    RunText(String, Lang),
    SaveText(String, &'static str),
    InsertText(String),
    RunFile(PathBuf),
    RunAdmin(String),
}

impl Pending {
    /// Prepara el dialogo de pegado. Calcula el hash de archivos al soltarlos, no aqui.
    pub fn paste(text: String) -> Pending {
        let found = code::detect(&text);
        Pending::Paste { text, found }
    }

    pub fn drop_file(path: PathBuf) -> Pending {
        let hash = files::sha256_hex(&path);
        let signature = files::signature(&path);
        // Solo se leen scripts de texto pequeños para buscar riesgos.
        let risks = match std::fs::metadata(&path) {
            Ok(m) if m.len() <= 1024 * 1024 && code::is_script(&path) => {
                std::fs::read_to_string(&path).map(|t| risk::risks(&t)).unwrap_or_default()
            }
            _ => Vec::new(),
        };
        Pending::Drop { path, hash, signature, risks }
    }

    pub fn admin(line: String) -> Pending {
        Pending::Admin { line }
    }
}

/// Muestra el dialogo pendiente. Devuelve la accion elegida, si la hay.
pub fn show(ctx: &egui::Context, pending: &mut Option<Pending>) -> Option<Action> {
    let p = pending.take()?;
    let mut action = None;
    let mut keep = true;
    egui::Window::new(title(&p))
        .collapsible(false)
        .resizable(false)
        .anchor(Align2::CENTER_CENTER, [0.0, 0.0])
        .show(ctx, |ui| match &p {
            Pending::Admin { line } => {
                ui.label(RichText::new(line.as_str()).monospace());
                ui.label("Windows pedirá permiso de administrador (UAC).");
                ui.label(RichText::new("El comando se abre en una ventana elevada; su salida no aparece en esta consola.").small().color(crate::theme::muted()));
                ui.horizontal(|ui| {
                    if ui.button("Pedir permiso y ejecutar").clicked() {
                        action = Some(Action::RunAdmin(line.clone()));
                    }
                    if ui.button("Cancelar").clicked() {
                        keep = false;
                    }
                });
            }
            Pending::Paste { text, found } => {
                risk_list(ui, &risk::risks(text));
                match found {
                    Some((lang, pct)) => ui.label(format!("Parece {} ({pct} % de confianza).", lang.name())),
                    None => ui.label("No reconozco el lenguaje; se trata como texto."),
                };
                preview(ui, text);
                ui.horizontal(|ui| {
                    if let Some((lang, _)) = found {
                        if ui.button("Ejecutar").clicked() {
                            action = Some(Action::RunText(text.clone(), *lang));
                        }
                        if ui.button("Guardar como archivo").clicked() {
                            action = Some(Action::SaveText(text.clone(), lang.ext()));
                        }
                    } else {
                        if ui.button("Guardar como .txt").clicked() {
                            action = Some(Action::SaveText(text.clone(), "txt"));
                        }
                        if ui.button("Insertar en la línea").clicked() {
                            action = Some(Action::InsertText(text.replace(['\r', '\n'], " ")));
                        }
                    }
                    if ui.button("Cancelar").clicked() {
                        keep = false;
                    }
                });
                ui.label(RichText::new("Revisa el código antes de ejecutarlo. Se ejecuta en la carpeta actual.").small().color(crate::theme::warn()));
            }
            Pending::Drop { path, hash, signature, risks } => {
                ui.label(RichText::new(path.display().to_string()).monospace());
                match hash {
                    Some(h) => ui.label(RichText::new(format!("SHA-256: {h}")).small().monospace().color(crate::theme::muted())),
                    None => ui.label(RichText::new("SHA-256: no calculado (archivo muy grande o ilegible)").small().color(crate::theme::muted())),
                };
                if let Some(sig) = signature {
                    ui.label(RichText::new(format!("Firma: {sig}")).small().color(crate::theme::muted()));
                }
                risk_list(ui, risks);
                ui.label("¿Ejecutar este archivo? Solo acepta si confías en su origen.");
                ui.horizontal(|ui| {
                    if ui.button("Ejecutar").clicked() {
                        action = Some(Action::RunFile(path.clone()));
                    }
                    if ui.button("Cancelar").clicked() {
                        keep = false;
                    }
                });
            }
        });
    if action.is_some() {
        keep = false;
    }
    if keep {
        *pending = Some(p);
    }
    action
}

fn title(p: &Pending) -> &'static str {
    match p {
        Pending::Paste { .. } => "Código pegado",
        Pending::Drop { .. } => "Ejecutar archivo",
        Pending::Admin { .. } => "Ejecutar como administrador",
    }
}

/// Primeras lineas del texto pegado.
fn preview(ui: &mut egui::Ui, text: &str) {
    let shown: Vec<&str> = text.lines().take(8).collect();
    let mut body = shown.join("\n");
    if text.lines().count() > 8 {
        body.push_str("\n…");
    }
    egui::Frame::none().fill(Color32::from_rgb(13, 17, 23)).inner_margin(6.0).show(ui, |ui| {
        ui.label(RichText::new(body).monospace().small());
    });
}

/// Avisos de riesgo, si hay.
fn risk_list(ui: &mut egui::Ui, risks: &[String]) {
    if risks.is_empty() {
        return;
    }
    ui.label(RichText::new("Atención, revisa estas líneas:").color(crate::theme::warn()));
    for r in risks {
        ui.label(RichText::new(format!("• {r}")).small().color(crate::theme::warn()));
    }
}
