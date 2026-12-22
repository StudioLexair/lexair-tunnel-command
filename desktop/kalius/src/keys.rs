#![allow(dead_code)] // Reservado para el modo interactivo (pantalla completa de programas como vim).
//! Traduccion de teclas y colores de la terminal. Funciones puras, con pruebas.
use eframe::egui::{Color32, Key};

/// Bytes que la terminal envia para una tecla especial (modo normal de xterm).
/// Devuelve None si la tecla no tiene secuencia propia.
pub fn key_bytes(key: Key, ctrl: bool) -> Option<Vec<u8>> {
    if ctrl {
        // Ctrl+A..Z = 0x01..0x1A (Ctrl+C = 0x03 interrumpe el proceso).
        let letters = [
            Key::A, Key::B, Key::C, Key::D, Key::E, Key::F, Key::G, Key::H, Key::I, Key::J, Key::K, Key::L, Key::M,
            Key::N, Key::O, Key::P, Key::Q, Key::R, Key::S, Key::T, Key::U, Key::V, Key::W, Key::X, Key::Y, Key::Z,
        ];
        if let Some(pos) = letters.iter().position(|k| *k == key) {
            return Some(vec![pos as u8 + 1]);
        }
    }
    let seq: &[u8] = match key {
        Key::Enter => b"\r",
        Key::Backspace => b"\x7f",
        Key::Tab => b"\t",
        Key::Escape => b"\x1b",
        Key::ArrowUp => b"\x1b[A",
        Key::ArrowDown => b"\x1b[B",
        Key::ArrowRight => b"\x1b[C",
        Key::ArrowLeft => b"\x1b[D",
        Key::Home => b"\x1b[H",
        Key::End => b"\x1b[F",
        Key::Delete => b"\x1b[3~",
        Key::PageUp => b"\x1b[5~",
        Key::PageDown => b"\x1b[6~",
        _ => return None,
    };
    Some(seq.to_vec())
}

const DEFAULT_FG: Color32 = Color32::from_rgb(204, 204, 204);
const DEFAULT_BG: Color32 = Color32::from_rgb(12, 12, 12);

/// Color de la paleta de 16 colores (estilo Windows Terminal).
const ANSI16: [(u8, u8, u8); 16] = [
    (12, 12, 12), (197, 15, 31), (19, 161, 14), (193, 156, 0),
    (0, 55, 218), (136, 23, 152), (58, 150, 221), (204, 204, 204),
    (118, 118, 118), (231, 72, 86), (22, 198, 12), (249, 241, 165),
    (59, 120, 255), (180, 0, 158), (97, 214, 214), (242, 242, 242),
];

/// Convierte un color de la terminal a RGB. `default` se usa para el color por defecto.
pub fn to_rgb(color: vt100::Color, is_fg: bool) -> Color32 {
    match color {
        vt100::Color::Default => {
            if is_fg {
                DEFAULT_FG
            } else {
                DEFAULT_BG
            }
        }
        vt100::Color::Rgb(r, g, b) => Color32::from_rgb(r, g, b),
        vt100::Color::Idx(i) => indexed(i),
    }
}

/// Paleta de 256 colores: 16 base, cubo 6x6x6 y 24 grises.
pub fn indexed(i: u8) -> Color32 {
    if i < 16 {
        let (r, g, b) = ANSI16[i as usize];
        return Color32::from_rgb(r, g, b);
    }
    if i < 232 {
        let n = i - 16;
        let level = |v: u8| if v == 0 { 0 } else { 55 + 40 * v };
        return Color32::from_rgb(level(n / 36), level((n / 6) % 6), level(n % 6));
    }
    let g = 8 + 10 * (i - 232);
    Color32::from_rgb(g, g, g)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn ctrl_c_is_etx_and_enter_is_cr() {
        assert_eq!(key_bytes(Key::C, true), Some(vec![0x03]));
        assert_eq!(key_bytes(Key::Enter, false), Some(b"\r".to_vec()));
        assert_eq!(key_bytes(Key::Backspace, false), Some(vec![0x7f]));
    }

    #[test]
    fn arrows_use_xterm_sequences() {
        assert_eq!(key_bytes(Key::ArrowUp, false), Some(b"\x1b[A".to_vec()));
        assert_eq!(key_bytes(Key::Delete, false), Some(b"\x1b[3~".to_vec()));
    }

    #[test]
    fn plain_letters_have_no_special_sequence() {
        assert_eq!(key_bytes(Key::A, false), None);
    }

    #[test]
    fn palette_covers_cube_and_grays() {
        assert_eq!(indexed(16), Color32::from_rgb(0, 0, 0));
        assert_eq!(indexed(231), Color32::from_rgb(255, 255, 255));
        assert_eq!(indexed(232), Color32::from_rgb(8, 8, 8));
        assert_eq!(indexed(255), Color32::from_rgb(238, 238, 238));
    }

    #[test]
    fn default_colors_and_rgb_pass_through() {
        assert_eq!(to_rgb(vt100::Color::Default, true), DEFAULT_FG);
        assert_eq!(to_rgb(vt100::Color::Default, false), DEFAULT_BG);
        assert_eq!(to_rgb(vt100::Color::Rgb(1, 2, 3), true), Color32::from_rgb(1, 2, 3));
    }
}
