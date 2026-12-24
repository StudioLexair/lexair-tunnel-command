//! GM Kalius: consola nativa para Windows. Rust puro con egui: sin navegador ni web.
//!
//! Estructura:
//! - `boot`: arranque real (comprobaciones en segundo plano) y registro.
//! - `panels`: secciones de la consola y su estado (disponible o pendiente de fase).
//! - `main`: ventana, pantalla de carga, panel lateral animado y menu contextual.
#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

mod boot;
mod status;
mod theme;
mod code;
mod dialogs;
mod files;
mod hint;
mod intake;
mod keys;
mod panels;
mod risk;
mod alias;
mod envpath;
mod notify;
mod prefs;
mod winext;
mod catalog;
mod paths;
mod ansi;
mod history;
mod hsearch;
mod jobobj;
mod tabs;
mod run;
mod session;
mod settings;
mod shell;
mod suggest;
mod terminal;
mod deps;
mod winint;

use boot::{Boot, TOTAL_STEPS};
use eframe::egui::{self, Color32, Pos2, RichText, Sense, Stroke, Vec2};
use panels::Section;
use std::time::{Duration, Instant};

const DRAWER_WIDTH: f32 = 230.0;

/// Como se abrio la app: desde una carpeta (menu del Explorador) o con un archivo.
enum Launch {
    Dir(std::path::PathBuf),
    File(std::path::PathBuf),
}

struct App {
    boot: Boot,
    started: Instant,
    section: Section,
    drawer_open: bool,
    tabs: Vec<terminal::TerminalState>,
    active: usize,
    settings: settings::SettingsState,
    /// Modo presentacion (6.9): sin barras y con letra mas grande. Se sale con Esc.
    presentation: bool,
    /// Tema con el que se aplicaron los visuales (para aplicar cambios desde Ajustes).
    theme_applied: theme::Theme,
    /// Rama de git memorizada para la carpeta actual (evita leer archivos en cada cuadro).
    branch: (std::path::PathBuf, Option<String>),
    user: String,
    elevated: Option<bool>,
}

impl App {
    fn new(cc: &eframe::CreationContext<'_>, launch: Option<Launch>) -> Self {
        // Tema propio (6.2): ignora el tema claro u oscuro del sistema.
        cc.egui_ctx.set_theme(egui::ThemePreference::Dark);
        theme::set_current(theme::saved());
        cc.egui_ctx.set_visuals(theme::visuals(theme::current()));
        let mut first = terminal::TerminalState::default();
        let mut section = Section::Inicio;
        // Abierta desde el menu del Explorador con una carpeta: empieza ahi, en la terminal.
        if let Some(launch) = launch {
            section = Section::Terminal;
            match launch {
                Launch::Dir(dir) => first.cwd = dir,
                Launch::File(path) => {
                    first.cwd = path.parent().map(std::path::PathBuf::from).unwrap_or_else(|| std::path::PathBuf::from("."));
                    if path.extension().is_some_and(|e| e.eq_ignore_ascii_case("ltc")) {
                        first.queue_script(&path);
                    } else {
                        // "Enviar a" o doble clic: la ruta queda escrita, sin ejecutar nada.
                        first.input = format!("\"{}\"", path.display());
                        first.focus_next = true;
                    }
                }
            }
        }
        App {
            boot: Boot::start(),
            started: Instant::now(),
            section,
            drawer_open: false,
            tabs: vec![first],
            active: 0,
            settings: settings::SettingsState::default(),
            presentation: false,
            theme_applied: theme::current(),
            branch: (std::path::PathBuf::new(), None),
            user: status::user(),
            elevated: status::elevated(),
        }
    }

    /// Pantalla de carga: muestra cada comprobacion real conforme termina.
    fn splash(&mut self, ctx: &egui::Context) {
        let t = self.started.elapsed().as_secs_f32();
        egui::CentralPanel::default().show(ctx, |ui| {
            ui.vertical_centered(|ui| {
                ui.add_space(ui.available_height() * 0.22);
                ui.label(RichText::new("GM Kalius").size(34.0).strong().color(Color32::WHITE));
                ui.label(RichText::new("consola nativa · v0.5.0").color(crate::theme::muted()));
                ui.add_space(24.0);
                let bar = egui::ProgressBar::new(self.boot.progress()).desired_width(420.0).animate(true);
                ui.add(bar);
                ui.add_space(16.0);
                let blink = if (t * 2.0) as u32 % 2 == 0 { "_" } else { " " };
                for (i, (line, ok)) in self.boot.lines.iter().enumerate() {
                    // Cada linea aparece con un pequeño desvanecimiento, en orden.
                    let fade = ((t - i as f32 * 0.05) * 4.0).clamp(0.0, 1.0);
                    let a = (fade * 255.0) as u8;
                    let mark = if *ok { "✔" } else { "•" };
                    let color = if *ok { Color32::from_rgba_unmultiplied(63, 185, 80, a) } else { Color32::from_rgba_unmultiplied(139, 148, 158, a) };
                    ui.label(RichText::new(format!("{mark} {line}")).monospace().color(color));
                }
                if !self.boot.done {
                    ui.label(RichText::new(format!("> {blink}")).monospace().color(crate::theme::accent()));
                }
                let _ = TOTAL_STEPS;
            });
        });
    }

