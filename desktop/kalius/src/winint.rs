//! Integracion con Windows: menu "Abrir en GM Kalius" del Explorador y perfil de Windows Terminal.
//! Todo es de usuario (HKCU y archivos del usuario), sin administrador, y se puede revertir.
//! Nunca se edita un settings.json que no sea JSON valido (Windows Terminal permite comentarios).
use crate::run;
use serde_json::{json, Value};
use std::fs;
use std::path::{Path, PathBuf};

/// Clave del menu en el Explorador (carpetas y fondo de carpeta).
const KEYS: &[&str] = &[
    r"HKCU\Software\Classes\Directory\shell\GMKalius",
    r"HKCU\Software\Classes\Directory\Background\shell\GMKalius",
];
/// GUID fijo del perfil de Windows Terminal: sirve para reconocerlo y quitarlo.
pub const PROFILE_GUID: &str = "{6f1d2c3a-5b7e-4c1d-9a8e-2b3c4d5e6f70}";

/// Estado del menu: instalado si existe la clave de carpetas.
pub fn explorer_installed() -> bool {
    run::capture("reg.exe", &["query", KEYS[0]]).map(|(ok, _)| ok).unwrap_or(false)
}

/// Anade (o actualiza) las dos entradas del menu. Devuelve un mensaje para el usuario.
pub fn explorer_install(exe: &Path) -> Result<String, String> {
    let exe = exe.display().to_string();
    let cmd = format!("\"{exe}\" \"%V\"");
    for key in KEYS {
        reg(&["add", key, "/ve", "/d", "Abrir en GM Kalius", "/f"])?;
        reg(&["add", &format!("{key}\\command"), "/ve", "/d", &cmd, "/f"])?;
    }
    Ok("Menú «Abrir en GM Kalius» añadido al Explorador (HKCU).".into())
}

/// Quita las entradas del menu. Seguro aunque no esten.
pub fn explorer_remove() -> Result<String, String> {
    for key in KEYS {
        let _ = run::capture("reg.exe", &["delete", key, "/f"]);
    }
    Ok("Menú del Explorador eliminado.".into())
}

fn reg(args: &[&str]) -> Result<(), String> {
    match run::capture("reg.exe", args) {
        Some((true, _)) => Ok(()),
        Some((false, out)) => Err(format!("reg.exe falló: {}", out.trim())),
        None => Err("no se pudo ejecutar reg.exe".into()),
    }
}

/// Posibles settings.json de Windows Terminal (instalacion estable, Preview y version sin Store).
pub fn wt_settings_paths() -> Vec<PathBuf> {
    let Some(local) = std::env::var_os("LOCALAPPDATA").map(PathBuf::from) else {
        return Vec::new();
    };
    vec![
        local.join("Packages").join("Microsoft.WindowsTerminal_8wekyb3d8bbwe").join("LocalState").join("settings.json"),
        local.join("Packages").join("Microsoft.WindowsTerminalPreview_8wekyb3d8bbwe").join("LocalState").join("settings.json"),
        local.join("Microsoft").join("Windows Terminal").join("settings.json"),
    ]
}

/// Detecta comentarios "//" o "/* */" fuera de cadenas (JSONC). Si los hay, no se toca el archivo.
fn has_comments(text: &str) -> bool {
    let mut in_str = false;
    let mut escaped = false;
    let bytes = text.as_bytes();
    for i in 0..bytes.len() {
        let c = bytes[i];
        if in_str {
            if escaped {
                escaped = false;
            } else if c == b'\\' {
                escaped = true;
            } else if c == b'"' {
                in_str = false;
            }
        } else if c == b'"' {
            in_str = true;
        } else if c == b'/' && matches!(bytes.get(i + 1), Some(b'/') | Some(b'*')) {
            return true;
        }
    }
    false
}

/// Anade el perfil "GM Kalius" al JSON de Windows Terminal. Sustituye el nuestro si ya existe.
pub fn add_profile(text: &str, exe: &str) -> Result<String, String> {
    let mut root = parse_settings(text)?;
    let list = profiles_list(&mut root)?;
    list.retain(|p| p.get("guid").and_then(Value::as_str) != Some(PROFILE_GUID));
    list.push(json!({ "guid": PROFILE_GUID, "name": "GM Kalius", "commandline": format!("\"{exe}\"") }));
    serde_json::to_string_pretty(&root).map_err(|e| e.to_string())
}

