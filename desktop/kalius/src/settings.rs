//! Ajustes: herramientas que faltan (instalacion con permiso, por winget) e integracion con Windows
//! (menu del Explorador y perfil de Windows Terminal, ambos reversibles). Cada cambio pide confirmacion.
use crate::deps::{self, DEPS};
use crate::envpath;
use crate::prefs;
use crate::winext;
use crate::winint;
use std::path::Path;
use eframe::egui::{self, Align2, RichText};
use std::sync::mpsc::{channel, Receiver, TryRecvError};
use std::thread;


/// Cambio que el usuario tiene que confirmar antes de hacerse.
#[derive(Clone, Copy)]
enum Confirm {
    Dep(usize),
    Explorer,
    Wt,
    Venv,
    Act(Act),
}

/// Cambios de sesion, archivos y PATH. Cada uno se describe y se confirma antes de hacerse.
#[derive(Clone, Copy)]
pub enum Act {
    Autostart(bool),
    Assoc(bool),
    SendTo(bool),
    PathClean,
    PathRestore,
}

impl Act {
    pub fn describe(self) -> &'static str {
        match self {
            Act::Autostart(true) => "Se añadirá una entrada en HKCU (solo tu usuario) para abrir GM Kalius al iniciar sesión.",
            Act::Autostart(false) => "Se quitará la entrada de inicio de GM Kalius.",
            Act::Assoc(true) => "Se asociarán los archivos .ltc con GM Kalius (solo tu usuario). Si .ltc tenía otro programa, esa asociación se sustituye.",
            Act::Assoc(false) => "Se quitará la asociación de .ltc (también la que tuvieras para ese tipo de archivo).",
            Act::SendTo(true) => "Se creará «GM Kalius.cmd» en la carpeta Enviar a de tu usuario.",
            Act::SendTo(false) => "Se borrará «GM Kalius.cmd» de la carpeta Enviar a.",
            Act::PathClean => "Se quitarán las entradas repetidas del PATH del usuario. Se guarda una copia del original.",
            Act::PathRestore => "Se volverá a escribir el PATH del usuario guardado antes de la limpieza.",
        }
    }

    pub fn run(self, exe: &Path, cleaned: &str, raw: &str) -> Result<String, String> {
        match self {
            Act::Autostart(on) => winext::autostart_set(exe, on),
            Act::Assoc(on) => winext::assoc_set(exe, on),
            Act::SendTo(on) => winext::sendto_set(exe, on),
            Act::PathClean if cleaned.is_empty() => Err("PATH vacío: no se modifica.".into()),
            Act::PathClean => envpath::apply_clean(cleaned, raw),
            Act::PathRestore => envpath::restore(),
        }
    }
}

#[derive(Default)]
pub struct SettingsState {
    found: Option<Vec<bool>>,
    rx: Option<Receiver<Vec<bool>>>,
    explorer: bool,
    wt: bool,
    msg: Option<String>,
    confirm: Option<Confirm>,
    started: bool,
    autostart: bool,
    assoc: bool,
    sendto: bool,
    path: Option<envpath::Report>,
    path_raw: String,
}

impl SettingsState {
    fn start(&mut self) {
        if self.started {
            return;
        }
        self.started = true;
        // Buscar herramientas puede tardar: se hace fuera de la interfaz.
        let (tx, rx) = channel();
        thread::spawn(move || {
            let _ = tx.send(DEPS.iter().map(|d| deps::installed(d.exe)).collect());
        });
        self.rx = Some(rx);
        self.refresh_windows();
    }

    fn refresh_windows(&mut self) {
        self.explorer = winint::explorer_installed();
        self.wt = winint::wt_installed();
        self.autostart = winext::autostart_on();
        self.assoc = winext::assoc_on();
        self.sendto = winext::sendto_on();
        self.path_raw = envpath::user_path().unwrap_or_default();
        self.path = (!self.path_raw.is_empty()).then(|| envpath::analyze(&self.path_raw, |p| Path::new(p).is_dir()));
    }

    fn poll(&mut self) {
        if let Some(rx) = &self.rx {
            match rx.try_recv() {
                Ok(v) => {
                    self.found = Some(v);
                    self.rx = None;
                }
                Err(TryRecvError::Empty) => {}
                Err(TryRecvError::Disconnected) => self.rx = None,
            }
        }
    }
}

