//! Autocompletado y autocorrector de comandos. Funciones puras, con pruebas.
//! Regla: aqui nunca se ejecuta nada. Solo se proponen textos; el usuario decide.
use std::collections::BTreeSet;

/// Comandos conocidos: integrados de cmd y herramientas habituales en Windows y desarrollo.
pub const COMMANDS: &[&str] = &[
    "cd", "cls", "color", "copy", "date", "del", "dir", "echo", "erase", "exit", "find", "findstr", "help", "md",
    "mkdir", "more", "move", "path", "rd", "ren", "rmdir", "set", "time", "title", "tree", "type", "ver", "vol",
    "where", "xcopy", "robocopy", "arp", "hostname", "ipconfig", "nbtstat", "netsh", "netstat", "nslookup", "ping",
    "route", "tracert", "getmac", "systeminfo", "tasklist", "taskkill", "whoami", "sc", "reg", "schtasks", "shutdown",
    "wmic", "powershell", "pwsh", "cmd", "wsl", "winget", "explorer", "notepad", "code", "git", "gh", "node", "npm",
    "npx", "python", "py", "pip", "cargo", "rustc", "dotnet", "docker", "kubectl", "curl", "ssh", "scp", "tar",
];

/// Lista de comandos sin duplicados, en orden alfabetico.
pub fn catalog() -> Vec<&'static str> {
    let set: BTreeSet<&str> = COMMANDS.iter().copied().collect();
    set.into_iter().collect()
}

/// Comandos que empiezan por `prefix` (sin distinguir mayusculas). Mas cortos primero.
pub fn suggestions(prefix: &str, limit: usize) -> Vec<&'static str> {
    let p = prefix.to_ascii_lowercase();
    if p.is_empty() {
        return Vec::new();
    }
    let mut hits: Vec<&'static str> = catalog().into_iter().filter(|c| c.starts_with(&p) && *c != p).collect();
    hits.sort_by_key(|c| (c.len(), *c));
    hits.truncate(limit);
    hits
}

/// Parte que falta para completar `prefix` hasta `candidate`. None si no es un prefijo.
pub fn completion_suffix(prefix: &str, candidate: &str) -> Option<String> {
    let p = prefix.to_ascii_lowercase();
    let c = candidate.to_ascii_lowercase();
    if c.starts_with(&p) && c.len() > p.len() {
        Some(candidate[prefix.len()..].to_string())
    } else {
        None
    }
}

/// Solo se corrigen palabras sencillas: letras, digitos y guiones. Nada de rutas ni rutas con puntos.
pub fn correctable(word: &str) -> bool {
    !word.is_empty() && word.len() <= 32 && word.chars().all(|c| c.is_ascii_alphanumeric() || c == '-')
}

/// Distancia de Damerau (optimal string alignment): insercion, borrado, cambio y transposicion.
pub fn edit_distance(a: &str, b: &str) -> usize {
    let a: Vec<char> = a.to_ascii_lowercase().chars().collect();
    let b: Vec<char> = b.to_ascii_lowercase().chars().collect();
    let (n, m) = (a.len(), b.len());
    let mut d = vec![vec![0usize; m + 1]; n + 1];
    for (i, row) in d.iter_mut().enumerate() {
        row[0] = i;
    }
    for j in 0..=m {
        d[0][j] = j;
    }
    for i in 1..=n {
        for j in 1..=m {
            let cost = if a[i - 1] == b[j - 1] { 0 } else { 1 };
            d[i][j] = (d[i - 1][j] + 1).min(d[i][j - 1] + 1).min(d[i - 1][j - 1] + cost);
            if i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1] {
                d[i][j] = d[i][j].min(d[i - 2][j - 2] + 1);
            }
        }
    }
    d[n][m]
}

