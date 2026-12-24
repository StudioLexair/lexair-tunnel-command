//! Archivos: huella SHA-256 para confirmar antes de ejecutar y guardado de fragmentos pegados.
use sha2::{Digest, Sha256};
use std::fs::{self, File};
use std::io::{self, BufReader, Read};
use std::path::{Path, PathBuf};
use std::time::{SystemTime, UNIX_EPOCH};

/// Tamano maximo que se hashea en el hilo de la interfaz (evita bloquear con archivos enormes).
pub const MAX_HASH_BYTES: u64 = 200 * 1024 * 1024;

/// SHA-256 en hexadecimal, o None si el archivo es demasiado grande o no se puede leer.
pub fn sha256_hex(path: &Path) -> Option<String> {
    let file = File::open(path).ok()?;
    if file.metadata().ok()?.len() > MAX_HASH_BYTES {
        return None;
    }
    let mut reader = BufReader::new(file);
    let mut hasher = Sha256::new();
    let mut buf = [0u8; 64 * 1024];
    loop {
        let n = reader.read(&mut buf).ok()?;
        if n == 0 {
            break;
        }
        hasher.update(&buf[..n]);
    }
    Some(hasher.finalize().iter().map(|b| format!("{b:02x}")).collect())
}

/// Estado de la firma digital (Authenticode) de un .exe, .dll, .ps1 o .msi. Solo en Windows.
pub fn signature(path: &Path) -> Option<String> {
    let ext = path.extension()?.to_str()?.to_ascii_lowercase();
    if !matches!(ext.as_str(), "exe" | "dll" | "ps1" | "msi") {
        return None;
    }
    signature_impl(path)
}

#[cfg(windows)]
fn signature_impl(path: &Path) -> Option<String> {
    let p = path.display().to_string().replace('\'', "''");
    let script = format!(
        "$s=Get-AuthenticodeSignature -LiteralPath '{p}'; if($s.SignerCertificate){{ \"$($s.Status) | $($s.SignerCertificate.Subject)\" }} else {{ $s.Status.ToString() }}"
    );
    let (_, out) = crate::run::capture("powershell.exe", &["-NoProfile", "-NonInteractive", "-Command", &script])?;
    Some(out.trim().to_string())
}

#[cfg(not(windows))]
fn signature_impl(_path: &Path) -> Option<String> {
    None
}

/// Guarda un fragmento pegado en `dir` con nombre unico y la extension indicada.
pub fn save_snippet(dir: &Path, text: &str, ext: &str) -> io::Result<PathBuf> {
    fs::create_dir_all(dir)?;
    let secs = SystemTime::now().duration_since(UNIX_EPOCH).map(|d| d.as_secs()).unwrap_or(0);
    let path = dir.join(format!("gm-kalius-{secs}.{ext}"));
    fs::write(&path, text)?;
    Ok(path)
}

/// Carpeta de datos de la app (historial, alias): %LOCALAPPDATA%\GM Kalius, o la temporal si no existe.
pub fn data_dir() -> PathBuf {
    std::env::var_os("LOCALAPPDATA")
        .map(|p| PathBuf::from(p).join("GM Kalius"))
        .unwrap_or_else(|| std::env::temp_dir().join("gm-kalius-data"))
}

/// Carpeta para ejecutar fragmentos pegados sin ensuciar el proyecto del usuario.
pub fn scratch_dir() -> PathBuf {
    std::env::temp_dir().join("gm-kalius")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn sha256_known_vector() {
        let dir = scratch_dir();
        let path = save_snippet(&dir, "abc", "txt").expect("escritura");
        assert_eq!(
            sha256_hex(&path).as_deref(),
            Some("ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        );
        let _ = fs::remove_file(path);
    }
}
