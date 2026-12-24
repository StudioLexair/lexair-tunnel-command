//! Variable PATH del usuario (catalogo 1.8): detecta duplicados y rutas que no existen.
//! Solo se escribe con permiso, y siempre se guarda una copia del PATH original para restaurarlo.
use crate::files;
use crate::run;
use std::fs;
use std::path::PathBuf;

/// Analisis de una lista PATH (separada por ;).
pub struct Report {
    pub entries: usize,
    pub duplicates: Vec<String>,
    pub missing: Vec<String>,
    /// PATH sin duplicados (las rutas que no existen se conservan: son decision del usuario).
    pub cleaned: String,
}

/// `exists` dice si una carpeta existe. Las rutas con % (variables) se dan por buenas.
pub fn analyze(path: &str, exists: impl Fn(&str) -> bool) -> Report {
    let parts: Vec<&str> = path.split(';').map(str::trim).filter(|s| !s.is_empty()).collect();
    let mut seen: Vec<String> = Vec::new();
    let mut keep: Vec<&str> = Vec::new();
    let mut duplicates = Vec::new();
    let mut missing = Vec::new();
    for p in &parts {
        let key = p.trim_end_matches(['\\', '/']).to_ascii_lowercase();
        if seen.contains(&key) {
            duplicates.push(p.to_string());
            continue;
        }
        seen.push(key);
        keep.push(p);
        if !p.contains('%') && !exists(p) {
            missing.push(p.to_string());
        }
    }
    Report { entries: parts.len(), duplicates, missing, cleaned: keep.join(";") }
}

/// Valor de `reg query` (salida de reg.exe): la parte despues del tipo REG_*.
pub fn parse_reg_value(output: &str) -> Option<String> {
    for line in output.lines() {
        if let Some(i) = line.find("REG_") {
            let (_, value) = line[i..].split_once(char::is_whitespace)?;
            return Some(value.trim().to_string());
        }
    }
    None
}

/// PATH del usuario (HKCU\Environment), tal como esta guardado.
pub fn user_path() -> Option<String> {
    let (ok, out) = run::capture("reg.exe", &["query", r"HKCU\Environment", "/v", "Path"])?;
    if !ok {
        return None;
    }
    parse_reg_value(&out)
}

fn backup_file() -> PathBuf {
    files::data_dir().join("path-backup.txt")
}

pub fn has_backup() -> bool {
    backup_file().is_file()
}

/// Guarda el PATH original (solo la primera vez) y escribe la version sin duplicados.
pub fn apply_clean(cleaned: &str, original: &str) -> Result<String, String> {
    if !has_backup() {
        if let Some(parent) = backup_file().parent() {
            fs::create_dir_all(parent).map_err(|e| e.to_string())?;
        }
        fs::write(backup_file(), original).map_err(|e| format!("no se pudo guardar la copia: {e}"))?;
    }
    write_user_path(cleaned)?;
    Ok("PATH del usuario limpiado. Las terminales abiertas no lo ven hasta reiniciarse.".into())
}

/// Vuelve a escribir el PATH guardado y borra la copia.
pub fn restore() -> Result<String, String> {
    let original = fs::read_to_string(backup_file()).map_err(|_| "No hay copia del PATH original.".to_string())?;
    write_user_path(original.trim())?;
    let _ = fs::remove_file(backup_file());
    Ok("PATH del usuario restaurado al original.".into())
}

fn write_user_path(value: &str) -> Result<(), String> {
    match run::capture("reg.exe", &["add", r"HKCU\Environment", "/v", "Path", "/t", "REG_EXPAND_SZ", "/d", value, "/f"]) {
        Some((true, _)) => Ok(()),
        Some((false, out)) => Err(format!("reg.exe falló: {}", out.trim())),
        None => Err("no se pudo ejecutar reg.exe".into()),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn finds_duplicates_and_missing() {
        let r = analyze(r"C:\a;C:\A\;C:\nope;%USERPROFILE%\x;C:\b", |p| p != r"C:\nope");
        assert_eq!(r.entries, 5);
        assert_eq!(r.duplicates, vec![r"C:\A\".to_string()]);
        assert_eq!(r.missing, vec![r"C:\nope".to_string()]);
        assert_eq!(r.cleaned, r"C:\a;C:\nope;%USERPROFILE%\x;C:\b");
    }

    #[test]
    fn parses_reg_output() {
        let out = "\nHKEY_CURRENT_USER\\Environment\n    Path    REG_EXPAND_SZ    C:\\Tools;%USERPROFILE%\\bin\n\n";
        assert_eq!(parse_reg_value(out).as_deref(), Some(r"C:\Tools;%USERPROFILE%\bin"));
        assert_eq!(parse_reg_value("sin datos"), None);
    }
}
