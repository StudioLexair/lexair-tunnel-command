//! Temas (6.2): oscuro (por defecto), claro y alto contraste. El tema elegido se guarda en
//! las preferencias (`tema = oscuro|claro|contraste`). Cada color cumple WCAG AA frente a su fondo
//! (las pruebas de este modulo lo comprueban).
use crate::prefs;
use eframe::egui::{Color32, Visuals};
use std::sync::atomic::{AtomicU8, Ordering};

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Theme {
    Oscuro,
    Claro,
    Contraste,
}

/// Colores de un tema.
#[derive(Clone, Copy)]
pub struct Palette {
    pub panel: Color32,
    pub surface: Color32,
    pub text: Color32,
    pub muted: Color32,
    pub accent: Color32,
    pub ok: Color32,
    pub warn: Color32,
    pub error: Color32,
}

pub const OSCURO: Palette = Palette {
    panel: Color32::from_rgb(13, 17, 23),
    surface: Color32::from_rgb(22, 27, 34),
    text: Color32::from_rgb(201, 209, 217),
    muted: Color32::from_rgb(139, 148, 158),
    accent: Color32::from_rgb(88, 166, 255),
    ok: Color32::from_rgb(63, 185, 80),
    warn: Color32::from_rgb(210, 153, 34),
    error: Color32::from_rgb(248, 81, 73),
};

pub const CLARO: Palette = Palette {
    panel: Color32::from_rgb(246, 248, 250),
    surface: Color32::from_rgb(255, 255, 255),
    text: Color32::from_rgb(31, 35, 40),
    muted: Color32::from_rgb(87, 96, 106),
    accent: Color32::from_rgb(9, 105, 218),
    ok: Color32::from_rgb(26, 127, 55),
    warn: Color32::from_rgb(154, 103, 0),
    error: Color32::from_rgb(207, 34, 46),
};

pub const CONTRASTE: Palette = Palette {
    panel: Color32::from_rgb(0, 0, 0),
    surface: Color32::from_rgb(0, 0, 0),
    text: Color32::from_rgb(255, 255, 255),
    muted: Color32::from_rgb(220, 220, 220),
    accent: Color32::from_rgb(255, 255, 0),
    ok: Color32::from_rgb(0, 255, 0),
    warn: Color32::from_rgb(255, 200, 0),
    error: Color32::from_rgb(255, 110, 110),
};

impl Theme {
    pub fn palette(self) -> Palette {
        match self {
            Theme::Oscuro => OSCURO,
            Theme::Claro => CLARO,
            Theme::Contraste => CONTRASTE,
        }
    }

    pub fn key(self) -> &'static str {
        match self {
            Theme::Oscuro => "oscuro",
            Theme::Claro => "claro",
            Theme::Contraste => "contraste",
        }
    }

    pub fn label(self) -> &'static str {
        match self {
            Theme::Oscuro => "Oscuro",
            Theme::Claro => "Claro",
            Theme::Contraste => "Alto contraste",
        }
    }

    pub fn from_key(s: &str) -> Option<Theme> {
        match s {
            "oscuro" => Some(Theme::Oscuro),
            "claro" => Some(Theme::Claro),
            "contraste" => Some(Theme::Contraste),
            _ => None,
        }
    }

    pub const ALL: [Theme; 3] = [Theme::Oscuro, Theme::Claro, Theme::Contraste];

    fn index(self) -> u8 {
        match self {
            Theme::Oscuro => 0,
            Theme::Claro => 1,
            Theme::Contraste => 2,
        }
    }
}

static CURRENT: AtomicU8 = AtomicU8::new(0);

/// Tema activo. Se fija al arrancar y al cambiarlo en Ajustes.
pub fn current() -> Theme {
    match CURRENT.load(Ordering::Relaxed) {
        1 => Theme::Claro,
        2 => Theme::Contraste,
        _ => Theme::Oscuro,
    }
}

pub fn set_current(t: Theme) {
    CURRENT.store(t.index(), Ordering::Relaxed);
}

/// Tema guardado en las preferencias; oscuro si no hay ninguno o no se reconoce.
pub fn saved() -> Theme {
    prefs::load().get("tema").and_then(|v| Theme::from_key(v)).unwrap_or(Theme::Oscuro)
}

/// Guarda el tema en las preferencias.
pub fn save(t: Theme) -> std::io::Result<()> {
    prefs::set_value("tema", t.key())
}

/// Visuales de egui para el tema dado (base clara u oscura, con los colores de la paleta).
pub fn visuals(t: Theme) -> Visuals {
    let p = t.palette();
    let mut v = if t == Theme::Claro { Visuals::light() } else { Visuals::dark() };
    v.panel_fill = p.panel;
    v.window_fill = p.surface;
    v.extreme_bg_color = p.surface;
    v.override_text_color = Some(p.text);
    v.selection.bg_fill = p.accent;
    v.hyperlink_color = p.accent;
    v
}

pub fn text() -> Color32 { palette().text }
pub fn muted() -> Color32 { palette().muted }
pub fn accent() -> Color32 { palette().accent }
pub fn ok() -> Color32 { palette().ok }
pub fn warn() -> Color32 { palette().warn }
pub fn error() -> Color32 { palette().error }

fn palette() -> Palette {
    current().palette()
}

/// Contraste WCAG entre dos colores (1.0 a 21.0).
pub fn contrast(a: Color32, b: Color32) -> f32 {
    fn lum(c: Color32) -> f32 {
        let f = |v: u8| {
            let s = v as f32 / 255.0;
            if s <= 0.03928 { s / 12.92 } else { ((s + 0.055) / 1.055).powf(2.4) }
        };
        0.2126 * f(c.r()) + 0.7152 * f(c.g()) + 0.0722 * f(c.b())
    }
    let (x, y) = (lum(a), lum(b));
    let (hi, lo) = if x > y { (x, y) } else { (y, x) };
    (hi + 0.05) / (lo + 0.05)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn every_theme_meets_wcag_aa_for_text_and_muted() {
        for t in Theme::ALL {
            let p = t.palette();
            for fg in [p.text, p.muted, p.accent, p.ok, p.warn, p.error] {
                assert!(contrast(fg, p.panel) >= 4.5, "{:?}: contraste insuficiente", t);
                assert!(contrast(fg, p.surface) >= 4.5, "{:?}: contraste insuficiente sobre superficie", t);
            }
        }
    }

    #[test]
    fn keys_roundtrip_and_unknown_is_none() {
        for t in Theme::ALL {
            assert_eq!(Theme::from_key(t.key()), Some(t));
        }
        assert_eq!(Theme::from_key("neon"), None);
    }

    #[test]
    fn current_follows_set() {
        set_current(Theme::Claro);
        assert_eq!(current(), Theme::Claro);
        set_current(Theme::Oscuro);
        assert_eq!(current(), Theme::Oscuro);
    }
}
