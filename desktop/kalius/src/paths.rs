//! Rutas y programas (2.2 y 2.5): completado de carpetas con Tab y lista de programas del PATH.
use crate::shell;
use std::path::{Path, PathBuf};
use std::sync::OnceLock;

const SEP: char = if cfg!(windows) { '\\' } else { '/' };

/// Nombres de los programas del PATH (sin .exe en Windows), en minusculas. Se leen una vez.
pub fn path_programs() -> &'static [String] {
    static PROGS: OnceLock<Vec<String>> = OnceLock::new();
    PROGS.get_or_init(|| {
        let mut out = Vec::new();
        if let Some(path) = std::env::var_os("PATH") {
            for dir in std::env::split_paths(&path) {
                let Ok(entries) = std::fs::read_dir(&dir) else { continue };
                for e in entries.flatten() {
                    if let Some(name) = program_name(&e.file_name().to_string_lossy()) {
                        out.push(name);
                    }
                }
            }
        }
        out.sort();
        out.dedup();
        out
    })
}

/// Nombre de un programa a partir de su archivo. None si no es ejecutable.
fn program_name(file: &str) -> Option<String> {
    let lower = file.to_ascii_lowercase();
    if cfg!(windows) {
        let stem = [".exe", ".bat", ".cmd", ".com"].iter().find_map(|ext| lower.strip_suffix(ext))?;
        Some(stem.to_string())
    } else {
        Some(lower)
    }
}

/// Entradas de `dir` cuyo nombre empieza por `prefix`. Las carpetas llevan el separador al final.
pub fn complete_entries(dir: &Path, prefix: &str) -> Vec<String> {
    let p = prefix.to_lowercase();
    let Ok(entries) = std::fs::read_dir(dir) else { return Vec::new() };
    let mut out: Vec<String> = entries
        .flatten()
        .filter_map(|e| {
            let name = e.file_name().to_string_lossy().to_string();
            if !name.to_lowercase().starts_with(&p) {
                return None;
            }
            Some(if e.path().is_dir() { format!("{name}{SEP}") } else { name })
        })
        .collect();
    out.sort();
    out
}

/// Resultado de Tab en un argumento que es una ruta.
#[derive(Debug, PartialEq, Eq)]
pub enum PathTab {
    /// Nada que completar.
    Nothing,
    /// La linea completa ya con la ruta resuelta.
    Replace(String),
    /// Varias opciones: se muestran y no se cambia la linea.
    Many(Vec<String>),
}

/// Completa el ultimo argumento de `line` como ruta, relativa a `cwd`.
pub fn tab_path(line: &str, cwd: &Path) -> PathTab {
    // Inicio del ultimo argumento (despues del ultimo espacio).
    let start = line.rfind(char::is_whitespace).map_or(0, |i| i + line[i..].chars().next().map_or(1, char::len_utf8));
    let token = &line[start..];
    if token.is_empty() && start == 0 {
        return PathTab::Nothing;
    }
    let token = token.trim_matches('"');
    let (dir_part, file_part) = match token.rfind(['\\', '/']) {
        Some(i) => (&token[..=i], &token[i + 1..]),
        None => ("", token),
    };
    let dir: PathBuf = if dir_part.is_empty() { cwd.to_path_buf() } else { shell::resolve_cd(cwd, dir_part) };
    let names = complete_entries(&dir, file_part);
    match names.len() {
        0 => PathTab::Nothing,
        1 => PathTab::Replace(format!("{}{}{}", &line[..start], dir_part, names[0])),
        _ => {
            let common = common_prefix(&names);
            if common.len() > file_part.len() {
                PathTab::Replace(format!("{}{}{}", &line[..start], dir_part, common))
            } else {
                PathTab::Many(names)
            }
        }
    }
}

fn common_prefix(names: &[String]) -> String {
    let first = &names[0];
    let mut len = first.len();
    for n in &names[1..] {
        len = first.chars().zip(n.chars()).take_while(|(a, b)| a.eq_ignore_ascii_case(b)).count().min(len);
    }
    first.chars().take(len).collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn temp_tree(name: &str) -> PathBuf {
        let base = std::env::temp_dir().join(format!("gmk-paths-{name}-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&base);
        std::fs::create_dir_all(base.join("proyecto-uno")).unwrap();
        std::fs::create_dir_all(base.join("proyecto-dos")).unwrap();
        std::fs::write(base.join("readme.md"), "x").unwrap();
        base
    }

    #[test]
    fn unique_match_completes() {
        let base = temp_tree("unico");
        assert_eq!(tab_path("type rea", &base), PathTab::Replace("type readme.md".into()));
        let _ = std::fs::remove_dir_all(base);
    }

    #[test]
    fn several_matches_are_listed_or_extended_to_common_prefix() {
        let base = temp_tree("varios");
        assert_eq!(tab_path("cd proyecto-", &base), PathTab::Many(vec![format!("proyecto-dos{SEP}"), format!("proyecto-uno{SEP}")]));
        assert_eq!(tab_path("cd pro", &base), PathTab::Replace("cd proyecto-".into()));
        let _ = std::fs::remove_dir_all(base);
    }

    #[test]
    fn program_names() {
        assert_eq!(program_name("Git.EXE").as_deref(), if cfg!(windows) { Some("git") } else { Some("git.exe") });
        assert_eq!(program_name("notas.txt").is_some(), !cfg!(windows));
    }
}
