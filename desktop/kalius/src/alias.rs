//! Alias (catalogo 1.9): archivo de texto `nombre = comando`. Solo sustituye texto; nunca ejecuta codigo.
use std::path::Path;

/// Lee `nombre = expansion`. Ignora comentarios (#), lineas vacias y nombres no validos.
pub fn parse(text: &str) -> Vec<(String, String)> {
    text.lines()
        .map(str::trim)
        .filter(|l| !l.is_empty() && !l.starts_with('#'))
        .filter_map(|l| {
            let (name, exp) = l.split_once('=')?;
            let name = name.trim();
            let exp = exp.trim();
            let valid = !name.is_empty() && name.chars().all(|c| c.is_ascii_alphanumeric() || c == '-' || c == '_');
            (valid && !exp.is_empty()).then(|| (name.to_string(), exp.to_string()))
        })
        .collect()
}

/// Sustituye la primera palabra si es un alias. Una sola pasada: un alias no se expande dentro de otro.
pub fn expand(line: &str, aliases: &[(String, String)]) -> String {
    let trimmed = line.trim();
    let (word, rest) = match trimmed.find(char::is_whitespace) {
        Some(i) => (&trimmed[..i], trimmed[i..].trim()),
        None => (trimmed, ""),
    };
    match aliases.iter().find(|(n, _)| n.eq_ignore_ascii_case(word)) {
        Some((_, exp)) if rest.is_empty() => exp.clone(),
        Some((_, exp)) => format!("{exp} {rest}"),
        None => line.to_string(),
    }
}

pub fn load(path: &Path) -> Vec<(String, String)> {
    std::fs::read_to_string(path).map(|t| parse(&t)).unwrap_or_default()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_and_expands() {
        let a = parse("# comentario\ngs = git status\nbad line\n  ll=dir /w  \n");
        assert_eq!(a.len(), 2);
        assert_eq!(expand("gs", &a), "git status");
        assert_eq!(expand("ll C:\\", &a), "dir /w C:\\");
        assert_eq!(expand("echo gs", &a), "echo gs", "solo la primera palabra");
    }
}
