//! Catalogo de comandos (2.3, curado a mano): que hace cada comando y sus opciones mas usadas.
//! Tambien explica una linea (2.8) sin ejecutarla. Datos fijos, sin red.

pub struct Cmd {
    pub name: &'static str,
    pub what: &'static str,
    pub flags: &'static [(&'static str, &'static str)],
}

pub const CATALOG: &[Cmd] = &[
    Cmd { name: "git", what: "control de versiones", flags: &[
        ("status", "estado de los cambios del repositorio"),
        ("add", "prepara archivos para el siguiente commit"),
        ("commit", "guarda los cambios preparados (-m para el mensaje)"),
        ("-m", "mensaje del commit"),
        ("push", "envía los commits al remoto"),
        ("pull", "trae y fusiona cambios del remoto"),
        ("--help", "ayuda del comando"),
    ]},
    Cmd { name: "winget", what: "gestor de paquetes de Windows", flags: &[
        ("install", "instala un paquete (--id para el identificador exacto)"),
        ("upgrade", "actualiza paquetes instalados"),
        ("search", "busca paquetes"),
        ("--id", "identificador exacto del paquete"),
        ("--exact", "coincidencia exacta del identificador"),
        ("--accept-source-agreements", "acepta los términos del origen"),
    ]},
    Cmd { name: "npm", what: "gestor de paquetes de Node.js", flags: &[
        ("install", "instala las dependencias del proyecto"),
        ("run", "ejecuta un script del package.json"),
        ("init", "crea un package.json"),
        ("-g", "instalación global"),
        ("--save-dev", "guarda como dependencia de desarrollo"),
    ]},
    Cmd { name: "pip", what: "gestor de paquetes de Python", flags: &[
        ("install", "instala paquetes de Python"),
        ("freeze", "lista los paquetes instalados"),
        ("-r", "instala desde un archivo de requisitos"),
    ]},
    Cmd { name: "docker", what: "contenedores", flags: &[
        ("run", "crea y arranca un contenedor"),
        ("ps", "lista contenedores"),
        ("build", "construye una imagen"),
        ("-d", "ejecuta en segundo plano"),
        ("-it", "terminal interactiva"),
    ]},
    Cmd { name: "wsl", what: "Linux dentro de Windows", flags: &[
        ("--list", "lista las distribuciones instaladas"),
        ("-d", "elige la distribución"),
        ("--shutdown", "apaga todas las distribuciones"),
    ]},
    Cmd { name: "ping", what: "comprueba si un equipo responde", flags: &[
        ("-n", "número de envíos"),
        ("-t", "envía sin parar hasta cancelar"),
    ]},
    Cmd { name: "ipconfig", what: "configuración de red", flags: &[
        ("/all", "toda la información de los adaptadores"),
        ("/release", "libera la dirección IP"),
        ("/renew", "pide una nueva dirección IP"),
        ("/flushdns", "vacía la caché DNS"),
    ]},
    Cmd { name: "dir", what: "lista archivos de una carpeta", flags: &[
        ("/b", "solo nombres"),
        ("/s", "incluye subcarpetas"),
        ("/a", "incluye ocultos y de sistema"),
    ]},
    Cmd { name: "tasklist", what: "procesos en ejecución", flags: &[
        ("/fi", "filtra (por ejemplo /fi \"imagename eq chrome.exe\")"),
        ("/v", "información detallada"),
    ]},
    Cmd { name: "taskkill", what: "termina procesos", flags: &[
        ("/pid", "termina el proceso con ese PID"),
        ("/im", "termina por nombre de imagen"),
        ("/f", "fuerza la terminación"),
    ]},
    Cmd { name: "netsh", what: "configuración de red avanzada", flags: &[
        ("winhttp", "proxy del sistema para servicios"),
        ("interface", "interfaces de red"),
        ("advfirewall", "cortafuegos"),
    ]},
];

pub fn find(name: &str) -> Option<&'static Cmd> {
    let lower = name.to_ascii_lowercase();
    CATALOG.iter().find(|c| c.name == lower)
}

/// Descripcion de una opcion de un comando conocido.
pub fn flag_help(name: &str, flag: &str) -> Option<&'static str> {
    let cmd = find(name)?;
    cmd.flags.iter().find(|(f, _)| f.eq_ignore_ascii_case(flag)).map(|(_, d)| *d)
}

/// Explica una linea parte por parte, sin ejecutarla.
pub fn explain(line: &str) -> Vec<String> {
    let mut out = Vec::new();
    let tokens: Vec<&str> = line.split_whitespace().collect();
    let Some(&first) = tokens.first() else { return out };
    match find(first) {
        Some(c) => out.push(format!("{first}: {}", c.what)),
        None => out.push(format!("{first}: no está en el catálogo (se ejecutará tal cual)")),
    }
    for (i, t) in tokens.iter().enumerate().skip(1) {
        let text = match *t {
            "|" => "tubería: pasa la salida de este comando al siguiente".to_string(),
            ">" => "redirige la salida a un archivo (lo sobrescribe)".to_string(),
            ">>" => "redirige la salida y la añade al final del archivo".to_string(),
            "2>&1" => "envía los errores a la misma salida".to_string(),
            "2>" => "redirige los errores a un archivo".to_string(),
            "&&" => "ejecuta lo siguiente solo si este comando tiene éxito".to_string(),
            "&" => "ejecuta lo siguiente aunque este falle".to_string(),
            tok if tok.starts_with('-') || tok.starts_with('/') => match flag_help(first, tok) {
                Some(d) => format!("{tok}: {d}"),
                None => format!("{tok}: opción (sin descripción en el catálogo)"),
            },
            tok if i == 1 => match find(first).and_then(|c| c.flags.iter().find(|(f, _)| *f == tok)) {
                Some((_, d)) => format!("{tok}: {d}"),
                None => format!("{tok}: argumento"),
            },
            tok => format!("{tok}: argumento"),
        };
        out.push(text);
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn finds_and_describes_flags() {
        assert_eq!(flag_help("GIT", "-m"), Some("mensaje del commit"));
        assert_eq!(flag_help("ipconfig", "/ALL"), Some("toda la información de los adaptadores"));
        assert_eq!(flag_help("nada", "-x"), None);
    }

    #[test]
    fn explains_pipes_and_flags() {
        let e = explain("git commit -m hola | more");
        assert_eq!(e[0], "git: control de versiones");
        assert!(e.iter().any(|l| l.starts_with("-m: mensaje")));
        assert!(e.iter().any(|l| l.starts_with("tubería")));
    }

    #[test]
    fn explains_unknown_commands_honestly() {
        assert!(explain("xyz --raro")[0].contains("no está en el catálogo"));
        assert!(explain("   ").is_empty());
    }
}