    /// Barra superior con el boton de menu (tres lineas, dibujado sin iconos externos).
    fn top_bar(&mut self, ctx: &egui::Context) {
        egui::TopBottomPanel::top("top").exact_height(44.0).show(ctx, |ui| {
            ui.horizontal_centered(|ui| {
                ui.add_space(8.0);
                let (rect, resp) = ui.allocate_exact_size(Vec2::new(32.0, 28.0), Sense::click());
                let color = if resp.hovered() { crate::theme::accent() } else { crate::theme::muted() };
                let stroke = Stroke::new(2.0_f32, color);
                for dy in [-6.0, 0.0, 6.0] {
                    let y = rect.center().y + dy;
                    ui.painter().line_segment([Pos2::new(rect.left() + 6.0, y), Pos2::new(rect.right() - 6.0, y)], stroke);
                }
                if resp.clicked() {
                    self.drawer_open = !self.drawer_open;
                }
                ui.add_space(10.0);
                ui.label(RichText::new(self.section.title()).strong());
                ui.label(RichText::new("· GM Kalius").color(crate::theme::muted()));
            });
        });
    }

    /// Panel lateral que entra desde la izquierda con animacion.
    fn drawer(&mut self, ctx: &egui::Context) {
        let t = ctx.animate_bool(egui::Id::new("drawer"), self.drawer_open);
        if t <= 0.01 {
            return;
        }
        egui::SidePanel::left("drawer")
            .exact_width(DRAWER_WIDTH * t)
            .resizable(false)
            .show(ctx, |ui| {
                ui.add_space(12.0);
                ui.label(RichText::new("Secciones").color(crate::theme::muted()));
                ui.add_space(6.0);
                for s in Section::ALL {
                    let label = match s.pending_phase() {
                        None => s.title().to_string(),
                        Some(_) => format!("{}  (pendiente)", s.title()),
                    };
                    if ui.selectable_label(self.section == s, label).clicked() {
                        self.section = s;
                    }
                }
            });
    }

    /// Menu contextual: acciones que hoy existen y las que llegaran en cada fase.
    fn context_menu(&mut self, ui: &mut egui::Ui) {
        ui.label(RichText::new("Acciones").strong());
        ui.separator();
        for s in Section::ALL {
            let text = match s.pending_phase() {
                None => format!("Ir a {}", s.title()),
                Some(phase) => format!("{}: {}", s.title(), phase),
            };
            if ui.button(text).clicked() {
                self.section = s;
                ui.close_menu();
            }
        }
        ui.separator();
        let label = if self.presentation { "Salir del modo presentación (Esc)" } else { "Modo presentación" };
        if ui.button(label).clicked() {
            self.presentation = !self.presentation;
            ui.close_menu();
        }
        if ui.button("Mostrar u ocultar el panel lateral").clicked() {
            self.drawer_open = !self.drawer_open;
            ui.close_menu();
        }
        ui.separator();
        ui.label(RichText::new("Las acciones pendientes aparecerán aquí al integrarse.").color(crate::theme::muted()).small());
    }

