//! Secuencias de control ANSI/VT: en la salida no interactiva se quitan (colores, cursor, titulo).
//! El color de la salida se conserva en la pantalla de programas interactivos (session.rs).

/// Quita secuencias ESC [ ... letra, ESC ] ... BEL/ESC \ y ESC + un caracter.
pub fn strip(text: &str) -> String {
    let mut out = String::with_capacity(text.len());
    let mut chars = text.chars().peekable();
    while let Some(c) = chars.next() {
        if c != '\u{1b}' {
            // Los retrocesos (\x08) de la salida se descartan tambien.
            if c != '\u{8}' {
                out.push(c);
            }
            continue;
        }
        match chars.peek() {
            // CSI: parametros hasta una letra final entre @ y ~.
            Some('[') => {
                chars.next();
                for n in chars.by_ref() {
                    if ('@'..='~').contains(&n) {
                        break;
                    }
                }
            }
            // OSC (titulo, enlaces): hasta BEL o ESC \.
            Some(']') => {
                chars.next();
                while let Some(n) = chars.next() {
                    if n == '\u{7}' {
                        break;
                    }
                    if n == '\u{1b}' {
                        chars.next();
                        break;
                    }
                }
            }
            Some(_) => {
                chars.next();
            }
            None => {}
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn removes_colors_and_cursor_moves() {
        assert_eq!(strip("\u{1b}[31mrojo\u{1b}[0m normal"), "rojo normal");
        assert_eq!(strip("\u{1b}[2J\u{1b}[H  texto"), "  texto");
    }

    #[test]
    fn removes_titles_and_keeps_plain_text() {
        assert_eq!(strip("\u{1b}]0;titulo\u{7}hola"), "hola");
        assert_eq!(strip("sin codigos ñ á"), "sin codigos ñ á");
    }
}
