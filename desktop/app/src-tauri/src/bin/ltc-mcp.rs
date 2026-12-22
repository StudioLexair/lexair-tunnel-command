//! Servidor MCP de LTC por stdio para agentes (Claude Code y otros). Solo lectura.
//! Uso: ltc-mcp   (lee JSON-RPC por stdin, responde por stdout). No abre puertos de red.
//! La logica esta en ltc_core::mcp; este archivo solo conecta la entrada y la salida.
use std::io::{self, BufRead, Write};

fn main() {
    let stdin = io::stdin();
    let mut out = io::stdout().lock();
    for line in stdin.lock().lines() {
        let Ok(line) = line else { break };
        if line.trim().is_empty() {
            continue;
        }
        if let Some(resp) = ltc_core::mcp::handle_line(&line) {
            if writeln!(out, "{resp}").and_then(|_| out.flush()).is_err() {
                break;
            }
        }
    }
}