/// Quita nuestro perfil del JSON de Windows Terminal.
pub fn remove_profile(text: &str) -> Result<String, String> {
    let mut root = parse_settings(text)?;
    let list = profiles_list(&mut root)?;
    list.retain(|p| p.get("guid").and_then(Value::as_str) != Some(PROFILE_GUID));
    serde_json::to_string_pretty(&root).map_err(|e| e.to_string())
}

fn parse_settings(text: &str) -> Result<Value, String> {
    if has_comments(text) {
        return Err("settings.json tiene comentarios; no lo modifico para no perderlos.".into());
    }
    serde_json::from_str(text).map_err(|e| format!("settings.json no es JSON válido: {e}"))
}

/// Lista de perfiles, creada si no existe.
fn profiles_list(root: &mut Value) -> Result<&mut Vec<Value>, String> {
    let profiles = root.as_object_mut().ok_or("settings.json no es un objeto")?
        .entry("profiles")
        .or_insert_with(|| json!({ "list": [] }));
    profiles
        .as_object_mut()
        .ok_or("profiles no es un objeto")?
        .entry("list")
        .or_insert_with(|| json!([]))
        .as_array_mut()
        .ok_or_else(|| "profiles.list no es una lista".to_string())
}

/// Ruta del primer settings.json existente.
fn existing_settings() -> Option<PathBuf> {
    wt_settings_paths().into_iter().find(|p| p.is_file())
}

/// Instala el perfil. Guarda una copia del archivo original la primera vez (settings.json.gmkalius.bak).
pub fn wt_install(exe: &Path) -> Result<String, String> {
    let path = existing_settings().ok_or("No se encontró Windows Terminal en este equipo.")?;
    let text = fs::read_to_string(&path).map_err(|e| e.to_string())?;
    let updated = add_profile(&text, &exe.display().to_string())?;
    let backup = backup_path(&path);
    if !backup.exists() {
        fs::write(&backup, &text).map_err(|e| format!("no se pudo guardar la copia: {e}"))?;
    }
    fs::write(&path, updated).map_err(|e| e.to_string())?;
    Ok(format!("Perfil «GM Kalius» añadido a Windows Terminal. Copia original: {}", backup.display()))
}

/// Quita el perfil y borra la copia de seguridad.
pub fn wt_remove() -> Result<String, String> {
    let path = existing_settings().ok_or("No se encontró Windows Terminal en este equipo.")?;
    let text = fs::read_to_string(&path).map_err(|e| e.to_string())?;
    let updated = remove_profile(&text)?;
    fs::write(&path, updated).map_err(|e| e.to_string())?;
    let _ = fs::remove_file(backup_path(&path));
    Ok("Perfil «GM Kalius» eliminado de Windows Terminal.".into())
}

pub fn wt_installed() -> bool {
    existing_settings()
        .and_then(|p| fs::read_to_string(p).ok())
        .map(|t| t.contains(PROFILE_GUID))
        .unwrap_or(false)
}

fn backup_path(path: &Path) -> PathBuf {
    path.with_extension("json.gmkalius.bak")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn profile_is_added_once_and_removed_cleanly() {
        let original = r#"{ "defaultProfile": "x", "profiles": { "list": [ { "guid": "{1}", "name": "cmd" } ] } }"#;
        let once = add_profile(original, "C:\\GM\\gm-kalius.exe").unwrap();
        let twice = add_profile(&once, "C:\\GM\\gm-kalius.exe").unwrap();
        assert_eq!(once, twice);
        assert!(once.contains("GM Kalius"));
        let back = remove_profile(&once).unwrap();
        let v: Value = serde_json::from_str(&back).unwrap();
        let list = v["profiles"]["list"].as_array().unwrap();
        assert_eq!(list.len(), 1);
        assert_eq!(list[0]["name"], "cmd");
    }

    #[test]
    fn refuses_jsonc_with_comments() {
        let commented = "{\n // comentario\n \"profiles\": {} }";
        assert!(add_profile(commented, "x.exe").is_err());
        // Una URL dentro de una cadena no es un comentario.
        assert!(!has_comments(r#"{"u": "https://x"}"#));
    }

    #[test]
    fn creates_profiles_section_when_missing() {
        let out = add_profile("{}", "x.exe").unwrap();
        assert!(out.contains(PROFILE_GUID));
    }
}
