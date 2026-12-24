//! Analisis previo de scripts (catalogo 4.4): marca comandos peligrosos. Solo avisa, nunca bloquea.
//! Heuristica por texto: puede dar falsos positivos y no sustituye a leer el codigo.

/// Patrones de una sola palabra (se buscan como palabra completa).
const WORDS: &[(&str, &str)] = &[
    ("iex", "ejecuta texto como código (Invoke-Expression)"),
    ("format", "puede formatear discos"),
];

/// Patrones que se buscan como subcadena (en minusculas).
const PHRASES: &[(&str, &str)] = &[
    ("invoke-expression", "ejecuta texto como código"),
    ("invoke-webrequest", "descarga datos de internet"),
    ("downloadstring", "descarga y puede ejecutar código"),
    ("| sh", "ejecuta lo descargado con el shell"),
    ("| bash", "ejecuta lo descargado con el shell"),
    ("del /s", "borra en subcarpetas"),
    ("rd /s", "borra carpetas enteras"),
    ("rm -rf", "borra de forma recursiva"),
    ("reg add", "modifica el registro"),
    ("reg delete", "borra del registro"),
    ("set-executionpolicy", "cambia la política de ejecución"),
    ("remove-item", "borra archivos o carpetas"),
    ("schtasks /create", "crea tareas programadas"),
    ("net user", "gestiona usuarios del sistema"),
];

/// Lineas sospechosas con el motivo. Como mucho 10.
pub fn risks(text: &str) -> Vec<String> {
    let mut out = Vec::new();
    for line in text.lines() {
        let lower = line.to_ascii_lowercase();
        let words: Vec<&str> = lower.split(|c: char| !c.is_ascii_alphanumeric()).collect();
        // Todos los motivos de la linea, no solo el primero.
        let mut reasons: Vec<&str> = WORDS.iter().filter(|(w, _)| words.contains(w)).map(|(_, why)| *why).collect();
        reasons.extend(PHRASES.iter().filter(|(p, _)| lower.contains(p)).map(|(_, why)| *why));
        if !reasons.is_empty() {
            out.push(format!("{} — {}", line.trim(), reasons.join("; ")));
            if out.len() == 10 {
                break;
            }
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn flags_download_and_execute() {
        let r = risks("Invoke-WebRequest https://x/a.ps1 | iex\necho hola");
        assert_eq!(r.len(), 1);
        assert!(r[0].contains("descarga"));
    }

    #[test]
    fn words_must_match_whole() {
        // "index" y "formatting" no son "iex" ni "format".
        assert!(risks("var index = formatting;").is_empty());
        assert_eq!(risks("format C:").len(), 1);
    }

    #[test]
    fn flags_registry_and_recursive_delete() {
        assert_eq!(risks("reg add HKCU\\Software\\X /v a /d 1\nrm -rf /tmp/x").len(), 2);
    }
}
