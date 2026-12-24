//! Enrutado de comandos: decide en que interprete se ejecuta cada linea que escribe el usuario.
//! Funciones puras, con pruebas. No ejecuta nada.
use std::path::{Path, PathBuf};

/// Donde se ejecuta una linea.
#[derive(Debug, PartialEq, Eq)]
pub enum Route {
    /// Linea vacia: no hace nada.
    Empty,
    /// `cd` interno (el argumento tal cual; vacio = mostrar la carpeta actual).
    Cd(String),
    /// `cls` / `clear`: limpia la salida de la app.
    Clear,
    /// cmd.exe (comandos internos de Windows y programas del PATH: git, npm, python...).
    Cmd(String),
    /// Windows PowerShell (cmdlets tipo Get-Process o variables $...).
    PowerShell(String),
    /// WSL (Linux dentro de Windows).
    Wsl(String),
    /// Comando con permiso de administrador (UAC). Prefijo `admin `.
    Admin(String),
    /// Muestra el historial (`historial` o `historial --json`).
    History(bool),
    /// Explica un comando sin ejecutarlo (`explica <comando>` o `? <comando>`).
    Explain(String),
}

/// Verbos aprobados de PowerShell. Si la primera palabra es Verbo-Sustantivo con uno de ellos, es un cmdlet.
const PS_VERBS: &[&str] = &[
    "Get", "Set", "New", "Remove", "Test", "Start", "Stop", "Invoke", "Select", "Where", "Out", "Write", "Read",
    "Format", "Measure", "Sort", "Import", "Export", "ConvertTo", "ConvertFrom", "Add", "Clear", "Copy", "Move",
    "Rename", "Enable", "Disable", "Restart", "Resolve", "Show", "Find", "Update", "Install", "Uninstall",
];

/// Comandos que solo existen en Linux: se mandan a WSL en vez de cmd.
const LINUX_ONLY: &[&str] = &[
    "ls", "grep", "cat", "pwd", "sudo", "apt", "apt-get", "chmod", "chown", "sed", "awk", "head", "tail", "top",
    "kill", "which", "touch", "ln", "tar", "less", "nano", "vim",
];

/// Clasifica una linea. Prefijos explicitos: `ps ` (PowerShell) y `wsl ` (WSL).
pub fn route(line: &str) -> Route {
    let line = line.trim();
    if line.is_empty() {
        return Route::Empty;
    }
    let (word, rest) = split_first(line);
    let lower = word.to_ascii_lowercase();
    match lower.as_str() {
        "cd" | "chdir" => return Route::Cd(strip_cd_flag(rest).to_string()),
        "cls" | "clear" => return Route::Clear,
        "ps" if !rest.is_empty() => return Route::PowerShell(rest.to_string()),
        "wsl" => return Route::Wsl(rest.to_string()),
        "admin" if !rest.is_empty() => return Route::Admin(rest.to_string()),
        "explica" | "?" if !rest.is_empty() => return Route::Explain(rest.to_string()),
        "historial" | "history" => return Route::History(rest.split_whitespace().any(|w| w == "--json")),
        _ => {}
    }
    if line.starts_with('$') || is_cmdlet(word) {
        return Route::PowerShell(line.to_string());
    }
    if LINUX_ONLY.contains(&lower.as_str()) {
        return Route::Wsl(line.to_string());
    }
    Route::Cmd(line.to_string())
}

/// Primera palabra y resto de la linea (sin espacios sobrantes).
fn split_first(line: &str) -> (&str, &str) {
    match line.find(char::is_whitespace) {
        Some(i) => (&line[..i], line[i..].trim()),
        None => (line, ""),
    }
}

/// Quita el modificador `/d` de `cd /d C:\carpeta`.
fn strip_cd_flag(rest: &str) -> &str {
    let r = rest.trim();
    if r.len() >= 2 && r[..2].eq_ignore_ascii_case("/d") && r[2..].starts_with(char::is_whitespace) {
        r[2..].trim()
    } else {
        r
    }
}

/// Verbo-Sustantivo de PowerShell (p. ej. Get-ChildItem).
fn is_cmdlet(word: &str) -> bool {
    match word.split_once('-') {
        Some((verb, noun)) => !noun.is_empty() && PS_VERBS.contains(&verb) && noun.chars().all(|c| c.is_ascii_alphanumeric()),
        None => false,
    }
}

/// Linea para cmd.exe: fuerza UTF-8 para que los acentos salgan bien.
#[cfg_attr(not(windows), allow(dead_code))]
pub fn cmd_line(line: &str) -> String {
    format!("chcp 65001 >nul & {line}")
}

/// Script para PowerShell: salida en UTF-8.
#[cfg_attr(not(windows), allow(dead_code))]
pub fn ps_script(line: &str) -> String {
    format!("[Console]::OutputEncoding=[Text.Encoding]::UTF8; {line}")
}

/// Carpeta resultante de `cd arg` desde `cwd`. Sin argumento no cambia nada.
pub fn resolve_cd(cwd: &Path, arg: &str) -> PathBuf {
    let arg = arg.trim().trim_matches('"');
    if arg.is_empty() {
        return cwd.to_path_buf();
    }
    let candidate = PathBuf::from(arg);
    if candidate.is_absolute() || arg.len() >= 2 && arg.as_bytes()[1] == b':' {
        candidate
    } else {
        cwd.join(candidate)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn empty_and_internal_commands() {
        assert_eq!(route("   "), Route::Empty);
        assert_eq!(route("cls"), Route::Clear);
        assert_eq!(route("cd"), Route::Cd(String::new()));
        assert_eq!(route("cd /d C:\\Proyectos"), Route::Cd("C:\\Proyectos".into()));
        assert_eq!(route("cd ..\\otra"), Route::Cd("..\\otra".into()));
    }

    #[test]
    fn powershell_cmdlets_and_variables() {
        assert_eq!(route("Get-ChildItem -Force"), Route::PowerShell("Get-ChildItem -Force".into()));
        assert_eq!(route("$PSVersionTable"), Route::PowerShell("$PSVersionTable".into()));
        assert_eq!(route("ps Get-Date"), Route::PowerShell("Get-Date".into()));
    }

    #[test]
    fn wsl_routes() {
        assert_eq!(route("ls -la"), Route::Wsl("ls -la".into()));
        assert_eq!(route("wsl uname -a"), Route::Wsl("uname -a".into()));
    }

    #[test]
    fn default_is_cmd_for_windows_and_path_programs() {
        assert_eq!(route("dir /b"), Route::Cmd("dir /b".into()));
        assert_eq!(route("git status"), Route::Cmd("git status".into()));
        assert_eq!(route("npm-check"), Route::Cmd("npm-check".into()));
    }

    #[test]
    fn cd_resolution() {
        let base = Path::new("/casa/user");
        assert_eq!(resolve_cd(base, ""), PathBuf::from("/casa/user"));
        assert_eq!(resolve_cd(base, "proyecto"), PathBuf::from("/casa/user/proyecto"));
        assert_eq!(resolve_cd(base, "\"C:\\Datos\""), PathBuf::from("C:\\Datos"));
    }
}
