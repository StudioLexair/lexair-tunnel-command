// Incrusta el manifiesto de la aplicacion: pide ejecutarse como administrador (UAC) al abrirla.
fn main() {
    let windows = tauri_build::WindowsAttributes::new().app_manifest(include_str!("app.manifest"));
    tauri_build::try_build(tauri_build::Attributes::new().windows_attributes(windows))
        .expect("error al compilar los recursos de Tauri");
}
