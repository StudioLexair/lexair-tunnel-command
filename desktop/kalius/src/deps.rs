//! Herramientas que la consola puede pedir (intérpretes y utilidades). La instalacion siempre pide permiso antes.
//! Solo se usan IDs fijos de winget; nada se descarga por URL libre.

pub struct Dep {
    pub name: &'static str,
    /// Programa que se busca en el PATH.
    pub exe: &'static str,
    /// Identificador exacto en winget.
    pub winget_id: &'static str,
}

pub const DEPS: &[Dep] = &[
    Dep { name: "Git", exe: "git", winget_id: "Git.Git" },
    Dep { name: "Python 3", exe: "python", winget_id: "Python.Python.3.12" },
    Dep { name: "Node.js (LTS)", exe: "node", winget_id: "OpenJS.NodeJS.LTS" },
    Dep { name: "PowerShell 7", exe: "pwsh", winget_id: "Microsoft.PowerShell" },
    Dep { name: "GitHub CLI", exe: "gh", winget_id: "GitHub.cli" },
];

/// Comando exacto que se mostrara al usuario antes de ejecutar nada.
pub fn install_command(dep: &Dep) -> String {
    format!(
        "winget install --id {} --exact --accept-source-agreements --accept-package-agreements",
        dep.winget_id
    )
}

/// Comprueba si el programa existe en el PATH (sin abrir ventanas).
pub fn installed(exe: &str) -> bool {
    #[cfg(windows)]
    let (prog, args) = ("where.exe", [exe]);
    #[cfg(not(windows))]
    let (prog, args) = ("which", [exe]);
    crate::run::capture(prog, &args).map(|(ok, _)| ok).unwrap_or(false)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn ids_are_unique_and_commands_are_fixed() {
        let mut ids: Vec<&str> = DEPS.iter().map(|d| d.winget_id).collect();
        ids.sort();
        ids.dedup();
        assert_eq!(ids.len(), DEPS.len());
        let cmd = install_command(&DEPS[0]);
        assert!(cmd.starts_with("winget install --id Git.Git --exact"));
    }
}