    /// Barra de estado (6.5): carpeta, rama, ultimo resultado, usuario y elevacion.
    fn status_bar(&mut self, ctx: &egui::Context) {
        let (cwd, last) = match self.tabs.get(self.active) {
            Some(t) => (t.cwd.clone(), t.last),
            None => return,
        };
        if self.branch.0 != cwd {
            self.branch = (cwd.clone(), status::git_branch(&cwd));
        }
        egui::TopBottomPanel::bottom("status").exact_height(24.0).show(ctx, |ui| {
            ui.horizontal_centered(|ui| {
                ui.label(RichText::new(cwd.display().to_string()).monospace());
                if let Some(b) = &self.branch.1 {
                    ui.label(RichText::new(format!("⎇ {b}")).color(crate::theme::accent()));
                }
                ui.separator();
                match last {
                    Some((Some(0), ms)) => {
                        ui.colored_label(crate::theme::ok(), format!("ok · {}", status::duration_text(ms)));
                    }
                    Some((code, ms)) => {
                        let c = code.map(|c| c.to_string()).unwrap_or_else(|| "sin código".into());
                        ui.colored_label(crate::theme::error(), format!("salida {c} · {}", status::duration_text(ms)));
                    }
                    None => {
                        ui.label(RichText::new("sin comandos").color(crate::theme::muted()));
                    }
                }
                ui.with_layout(egui::Layout::right_to_left(egui::Align::Center), |ui| {
                    let who = match self.elevated {
                        Some(true) => "administrador",
                        Some(false) => "usuario estándar",
                        None => "",
                    };
                    ui.label(RichText::new(format!("{}  {}", self.user, who)).color(crate::theme::muted()));
                });
            });
        });
    }

    /// Area principal: el clic derecho en cualquier zona abre el menu contextual.
    fn main_area(&mut self, ctx: &egui::Context) {
        egui::CentralPanel::default().show(ctx, |ui| {
            let background = ui.interact(ui.max_rect(), ui.id().with("background"), Sense::click());
            background.context_menu(|ui| self.context_menu(ui));
            ui.add_space(4.0);
            match self.section {
                Section::Terminal => tabs::show(ui, &mut self.tabs, &mut self.active),
                Section::Ajustes => {
                    if let Some(line) = settings::show(ui, &mut self.settings, &self.tabs[self.active].cwd.clone()) {
                        self.section = Section::Terminal;
                        if let Some(t) = self.tabs.get_mut(self.active) {
                            t.run_line(&line);
                        }
                    }
                }
                _ => panels::show(ui, self.section, &self.boot),
            }
        });
    }
}

impl eframe::App for App {
    fn update(&mut self, ctx: &egui::Context, _frame: &mut eframe::Frame) {
        self.boot.poll();
        for t in self.tabs.iter_mut() {
            t.pump();
        }
        if theme::current() != self.theme_applied {
            self.theme_applied = theme::current();
            ctx.set_visuals(theme::visuals(self.theme_applied));
        }
        if self.presentation && ctx.input(|i| i.key_pressed(egui::Key::Escape)) {
            self.presentation = false;
        }
        let zoom = if self.presentation { 1.5 } else { 1.0 };
        if (ctx.zoom_factor() - zoom).abs() > f32::EPSILON {
            ctx.set_zoom_factor(zoom);
        }
        // Animacion suave mientras carga o mientras el panel se mueve.
        ctx.request_repaint_after(Duration::from_millis(33));
        if !self.boot.done {
            self.splash(ctx);
            return;
        }
        if !self.presentation {
            self.top_bar(ctx);
            self.status_bar(ctx);
            self.drawer(ctx);
        }
        self.main_area(ctx);
    }
}

fn main() -> eframe::Result<()> {
    let options = eframe::NativeOptions {
        viewport: egui::ViewportBuilder::default()
            .with_title("GM Kalius")
            .with_inner_size([1000.0, 680.0])
            .with_min_inner_size([760.0, 520.0]),
        ..Default::default()
    };
    // Renderizado con wgpu (DirectX 12 en Windows, con respaldo por software). No depende de OpenGL 3.
    let options = eframe::NativeOptions { renderer: eframe::Renderer::Wgpu, ..options };
    // Argumento opcional: carpeta desde la que se abre (menu del Explorador).
    let launch = std::env::args().nth(1).map(std::path::PathBuf::from).and_then(|p| {
        if p.is_dir() {
            Some(Launch::Dir(p))
        } else if p.is_file() {
            Some(Launch::File(p))
        } else {
            None
        }
    });
    // El registro de la app crece poco, pero se rota para no llenar el disco (7.6).
    boot::rotate_if_big(&boot::log_path(), 1024 * 1024);
    let result = eframe::run_native("GM Kalius", options, Box::new(move |cc| Ok(Box::new(App::new(cc, launch)))));
    // La app de Windows no tiene consola: el error de arranque se guarda en el registro.
    if let Err(e) = &result {
        ltc_core::log::EventLog::new(boot::log_path()).write("ERROR", &format!("No se pudo abrir la ventana: {e}"));
    }
    result
}
