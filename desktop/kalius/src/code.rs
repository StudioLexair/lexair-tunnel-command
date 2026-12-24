//! Deteccion de lenguaje al pegar codigo y ruta de ejecucion de archivos. Funciones puras, con pruebas.
//! La deteccion es heuristica: para fragmentos cortos nunca es exacta, por eso se muestra la confianza.
use crate::shell::Route;
use std::path::Path;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Lang {
    Python,
    JavaScript,
    PowerShell,
    Batch,
    Bash,
}

impl Lang {
    pub fn name(self) -> &'static str {
        match self {
            Lang::Python => "Python",
            Lang::JavaScript => "JavaScript",
            Lang::PowerShell => "PowerShell",
            Lang::Batch => "Lote de Windows (.bat)",
            Lang::Bash => "Bash (shell de Linux)",
        }
    }

    pub fn ext(self) -> &'static str {
        match self {
            Lang::Python => "py",
            Lang::JavaScript => "js",
            Lang::PowerShell => "ps1",
            Lang::Batch => "bat",
            Lang::Bash => "sh",
        }
    }
}

/// Lenguaje mas probable y confianza (0-95). None si no hay indicios suficientes.
pub fn detect(text: &str) -> Option<(Lang, u8)> {
    let lines: Vec<&str> = text.lines().map(str::trim).filter(|l| !l.is_empty()).collect();
    let first = *lines.first()?;
    if let Some(shebang) = first.strip_prefix("#!") {
        if shebang.contains("python") {
            return Some((Lang::Python, 95));
        }
        if shebang.contains("bash") || shebang.contains("/sh") {
            return Some((Lang::Bash, 95));
        }
    }
    let scores = [
        (Lang::Python, score(&lines, py_hint)),
        (Lang::JavaScript, score(&lines, js_hint)),
        (Lang::PowerShell, score(&lines, ps_hint)),
        (Lang::Batch, score(&lines, bat_hint)),
        (Lang::Bash, score(&lines, sh_hint)),
    ];
    let (lang, best) = scores.into_iter().max_by_key(|(_, s)| *s)?;
    if best < 2 {
        return None;
    }
    // Cada indicio suma; con 2 es 40 %, con 6 o mas ya llega al 95 %.
    let pct = (best * 16 + 8).min(95) as u8;
    Some((lang, pct))
}

fn score(lines: &[&str], hint: fn(&str) -> bool) -> usize {
    lines.iter().filter(|l| hint(l)).count()
}

fn py_hint(l: &str) -> bool {
    l.starts_with("def ")
        || l.starts_with("import ")
        || (l.starts_with("from ") && l.contains(" import "))
        || l.starts_with("elif ")
        || l.starts_with("print(")
        || l.starts_with("if __name__")
        || (l.starts_with("class ") && l.ends_with(':'))
        || l.contains("self.")
}

fn js_hint(l: &str) -> bool {
    l.starts_with("const ")
        || l.starts_with("let ")
        || l.starts_with("var ")
        || l.starts_with("function ")
        || l.starts_with("console.log")
        || l.starts_with("module.exports")
        || l.contains("require(")
        || l.contains("=> ")
}

fn ps_hint(l: &str) -> bool {
    let lower = l.to_ascii_lowercase();
    lower.starts_with("param(")
        || lower.starts_with("write-host")
        || lower.starts_with("$")
        || lower.contains("| where-object")
        || lower.contains("| foreach-object")
        || lower.contains("$env:")
        || lower.starts_with("get-") && lower.contains(" -")
}

fn bat_hint(l: &str) -> bool {
    let lower = l.to_ascii_lowercase();
    lower == "@echo off"
        || lower.starts_with("rem ")
        || lower.starts_with("goto ")
        || lower.starts_with("if exist")
        || lower.starts_with("set ")
        || lower == "pause"
        || lower.contains("%~")
}

