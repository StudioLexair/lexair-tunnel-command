//! Notificaciones de Windows al terminar comandos largos (catalogo 5.4). Globo de la bandeja, sin dependencias.

/// Script de PowerShell que muestra el globo y se retira solo.
pub fn script(title: &str, body: &str) -> String {
    let t = title.replace('\'', "''");
    let b = body.replace('\'', "''");
    format!(
        "Add-Type -AssemblyName System.Windows.Forms; $n=New-Object System.Windows.Forms.NotifyIcon; \
         $n.Icon=[System.Drawing.SystemIcons]::Information; $n.Visible=$true; \
         $n.ShowBalloonTip(5000,'{t}','{b}',[System.Windows.Forms.ToolTipIcon]::Info); \
         Start-Sleep -Seconds 6; $n.Dispose()"
    )
}

/// Lanza la notificacion en segundo plano. No espera ni bloquea la terminal.
#[cfg(windows)]
pub fn toast(title: &str, body: &str) {
    use std::os::windows::process::CommandExt;
    let _ = std::process::Command::new("powershell.exe")
        .args(["-NoProfile", "-NonInteractive", "-WindowStyle", "Hidden", "-Command", &script(title, body)])
        .creation_flags(0x0800_0000)
        .spawn();
}

#[cfg(not(windows))]
pub fn toast(_title: &str, _body: &str) {}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn script_escapes_quotes() {
        let s = script("GM", "Terminó 'build'");
        assert!(s.contains("Terminó ''build''"));
        assert!(s.contains("ShowBalloonTip(5000,'GM'"));
    }
}
