//! Preferencias de la app: un archivo de texto `clave = valor` en la carpeta de datos.
//! No toca el sistema; solo recuerda opciones de la propia consola.
use crate::files;
use std::collections::BTreeMap;
use std::fs;
use std::io;
use std::path::PathBuf;

pub fn path() -> PathBuf {
    files::data_dir().join("prefs.txt")
}

pub fn parse(text: &str) -> BTreeMap<String, String> {
    text.lines()
        .filter_map(|l| {
            let (k, v) = l.split_once('=')?;
            let k = k.trim();
            (!k.is_empty() && !k.starts_with('#')).then(|| (k.to_string(), v.trim().to_string()))
        })
        .collect()
}

pub fn render(map: &BTreeMap<String, String>) -> String {
    map.iter().map(|(k, v)| format!("{k} = {v}\n")).collect()
}

pub fn load() -> BTreeMap<String, String> {
    fs::read_to_string(path()).map(|t| parse(&t)).unwrap_or_default()
}

pub fn flag(key: &str) -> bool {
    load().get(key).is_some_and(|v| v == "si")
}

/// Guarda un valor de texto (una sola linea, sin saltos).
pub fn set_value(key: &str, value: &str) -> io::Result<()> {
    let mut map = load();
    map.insert(key.to_string(), value.replace(['\n', '\r'], " "));
    if let Some(parent) = path().parent() {
        fs::create_dir_all(parent)?;
    }
    fs::write(path(), render(&map))
}

/// Guarda una preferencia booleana (si/no).
pub fn set_flag(key: &str, on: bool) -> io::Result<()> {
    let mut map = load();
    map.insert(key.to_string(), if on { "si" } else { "no" }.to_string());
    if let Some(parent) = path().parent() {
        fs::create_dir_all(parent)?;
    }
    fs::write(path(), render(&map))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn roundtrip_ignores_comments_and_bad_lines() {
        let map = parse("# nota\nnotify = si\nsin_igual\n  x =  1 \n");
        assert_eq!(map.get("notify").map(String::as_str), Some("si"));
        assert_eq!(map.get("x").map(String::as_str), Some("1"));
        assert_eq!(parse(&render(&map)), map);
    }
}
