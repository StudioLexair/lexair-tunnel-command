//! Barra de estado (6.5): carpeta, rama de git, ultimo codigo de salida y duracion, usuario y
//! si la consola esta elevada. Todo se lee del sistema sin ejecutar comandos.
use std::fs;
use std::path::{Path, PathBuf};

/// Rama de git de `dir` leyendo `.git/HEAD` hacia arriba (sin ejecutar git).
/// Con HEAD separado devuelve los 7 primeros caracteres del hash.
pub fn git_branch(dir: &Path) -> Option<String> {
    let mut cur: Option<PathBuf> = Some(dir.to_path_buf());
    while let Some(d) = cur {
        let head = d.join(".git").join("HEAD");
        if let Ok(text) = fs::read_to_string(&head) {
            return parse_head(&text);
        }
        cur = d.parent().map(Path::to_path_buf);
    }
    None
}

pub fn parse_head(text: &str) -> Option<String> {
    let t = text.trim();
    if let Some(r) = t.strip_prefix("ref: refs/heads/") {
        Some(r.to_string())
    } else if t.len() >= 7 && t.chars().all(|c| c.is_ascii_hexdigit()) {
        Some(t[..7].to_string())
    } else {
        None
    }
}

/// Usuario de Windows (o del sistema en otras plataformas).
pub fn user() -> String {
    std::env::var("USERNAME").or_else(|_| std::env::var("USER")).unwrap_or_else(|_| "usuario".into())
}

/// Consola con privilegios de administrador. None si no se puede saber.
#[cfg(windows)]
pub fn elevated() -> Option<bool> {
    use windows_sys::Win32::Foundation::{CloseHandle, HANDLE};
    use windows_sys::Win32::Security::{GetTokenInformation, TokenElevation, TOKEN_ELEVATION, TOKEN_QUERY};
    use windows_sys::Win32::System::Threading::{GetCurrentProcess, OpenProcessToken};
    unsafe {
        let mut token: HANDLE = std::ptr::null_mut();
        if OpenProcessToken(GetCurrentProcess(), TOKEN_QUERY, &mut token) == 0 {
            return None;
        }
        let mut elev = TOKEN_ELEVATION { TokenIsElevated: 0 };
        let mut len = 0u32;
        let ok = GetTokenInformation(
            token,
            TokenElevation,
            &mut elev as *mut TOKEN_ELEVATION as *mut core::ffi::c_void,
            std::mem::size_of::<TOKEN_ELEVATION>() as u32,
            &mut len,
        );
        CloseHandle(token);
        (ok != 0).then_some(elev.TokenIsElevated != 0)
    }
}

#[cfg(not(windows))]
pub fn elevated() -> Option<bool> {
    None
}

/// Duracion legible: 320 ms, 4.2 s, 2 min 5 s.
pub fn duration_text(ms: u64) -> String {
    if ms < 1000 {
        format!("{ms} ms")
    } else if ms < 60_000 {
        format!("{:.1} s", ms as f64 / 1000.0)
    } else {
        format!("{} min {} s", ms / 60_000, (ms / 1000) % 60)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_branch_and_detached_head() {
        assert_eq!(parse_head("ref: refs/heads/main\n").as_deref(), Some("main"));
        assert_eq!(parse_head("0123456789abcdef0123456789abcdef01234567\n").as_deref(), Some("0123456"));
        assert_eq!(parse_head("basura"), None);
    }

    #[test]
    fn finds_repo_above_current_dir() {
        let base = std::env::temp_dir().join(format!("gmk-status-{}", std::process::id()));
        let inner = base.join("a").join("b");
        fs::create_dir_all(base.join(".git")).unwrap();
        fs::create_dir_all(&inner).unwrap();
        fs::write(base.join(".git").join("HEAD"), "ref: refs/heads/feature/x\n").unwrap();
        assert_eq!(git_branch(&inner).as_deref(), Some("feature/x"));
        let _ = fs::remove_dir_all(&base);
    }

    #[test]
    fn duration_text_scales() {
        assert_eq!(duration_text(320), "320 ms");
        assert_eq!(duration_text(4200), "4.2 s");
        assert_eq!(duration_text(125_000), "2 min 5 s");
    }
}