fn sh_hint(l: &str) -> bool {
    l == "fi"
        || l == "done"
        || l == "then"
        || l.starts_with("export ")
        || l.starts_with("sudo ")
        || l.starts_with("apt ")
        || l.contains("$(")
        || (l.starts_with("echo \"") && l.ends_with('"'))
}

/// Ruta de ejecucion de un archivo segun su extension. None si la app no lo ejecuta.
pub fn script_route(path: &Path) -> Option<Route> {
    let ext = path.extension()?.to_str()?.to_ascii_lowercase();
    let p = path.display().to_string();
    match ext.as_str() {
        "py" => Some(Route::Cmd(format!("python \"{p}\""))),
        "js" => Some(Route::Cmd(format!("node \"{p}\""))),
        // Comillas simples escapadas para PowerShell (' se duplica).
        "ps1" => Some(Route::PowerShell(format!("& '{}'", p.replace('\'', "''")))),
        "bat" | "cmd" | "exe" => Some(Route::Cmd(format!("\"{p}\""))),
        _ => None,
    }
}

/// Scripts de texto (no binarios) donde tiene sentido buscar riesgos.
pub fn is_script(path: &Path) -> bool {
    matches!(
        path.extension().and_then(|e| e.to_str()).map(|e| e.to_ascii_lowercase()).as_deref(),
        Some("py" | "js" | "ps1" | "bat" | "cmd" | "sh")
    )
}

/// Extensiones que la app acepta ejecutar al soltarlas.
pub fn is_runnable(path: &Path) -> bool {
    script_route(path).is_some()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn detects_python() {
        let code = "import os\n\ndef saluda(nombre):\n    print(nombre)\n\nif __name__ == \"__main__\":\n    saluda(\"hola\")";
        assert_eq!(detect(code).map(|(l, _)| l), Some(Lang::Python));
    }

    #[test]
    fn detects_javascript() {
        let code = "const x = require('fs');\nlet total = 0;\nfunction suma(a, b) { return a + b; }\nconsole.log(suma(1, 2));";
        assert_eq!(detect(code).map(|(l, _)| l), Some(Lang::JavaScript));
    }

    #[test]
    fn detects_powershell_and_batch() {
        let ps = "param($ruta)\n$items = Get-ChildItem -Path $ruta\n$items | Where-Object { $_.Length -gt 0 }";
        assert_eq!(detect(ps).map(|(l, _)| l), Some(Lang::PowerShell));
        let bat = "@echo off\nset DESTINO=C:\\temp\nif exist %DESTINO% goto fin\n:fin\npause";
        assert_eq!(detect(bat).map(|(l, _)| l), Some(Lang::Batch));
    }

    #[test]
    fn shebang_wins_and_plain_text_is_none() {
        assert_eq!(detect("#!/usr/bin/env python3\nprint(1)").map(|(l, _)| l), Some(Lang::Python));
        assert_eq!(detect("Hola, esto es una nota normal.\nNada de código aquí."), None);
    }

    #[test]
    fn confidence_is_bounded() {
        let (_, pct) = detect("import a\nimport b\nimport c\ndef f():\n    pass\nprint(1)\nfrom x import y").unwrap();
        assert!(pct <= 95 && pct >= 40);
    }

    #[test]
    fn script_routes_by_extension() {
        assert_eq!(script_route(Path::new("C:\\a\\b.py")), Some(Route::Cmd("python \"C:\\a\\b.py\"".into())));
        assert_eq!(script_route(Path::new("x.PS1")), Some(Route::PowerShell("& 'x.PS1'".into())));
        assert_eq!(script_route(Path::new("o'neil.ps1")), Some(Route::PowerShell("& 'o''neil.ps1'".into())));
        assert_eq!(script_route(Path::new("nota.txt")), None);
        assert!(is_runnable(Path::new("tool.exe")));
        assert!(!is_runnable(Path::new("imagen.png")));
    }
}
