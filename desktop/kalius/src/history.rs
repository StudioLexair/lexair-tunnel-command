//! Historial persistente de comandos (catalogo 1.6): un registro JSON por linea, en %LOCALAPPDATA%.
//! Sin base de datos: un archivo de texto que se puede abrir y borrar a mano.
use crate::files;
use serde_json::{json, Value};
use std::fs::{self, OpenOptions};
use std::io::{self, Write};
use std::path::{Path, PathBuf};

/// Registros que se cargan al abrir la busqueda.
const MAX_LOAD: usize = 5000;

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Entry {
    /// Segundos desde 1970 (hora UTC).
    pub when: u64,
    pub dir: String,
    pub line: String,
    pub code: Option<i32>,
    pub ms: u64,
}

pub fn path() -> PathBuf {
    files::data_dir().join("history.jsonl")
}

pub fn encode(e: &Entry) -> String {
    json!({ "t": e.when, "dir": e.dir, "cmd": e.line, "code": e.code, "ms": e.ms }).to_string()
}

pub fn decode(s: &str) -> Option<Entry> {
    let v: Value = serde_json::from_str(s).ok()?;
    Some(Entry {
        when: v["t"].as_u64()?,
        dir: v["dir"].as_str()?.to_string(),
        line: v["cmd"].as_str()?.to_string(),
        code: v["code"].as_i64().map(|c| c as i32),
        ms: v["ms"].as_u64().unwrap_or(0),
    })
}

/// Carga los ultimos registros validos. Las lineas rotas se ignoran.
pub fn load(path: &Path) -> Vec<Entry> {
    let Ok(text) = fs::read_to_string(path) else { return Vec::new() };
    let mut all: Vec<Entry> = text.lines().filter_map(decode).collect();
    if all.len() > MAX_LOAD {
        all.drain(..all.len() - MAX_LOAD);
    }
    all
}

pub fn append(path: &Path, e: &Entry) -> io::Result<()> {
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent)?;
    }
    let mut f = OpenOptions::new().create(true).append(true).open(path)?;
    writeln!(f, "{}", encode(e))
}

/// Busqueda por subcadena (sin mayusculas), mas reciente primero, sin repetir comandos.
pub fn search<'a>(entries: &'a [Entry], query: &str, limit: usize) -> Vec<&'a Entry> {
    let q = query.to_lowercase();
    let mut seen: Vec<&str> = Vec::new();
    let mut out = Vec::new();
    for e in entries.iter().rev() {
        if out.len() >= limit {
            break;
        }
        if !q.is_empty() && !e.line.to_lowercase().contains(&q) {
            continue;
        }
        if seen.contains(&e.line.as_str()) {
            continue;
        }
        seen.push(&e.line);
        out.push(e);
    }
    out
}

/// Comando mas usado en `dir` (empate: el mas reciente). None si no hay historial en esa carpeta.
pub fn predict(entries: &[Entry], dir: &str) -> Option<String> {
    let mut stats: std::collections::HashMap<&str, (usize, u64)> = std::collections::HashMap::new();
    for e in entries.iter().filter(|e| e.dir == dir) {
        let s = stats.entry(e.line.as_str()).or_insert((0, 0));
        s.0 += 1;
        s.1 = s.1.max(e.when);
    }
    stats.into_iter().max_by_key(|(_, (n, last))| (*n, *last)).map(|(line, _)| line.to_string())
}

/// El historial completo como JSON (para `historial --json`).
pub fn as_json(entries: &[Entry]) -> String {
    let items: Vec<Value> = entries
        .iter()
        .map(|e| json!({ "t": e.when, "dir": e.dir, "cmd": e.line, "code": e.code, "ms": e.ms }))
        .collect();
    Value::Array(items).to_string()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn entry(line: &str, t: u64) -> Entry {
        Entry { when: t, dir: "C:\\x".into(), line: line.into(), code: Some(0), ms: 5 }
    }

    #[test]
    fn roundtrip_and_search_order() {
        let a = entry("git status", 1);
        assert_eq!(decode(&encode(&a)), Some(a.clone()));
        let all = vec![entry("git status", 1), entry("dir", 2), entry("git status", 3)];
        let found = search(&all, "git", 10);
        assert_eq!(found.len(), 1, "los duplicados se ocultan");
        assert_eq!(found[0].when, 3, "el mas reciente primero");
        assert_eq!(search(&all, "", 10).len(), 2);
    }

    #[test]
    fn append_and_load_skip_broken_lines() {
        let p = std::env::temp_dir().join(format!("gmk-hist-{}.jsonl", std::process::id()));
        let _ = fs::remove_file(&p);
        append(&p, &entry("echo a", 1)).unwrap();
        fs::write(&p, format!("{}\nno es json\n", fs::read_to_string(&p).unwrap())).unwrap();
        let loaded = load(&p);
        assert_eq!(loaded.len(), 1);
        assert_eq!(loaded[0].line, "echo a");
        let _ = fs::remove_file(&p);
    }

    #[test]
    fn predicts_most_used_command_in_folder() {
        let mut all = vec![entry("git status", 1), entry("dir", 5), entry("git status", 2)];
        all[1].dir = "C:\\otra".into();
        assert_eq!(predict(&all, "C:\\x").as_deref(), Some("git status"));
        assert_eq!(predict(&all, "C:\\nada"), None);
    }

    #[test]
    fn json_export_is_an_array() {
        let v: Value = serde_json::from_str(&as_json(&[entry("dir", 1)])).unwrap();
        assert_eq!(v[0]["cmd"], "dir");
    }
}
