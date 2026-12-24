//! Integraciones de usuario (catalogo 5.3, 5.9, 5.10): inicio con sesion, archivos .ltc y "Enviar a".
//! Todo en HKCU o en la carpeta del usuario, sin administrador, y se puede quitar.
use crate::run;
use std::fs;
use std::path::{Path, PathBuf};

const RUN_KEY: &str = r"HKCU\Software\Microsoft\Windows\CurrentVersion\Run";
const RUN_VALUE: &str = "GMKalius";
const EXT_KEY: &str = r"HKCU\Software\Classes\.ltc";
const PROG_KEY: &str = r"HKCU\Software\Classes\GMKalius.ltc";

fn reg(args: &[&str]) -> Result<(), String> {
    match run::capture("reg.exe", args) {
        Some((true, _)) => Ok(()),
        Some((false, out)) => Err(format!("reg.exe falló: {}", out.trim())),
        None => Err("no se pudo ejecutar reg.exe".into()),
    }
}

/// Arranque con la sesion: entrada en HKCU\...\Run.
pub fn autostart_on() -> bool {
    run::capture("reg.exe", &["query", RUN_KEY, "/v", RUN_VALUE]).map(|(ok, _)| ok).unwrap_or(false)
}

pub fn autostart_set(exe: &Path, on: bool) -> Result<String, String> {
    if on {
        let value = format!("\"{}\"", exe.display());
        reg(&["add", RUN_KEY, "/v", RUN_VALUE, "/t", "REG_SZ", "/d", &value, "/f"])?;
        Ok("GM Kalius se abrirá al iniciar sesión.".into())
    } else {
        let _ = run::capture("reg.exe", &["delete", RUN_KEY, "/v", RUN_VALUE, "/f"]);
        Ok("Arranque con la sesión desactivado.".into())
    }
}

/// Asociacion de archivos .ltc (scripts: un comando por linea).
pub fn assoc_on() -> bool {
    run::capture("reg.exe", &["query", PROG_KEY]).map(|(ok, _)| ok).unwrap_or(false)
}

pub fn assoc_set(exe: &Path, on: bool) -> Result<String, String> {
    if on {
        reg(&["add", EXT_KEY, "/ve", "/d", "GMKalius.ltc", "/f"])?;
        reg(&["add", PROG_KEY, "/ve", "/d", "Script de GM Kalius", "/f"])?;
        reg(&["add", &format!(r"{PROG_KEY}\shell\open\command"), "/ve", "/d", &format!("\"{}\" \"%1\"", exe.display()), "/f"])?;
        Ok("Los archivos .ltc se abren con GM Kalius.".into())
    } else {
        let _ = run::capture("reg.exe", &["delete", EXT_KEY, "/f"]);
        let _ = run::capture("reg.exe", &["delete", PROG_KEY, "/f"]);
        Ok("Asociación de .ltc quitada.".into())
    }
}

/// Carpeta "Enviar a" del usuario: aqui se deja un .cmd que abre el archivo en GM Kalius.
pub fn sendto_path() -> Option<PathBuf> {
    std::env::var_os("APPDATA").map(|a| PathBuf::from(a).join("Microsoft").join("Windows").join("SendTo").join("GM Kalius.cmd"))
}

/// Contenido del .cmd: lanza la app sin esperar y pasa las rutas recibidas.
pub fn sendto_script(exe: &str) -> String {
    format!("@echo off\r\nstart \"\" \"{exe}\" %*\r\n")
}

pub fn sendto_on() -> bool {
    sendto_path().is_some_and(|p| p.is_file())
}

pub fn sendto_set(exe: &Path, on: bool) -> Result<String, String> {
    let path = sendto_path().ok_or("No se encontró la carpeta de usuario (APPDATA).")?;
    if on {
        if let Some(parent) = path.parent() {
            fs::create_dir_all(parent).map_err(|e| e.to_string())?;
        }
        fs::write(&path, sendto_script(&exe.display().to_string())).map_err(|e| e.to_string())?;
        Ok("Añadido a «Enviar a» (clic derecho en un archivo).".into())
    } else {
        let _ = fs::remove_file(&path);
        Ok("Quitado de «Enviar a».".into())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn sendto_script_passes_arguments_without_waiting() {
        let s = sendto_script(r"C:\GM\gm-kalius.exe");
        assert!(s.contains(r#"start "" "C:\GM\gm-kalius.exe" %*"#));
    }
}