/// Propuesta de correccion para una palabra desconocida, mirando el catalogo y `extra` (programas del PATH).
/// None si ya es conocida, si no es una palabra sencilla, o si nada esta lo bastante cerca.
pub fn correction_in(word: &str, extra: &[String]) -> Option<String> {
    if !correctable(word) {
        return None;
    }
    let lower = word.to_ascii_lowercase();
    if catalog().iter().any(|c| *c == lower) || extra.iter().any(|c| *c == lower) {
        return None;
    }
    // Umbral: 1 error para palabras cortas, 2 para las largas. Evita correcciones absurdas.
    let max = if lower.len() <= 4 { 1 } else { 2 };
    catalog()
        .into_iter()
        .map(str::to_string)
        .chain(extra.iter().cloned())
        .map(|c| (edit_distance(&lower, &c), c))
        .filter(|(d, _)| *d <= max)
        .min_by_key(|(d, c)| (*d, c.len()))
        .map(|(_, c)| c)
}

/// Correccion solo con el catalogo.
pub fn correction(word: &str) -> Option<String> {
    correction_in(word, &[])
}

/// Comandos parecidos por subsecuencia de letras (p. ej. `ipcnfg` -> ipconfig). Los que empiezan igual van antes.
pub fn fuzzy(query: &str, limit: usize) -> Vec<&'static str> {
    let q = query.to_ascii_lowercase();
    if q.is_empty() {
        return Vec::new();
    }
    let mut hits: Vec<&'static str> = catalog().into_iter().filter(|c| *c != q && subsequence(&q, c)).collect();
    hits.sort_by_key(|c| (!c.starts_with(&q), c.len(), *c));
    hits.truncate(limit);
    hits
}

/// Todas las letras de `q` aparecen en `c`, en el mismo orden.
fn subsequence(q: &str, c: &str) -> bool {
    let mut it = c.chars();
    q.chars().all(|qc| it.any(|cc| cc == qc))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn suggestions_match_prefix_shortest_first() {
        let s = suggestions("gi", 5);
        assert!(s.contains(&"git"));
        assert!(suggestions("", 5).is_empty());
        assert!(suggestions("zzz", 5).is_empty());
    }

    #[test]
    fn completion_suffix_returns_missing_part() {
        assert_eq!(completion_suffix("ech", "echo").as_deref(), Some("o"));
        assert_eq!(completion_suffix("ECH", "echo").as_deref(), Some("o"));
        assert_eq!(completion_suffix("dir", "echo"), None);
    }

    #[test]
    fn corrects_typos_and_transpositions() {
        assert_eq!(correction("gti").as_deref(), Some("git"));
        assert_eq!(correction("dri").as_deref(), Some("dir"));
        assert_eq!(correction("ipconfg").as_deref(), Some("ipconfig"));
        assert_eq!(correction("powrshell").as_deref(), Some("powershell"));
    }

    #[test]
    fn known_commands_and_paths_are_never_corrected() {
        assert_eq!(correction("git"), None);
        assert_eq!(correction("DIR"), None);
        assert_eq!(correction("C:\\Tools\\app.exe"), None);
        assert_eq!(correction("./script.ps1"), None);
    }

    #[test]
    fn far_words_are_left_alone() {
        assert_eq!(correction("miprograma"), None);
        assert_eq!(correction("xyzqq"), None);
    }

    #[test]
    fn fuzzy_and_path_correction() {
        assert!(fuzzy("gt", 5).contains(&"git"));
        assert!(fuzzy("ipcnfg", 5).contains(&"ipconfig"));
        assert_eq!(correction_in("miherr", &["miherr2".to_string()]).as_deref(), Some("miherr2"));
        assert_eq!(correction_in("tokio", &["tokei".to_string()]).as_deref(), Some("tokei"));
    }

    #[test]
    fn edit_distance_counts_transposition_as_one() {
        assert_eq!(edit_distance("gti", "git"), 1);
        assert_eq!(edit_distance("kitten", "sitting"), 3);
    }
}