/// Dibuja la pagina. Devuelve un comando para ejecutar en la terminal, solo si el usuario lo aprobo.
pub fn show(ui: &mut egui::Ui, st: &mut SettingsState, cwd: &std::path::Path) -> Option<String> {
    st.start();
    st.poll();
    let mut to_terminal = None;
    ui.add_space(8.0);
    ui.heading("Ajustes");
    ui.add_space(4.0);
    ui.label(RichText::new("Cada cambio se muestra antes de hacerse. Nada se instala ni se modifica sin tu permiso.").color(crate::theme::muted()));
    ui.add_space(10.0);

    ui.label(RichText::new("Apariencia").strong());
    ui.horizontal(|ui| {
        let current = crate::theme::current();
        for t in crate::theme::Theme::ALL {
            if ui.selectable_label(current == t, t.label()).clicked() && current != t {
                crate::theme::set_current(t);
                st.msg = Some(match crate::theme::save(t) {
                    Ok(()) => format!("Tema: {}", t.label()),
                    Err(e) => format!("Tema aplicado, pero no se pudo guardar: {e}"),
                });
            }
        }
    });
    ui.add_space(10.0);

    ui.label(RichText::new("Herramientas").strong());
    match &st.found {
        None => {
            ui.label(RichText::new("Buscando herramientas…").color(crate::theme::muted()));
        }
        Some(found) => {
            for (i, dep) in DEPS.iter().enumerate() {
                ui.horizontal(|ui| {
                    ui.label(format!("{}", dep.name));
                    if found[i] {
                        ui.colored_label(crate::theme::ok(), "instalado");
                    } else {
                        ui.colored_label(crate::theme::warn(), "no encontrado");
                        if ui.small_button("Instalar con winget…").clicked() {
                            st.confirm = Some(Confirm::Dep(i));
                        }
                    }
                });
            }
        }
    }
    ui.add_space(12.0);
    ui.label(RichText::new("Entorno aislado").strong());
    ui.horizontal(|ui| {
        ui.label(format!("Crear .venv de Python en {}", cwd.display()));
        if ui.small_button("Crear…").clicked() {
            st.confirm = Some(Confirm::Venv);
        }
    });
    ui.add_space(12.0);

    ui.label(RichText::new("Integración con Windows (solo tu usuario, reversible)").strong());
    ui.horizontal(|ui| {
        ui.label("Menú «Abrir en GM Kalius» del Explorador");
        if st.explorer {
            ui.colored_label(crate::theme::ok(), "activo");
            if ui.small_button("Quitar").clicked() {
                st.msg = Some(result(winint::explorer_remove()));
                st.refresh_windows();
            }
        } else if ui.small_button("Añadir…").clicked() {
            st.confirm = Some(Confirm::Explorer);
        }
    });
    ui.horizontal(|ui| {
        ui.label("Perfil «GM Kalius» en Windows Terminal");
        if st.wt {
            ui.colored_label(crate::theme::ok(), "activo");
            if ui.small_button("Quitar").clicked() {
                st.msg = Some(result(winint::wt_remove()));
                st.refresh_windows();
            }
        } else if ui.small_button("Añadir…").clicked() {
            st.confirm = Some(Confirm::Wt);
        }
    });

    ui.add_space(12.0);
    ui.label(RichText::new("Sesión, archivos y PATH").strong());
    let mut notify = prefs::flag("notify");
    if ui.checkbox(&mut notify, "Avisar al terminar comandos largos (10 s o más)").changed() {
        st.msg = Some(match prefs::set_flag("notify", notify) {
            Ok(()) => "Preferencia guardada.".into(),
            Err(e) => format!("No se pudo guardar: {e}"),
        });
    }
    toggle_row(ui, "Abrir al iniciar sesión", st.autostart, Act::Autostart, &mut st.confirm);
    toggle_row(ui, "Abrir archivos .ltc con GM Kalius", st.assoc, Act::Assoc, &mut st.confirm);
    toggle_row(ui, "«Enviar a» del explorador", st.sendto, Act::SendTo, &mut st.confirm);
    match &st.path {
        Some(r) => {
            ui.label(format!("PATH del usuario: {} entradas · {} repetidas · {} no existen", r.entries, r.duplicates.len(), r.missing.len()));
            for m in r.missing.iter().take(5) {
                ui.label(RichText::new(format!("no existe: {m}")).small().color(crate::theme::warn()));
            }
            ui.horizontal(|ui| {
                if !r.duplicates.is_empty() && ui.small_button("Quitar repetidas…").clicked() {
                    st.confirm = Some(Confirm::Act(Act::PathClean));
                }
                if envpath::has_backup() && ui.small_button("Restaurar PATH original…").clicked() {
                    st.confirm = Some(Confirm::Act(Act::PathRestore));
                }
            });
        }
        None => {
            ui.label(RichText::new("No se pudo leer el PATH del usuario.").color(crate::theme::muted()));
        }
    }

    if let Some(msg) = &st.msg {
        ui.add_space(10.0);
        ui.label(RichText::new(msg).color(crate::theme::muted()));
    }
    if let Some(c) = st.confirm {
        if let Some(cmd) = confirm_dialog(ui.ctx(), st, c) {
            to_terminal = Some(cmd);
        }
    }
    to_terminal
}

