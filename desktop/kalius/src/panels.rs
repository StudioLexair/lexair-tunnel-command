//! Secciones de la consola. Cada seccion dice si ya esta disponible o si llega en una fase futura.
use crate::boot::{adapter_line, route_line, Boot};
use eframe::egui::{self, RichText};

/// Secciones del panel lateral.
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Section {
    Inicio,
    Deteccion,
    Terminal,
    Herramientas,
    Ajustes,
}

impl Section {
    pub const ALL: [Section; 5] = [Section::Inicio, Section::Deteccion, Section::Terminal, Section::Herramientas, Section::Ajustes];

    pub fn title(self) -> &'static str {
        match self {
            Section::Inicio => "Inicio",
            Section::Deteccion => "Detección",
            Section::Terminal => "Terminal",
            Section::Herramientas => "Herramientas",
            Section::Ajustes => "Ajustes",
        }
    }

    /// Fase del catalogo en la que llega la seccion. None = ya disponible.
    pub fn pending_phase(self) -> Option<&'static str> {
        match self {
            Section::Inicio | Section::Deteccion | Section::Terminal => None,
            Section::Herramientas | Section::Ajustes => None,
        }
    }
}


/// Contenido de la seccion activa.
pub fn show(ui: &mut egui::Ui, section: Section, boot: &Boot) {
    ui.add_space(8.0);
    ui.heading(section.title());
    ui.add_space(4.0);
    if let Some(phase) = section.pending_phase() {
        ui.colored_label(crate::theme::warn(), format!("Pendiente · {phase}"));
        ui.label(RichText::new("Esta sección aún no está construida. Ya está planificada en docs/CATALOGO_MEJORAS.md.").color(crate::theme::muted()));
        return;
    }
    match section {
        Section::Inicio => inicio(ui, boot),
        Section::Deteccion => deteccion(ui, boot),
        Section::Herramientas => archivos(ui),
        _ => {}
    }
}

fn inicio(ui: &mut egui::Ui, boot: &Boot) {
    ui.label("Consola nativa para Windows. Clic derecho en cualquier zona para ver las acciones disponibles.");
    ui.add_space(12.0);
    match &boot.report {
        Some(r) => {
            let psi = if r.processes.is_empty() { "no detectado" } else { "detectado" };
            ui.colored_label(if r.processes.is_empty() { crate::theme::warn() } else { crate::theme::ok() }, format!("Psiphon: {psi}"));
            ui.label(RichText::new("Detectar no es lo mismo que tunelizar: el túnel aún no está implementado.").color(crate::theme::muted()));
        }
        None => {
            ui.label(RichText::new("Buscando Psiphon y redes…").color(crate::theme::muted()));
        }
    }
}

fn deteccion(ui: &mut egui::Ui, boot: &Boot) {
    let Some(r) = &boot.report else {
        ui.label(RichText::new("Todavía no hay resultados.").color(crate::theme::muted()));
        return;
    };
    ui.label(RichText::new("Procesos Psiphon").strong());
    if r.processes.is_empty() {
        ui.label(RichText::new("(ninguno)").color(crate::theme::muted()));
    }
    for p in &r.processes {
        ui.label(format!("{}  ·  PID {}", p.name, p.pid));
    }
    ui.add_space(8.0);
    ui.label(RichText::new("Puertos que responden").strong());
    if r.candidates.is_empty() {
        ui.label(RichText::new("(ninguno)").color(crate::theme::muted()));
    }
    for c in &r.candidates {
        ui.label(format!("{}  ·  {}  ·  {}", c.addr, c.socks, c.source));
    }
    ui.add_space(8.0);
    ui.label(RichText::new("Red").strong());
    for a in &r.adapters {
        ui.label(adapter_line(a));
    }
    if let Some(route) = &r.default_route {
        ui.label(route_line(route));
    }
    if !r.notes.is_empty() {
        ui.add_space(8.0);
        for n in &r.notes {
            ui.colored_label(crate::theme::warn(), n);
        }
    }
}

/// Explica que puede hacer la consola con archivos y codigo.
fn archivos(ui: &mut egui::Ui) {
    ui.label("En la Terminal:");
    ui.label("• Pega código: se detecta el lenguaje y puedes ejecutarlo o guardarlo como archivo.");
    ui.label("• Arrastra un archivo a la ventana: si es ejecutable (.exe, .bat, .ps1, .py, .js) pide confirmación con su SHA-256.");
    ui.label("• Otros archivos se escriben como ruta entre comillas.");
    ui.add_space(8.0);
    ui.label(RichText::new("Lenguajes reconocidos: Python, JavaScript, PowerShell, lote de Windows y Bash.").color(crate::theme::muted()));
}
