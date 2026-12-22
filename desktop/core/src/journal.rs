//! Diario de cambios de red (escritura anticipada). Antes de cambiar algo se guarda como deshacerlo.
//! Si la app se cierra a mitad, el diario queda en disco y permite restaurar la red.
//! Regla: al deshacer se ejecutan TODOS los pasos registrados, en orden inverso, incluidos los que
//! fallaron a mitad (un deshacer sobre algo que no existe es inofensivo).
use serde::{Deserialize, Serialize};
use std::fs;
use std::path::Path;

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Step {
    pub description: String,
    /// Comando que se va a ejecutar (argv, sin shell).
    pub apply: Vec<String>,
    /// Comando que lo deshace (argv, sin shell).
    pub undo: Vec<String>,
    /// true cuando el comando de aplicar termino bien. Solo informativo: el deshacer no depende de ello.
    pub applied: bool,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, Default)]
pub struct Journal {
    pub steps: Vec<Step>,
}

impl Journal {
    /// Registra un paso ANTES de ejecutarlo. Devuelve su indice.
    pub fn push(&mut self, description: &str, apply: Vec<String>, undo: Vec<String>) -> usize {
        self.steps.push(Step { description: description.into(), apply, undo, applied: false });
        self.steps.len() - 1
    }

    pub fn mark_applied(&mut self, index: usize) {
        if let Some(s) = self.steps.get_mut(index) {
            s.applied = true;
        }
    }

    /// Comandos para deshacer: todos los pasos, del ultimo al primero.
    pub fn undo_commands(&self) -> Vec<Vec<String>> {
        self.steps.iter().rev().map(|s| s.undo.clone()).collect()
    }

    /// Escribe el diario de forma atomica (archivo temporal + renombrado).
    pub fn save(&self, path: &Path) -> Result<(), String> {
        if let Some(dir) = path.parent() {
            fs::create_dir_all(dir).map_err(|e| format!("no se puede crear {}: {e}", dir.display()))?;
        }
        let tmp = path.with_extension("json.tmp");
        let text = serde_json::to_string_pretty(self).map_err(|e| e.to_string())?;
        fs::write(&tmp, text).map_err(|e| format!("no se puede escribir el diario: {e}"))?;
        fs::rename(&tmp, path).map_err(|e| format!("no se puede guardar el diario: {e}"))
    }

    /// Carga el diario. None si no existe o no se puede leer.
    pub fn load(path: &Path) -> Option<Journal> {
        let text = fs::read_to_string(path).ok()?;
        serde_json::from_str(&text).ok()
    }

    pub fn remove(path: &Path) {
        let _ = fs::remove_file(path);
    }
}

/// Argumentos para restaurar el DNS de un adaptador: DHCP si no habia servidores fijos, o los anteriores.
pub fn dns_restore_args(adapter: &str, previous: &[String]) -> Vec<Vec<String>> {
    let name = format!("name={adapter}");
    if previous.is_empty() {
        return vec![vec!["netsh".into(), "interface".into(), "ip".into(), "set".into(), "dns".into(), name, "dhcp".into()]];
    }
    let mut out = Vec::new();
    for (i, dns) in previous.iter().enumerate() {
        if i == 0 {
            out.push(vec!["netsh".into(), "interface".into(), "ip".into(), "set".into(), "dns".into(), name.clone(), "static".into(), dns.clone(), "primary".into()]);
        } else {
            out.push(vec!["netsh".into(), "interface".into(), "ip".into(), "add".into(), "dns".into(), name.clone(), dns.clone(), format!("index={}", i + 1)]);
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::path::PathBuf;

    fn tmp_file(tag: &str) -> PathBuf {
        let mut p = std::env::temp_dir();
        p.push(format!("ltc-journal-{}-{tag}.json", std::process::id()));
        p
    }

    #[test]
    fn undo_runs_all_steps_in_reverse_even_if_not_applied() {
        let mut j = Journal::default();
        j.push("ruta excepcion", vec!["a".into()], vec!["undo-a".into()]);
        let b = j.push("ruta 0/1", vec!["b".into()], vec!["undo-b".into()]);
        j.mark_applied(0);
        // El paso b no llego a marcarse como aplicado (fallo a mitad): igualmente se deshace.
        assert!(!j.steps[b].applied);
        let undo = j.undo_commands();
        assert_eq!(undo, vec![vec!["undo-b".to_string()], vec!["undo-a".to_string()]]);
    }

    #[test]
    fn save_and_load_roundtrip_without_leftover_tmp() {
        let path = tmp_file("roundtrip");
        let mut j = Journal::default();
        j.push("dns", vec!["x".into()], vec!["y".into()]);
        j.save(&path).unwrap();
        assert_eq!(Journal::load(&path).unwrap(), j);
        assert!(!path.with_extension("json.tmp").exists());
        Journal::remove(&path);
        assert!(Journal::load(&path).is_none());
    }

    #[test]
    fn dns_restore_uses_dhcp_when_no_static_servers() {
        let cmds = dns_restore_args("Ethernet", &[]);
        assert_eq!(cmds.len(), 1);
        assert_eq!(cmds[0].last().unwrap(), "dhcp");
        assert!(cmds[0].contains(&"name=Ethernet".to_string()));
    }

    #[test]
    fn dns_restore_puts_previous_servers_back_in_order() {
        let cmds = dns_restore_args("Ethernet", &["192.168.1.1".into(), "1.1.1.1".into()]);
        assert_eq!(cmds.len(), 2);
        assert_eq!(cmds[0][6], "static");
        assert_eq!(cmds[0][7], "192.168.1.1");
        assert_eq!(cmds[1][6], "1.1.1.1");
        assert_eq!(cmds[1][7], "index=2");
    }
}