fn result(r: Result<String, String>) -> String {
    match r {
        Ok(m) => m,
        Err(e) => format!("No se pudo completar: {e}"),
    }
}

/// Ventana de confirmacion. Devuelve el comando de winget si el usuario lo permite.
fn confirm_dialog(ctx: &egui::Context, st: &mut SettingsState, c: Confirm) -> Option<String> {
    let mut command = None;
    let mut close = false;
    egui::Window::new("Confirmar cambio")
        .collapsible(false)
        .resizable(false)
        .anchor(Align2::CENTER_CENTER, [0.0, 0.0])
        .show(ctx, |ui| match c {
            Confirm::Dep(i) => {
                let cmd = deps::install_command(&DEPS[i]);
                ui.label(format!("Se ejecutará en la terminal de GM Kalius:\n{cmd}"));
                ui.label(RichText::new("winget pedirá su propia confirmación si el paquete la necesita.").small().color(crate::theme::muted()));
                ui.horizontal(|ui| {
                    if ui.button("Permitir y ejecutar").clicked() {
                        command = Some(cmd.clone());
                        close = true;
                    }
                    if ui.button("Cancelar").clicked() {
                        close = true;
                    }
                });
            }
            Confirm::Explorer => {
                ui.label("Se añadirá una entrada en el clic derecho de carpetas.\nClave: HKCU\\Software\\Classes\\Directory\\shell\\GMKalius");
                ui.label(RichText::new("Solo afecta a tu usuario. Se quita con el botón «Quitar».").small().color(crate::theme::muted()));
                ui.horizontal(|ui| {
                    if ui.button("Permitir").clicked() {
                        let exe = std::env::current_exe().unwrap_or_default();
                        st.msg = Some(result(winint::explorer_install(&exe)));
                        close = true;
                    }
                    if ui.button("Cancelar").clicked() {
                        close = true;
                    }
                });
            }
            Confirm::Venv => {
                ui.label("Se ejecutará en la carpeta actual:\npython -m venv .venv");
                ui.label(RichText::new("No toca el Python global; crea una carpeta .venv en el proyecto.").small().color(crate::theme::muted()));
                ui.horizontal(|ui| {
                    if ui.button("Permitir y ejecutar").clicked() {
                        command = Some("python -m venv .venv".to_string());
                        close = true;
                    }
                    if ui.button("Cancelar").clicked() {
                        close = true;
                    }
                });
            }
            Confirm::Act(a) => {
                ui.label(a.describe());
                ui.horizontal(|ui| {
                    if ui.button("Permitir").clicked() {
                        let exe = std::env::current_exe().unwrap_or_default();
                        let cleaned = st.path.as_ref().map(|r| r.cleaned.clone()).unwrap_or_default();
                        st.msg = Some(result(a.run(&exe, &cleaned, &st.path_raw)));
                        close = true;
                    }
                    if ui.button("Cancelar").clicked() {
                        close = true;
                    }
                });
            }
            Confirm::Wt => {
                ui.label("Se añadirá un perfil «GM Kalius» al settings.json de Windows Terminal.\nAntes se guarda una copia del archivo original.");
                ui.label(RichText::new("Si el archivo tiene comentarios no se modifica.").small().color(crate::theme::muted()));
                ui.horizontal(|ui| {
                    if ui.button("Permitir").clicked() {
                        let exe = std::env::current_exe().unwrap_or_default();
                        st.msg = Some(result(winint::wt_install(&exe)));
                        close = true;
                    }
                    if ui.button("Cancelar").clicked() {
                        close = true;
                    }
                });
            }
        });
    if close {
        st.confirm = None;
        st.refresh_windows();
    }
    command
}

/// Fila con estado y boton: activar (pide confirmacion) o quitar (tambien pide confirmacion).
fn toggle_row(ui: &mut egui::Ui, label: &str, on: bool, make: fn(bool) -> Act, confirm: &mut Option<Confirm>) {
    ui.horizontal(|ui| {
        ui.label(label);
        if on {
            ui.colored_label(crate::theme::ok(), "activo");
            if ui.small_button("Quitar…").clicked() {
                *confirm = Some(Confirm::Act(make(false)));
            }
        } else if ui.small_button("Activar…").clicked() {
            *confirm = Some(Confirm::Act(make(true)));
        }
    });
}
