//! Registro de eventos. Cada linea: marca de tiempo (segundos Unix), nivel y mensaje redactado.
use std::fs::{self, OpenOptions};
use std::io::Write;
use std::path::PathBuf;
use std::time::{SystemTime, UNIX_EPOCH};

/// Oculta tokens conocidos antes de escribir en disco. No sustituye a no registrar secretos.
pub fn redact(text: &str) -> String {
    let mut out = text.to_string();
    for prefix in ["ghp_", "gho_", "ghu_", "ghs_", "ghr_", "github_pat_", "cfat_", "sk-"] {
        while let Some(pos) = out.find(prefix) {
            let end = out[pos..]
                .find(|c: char| !(c.is_ascii_alphanumeric() || c == '_' || c == '-'))
                .map(|e| pos + e)
                .unwrap_or(out.len());
            out.replace_range(pos..end, "[REDACTED]");
        }
    }
    out
}

pub struct EventLog {
    path: PathBuf,
}

impl EventLog {
    pub fn new(path: PathBuf) -> Self {
        if let Some(dir) = path.parent() {
            let _ = fs::create_dir_all(dir);
        }
        EventLog { path }
    }

    pub fn path(&self) -> &PathBuf {
        &self.path
    }

    pub fn write(&self, level: &str, message: &str) {
        let ts = SystemTime::now().duration_since(UNIX_EPOCH).map(|d| d.as_secs()).unwrap_or(0);
        let line = format!("{ts} | {level:<5} | {}\n", redact(message));
        if let Ok(mut f) = OpenOptions::new().create(true).append(true).open(&self.path) {
            let _ = f.write_all(line.as_bytes());
        }
    }

    pub fn tail(&self, lines: usize) -> Vec<String> {
        let text = fs::read_to_string(&self.path).unwrap_or_default();
        let all: Vec<String> = text.lines().map(|l| l.to_string()).collect();
        let start = all.len().saturating_sub(lines);
        all[start..].to_vec()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn redacts_github_and_cloudflare_tokens() {
        let r = redact("token ghp_abcdefghij0123456789 y cfat_zzzzzzzzzz00 fin");
        assert!(!r.contains("ghp_abc"));
        assert!(!r.contains("cfat_zzz"));
        assert!(r.contains("[REDACTED]"));
    }

    #[test]
    fn writes_and_reads_tail() {
        let dir = std::env::temp_dir().join(format!("ltc-log-{}", std::process::id()));
        let log = EventLog::new(dir.join("t.log"));
        log.write("INFO", "primera");
        log.write("WARN", "segunda");
        let tail = log.tail(1);
        assert_eq!(tail.len(), 1);
        assert!(tail[0].contains("segunda"));
        let _ = fs::remove_dir_all(dir);
    }
}
