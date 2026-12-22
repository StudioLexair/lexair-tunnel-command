//! Servidor MCP minimo (transporte stdio: JSON-RPC 2.0, un mensaje por linea).
//! SOLO LECTURA: ninguna herramienta cambia rutas, proxies, servicios ni archivos del sistema.
//! Las pruebas de red son de loopback (127.0.0.1).
use crate::discover::discover;
use crate::plan::{windows_route_commands, windows_teardown_commands, TunnelPlan};
use crate::probe::{socks5_method_probe, Socks5Result};
use crate::settings::{validate_local, Endpoint, Settings};
use serde_json::{json, Value};
use std::net::Ipv4Addr;

pub const PROTOCOL_VERSION: &str = "2024-11-05";

/// Procesa una linea de entrada. Devuelve la respuesta JSON, o None si es una notificacion.
pub fn handle_line(line: &str) -> Option<String> {
    let msg: Value = match serde_json::from_str(line) {
        Ok(v) => v,
        Err(_) => return Some(error_resp(Value::Null, -32700, "JSON no valido")),
    };
    // Sin "id" es una notificacion: no lleva respuesta.
    let id = msg.get("id").cloned()?;
    let method = msg.get("method").and_then(Value::as_str).unwrap_or("");
    let params = msg.get("params").cloned().unwrap_or(json!({}));
    let result = match method {
        "initialize" => Ok(json!({
            "protocolVersion": PROTOCOL_VERSION,
            "capabilities": { "tools": {} },
            "serverInfo": { "name": "ltc", "version": env!("CARGO_PKG_VERSION") }
        })),
        "ping" => Ok(json!({})),
        "tools/list" => Ok(json!({ "tools": tools() })),
        "tools/call" => Ok(call(&params)),
        other => Err((-32601, format!("metodo no soportado: {other}"))),
    };
    Some(match result {
        Ok(r) => json!({ "jsonrpc": "2.0", "id": id, "result": r }).to_string(),
        Err((code, m)) => error_resp(id, code, &m),
    })
}

fn error_resp(id: Value, code: i64, message: &str) -> String {
    json!({ "jsonrpc": "2.0", "id": id, "error": { "code": code, "message": message } }).to_string()
}

fn tools() -> Value {
    json!([
        { "name": "ltc_status", "description": "Estado de LTC: version, motor de tunel y garantias. Solo lectura.",
          "inputSchema": { "type": "object", "properties": {} } },
        { "name": "ltc_discover", "description": "Busca procesos de Psiphon, puertos SOCKS5 locales, adaptadores de red y ruta por defecto. Solo lectura.",
          "inputSchema": { "type": "object", "properties": {} } },
        { "name": "ltc_probe_socks", "description": "Comprueba si un puerto de 127.0.0.1 responde como SOCKS5 (handshake). No envia trafico de apps.",
          "inputSchema": { "type": "object", "properties": { "port": { "type": "integer", "minimum": 1, "maximum": 65535 } }, "required": ["port"] } },
        { "name": "ltc_plan_tunnel", "description": "Muestra los comandos de ruta y DNS que usaria el tunel. NO ejecuta nada.",
          "inputSchema": { "type": "object", "properties": {
              "adapter_name": { "type": "string" }, "adapter_ip": { "type": "string" },
              "physical_gateway": { "type": "string" }, "psiphon_port": { "type": "integer" },
              "dns": { "type": "array", "items": { "type": "string" } } },
            "required": ["adapter_name", "adapter_ip", "physical_gateway"] } }
    ])
}

/// Resultado de una herramienta: texto para el agente y marca de error.
fn tool_result(text: String, is_error: bool) -> Value {
    json!({ "content": [{ "type": "text", "text": text }], "isError": is_error })
}

fn call(params: &Value) -> Value {
    let args = params.get("arguments").cloned().unwrap_or(json!({}));
    match params.get("name").and_then(Value::as_str).unwrap_or("") {
        "ltc_status" => tool_result(status_text(), false),
        "ltc_discover" => match serde_json::to_string_pretty(&discover(&Settings::default())) {
            Ok(t) => tool_result(t, false),
            Err(e) => tool_result(format!("error: {e}"), true),
        },
        "ltc_probe_socks" => probe_tool(&args),
        "ltc_plan_tunnel" => plan_tool(&args),
        other => tool_result(format!("herramienta desconocida: {other}"), true),
    }
}

fn status_text() -> String {
    json!({
        "version": env!("CARGO_PKG_VERSION"),
        "engine": "pendiente",
        "tunnel_active": false,
        "mode": "solo lectura",
        "notes": [
            "El motor Wintun aun no existe: ninguna herramienta cambia rutas ni DNS.",
            "Un SOCKS5 que responde no demuestra que el equipo este tunelizado."
        ]
    })
    .to_string()
}

fn probe_tool(args: &Value) -> Value {
    let port = match args.get("port").and_then(Value::as_u64).and_then(|p| u16::try_from(p).ok()) {
        Some(p) => p,
        None => return tool_result("port debe ser un entero entre 1 y 65535".into(), true),
    };
    let ep = Endpoint::loopback(port);
    if let Err(e) = validate_local(&ep) {
        return tool_result(e, true);
    }
    let r = match socks5_method_probe(&ep.host, ep.port, 1500) {
        Socks5Result::Socks5Ok => "SOCKS5 correcto",
        Socks5Result::AuthRequired => "exige autenticacion",
        Socks5Result::NotSocks => "responde, pero no es SOCKS5",
        Socks5Result::Unreachable => "sin respuesta",
    };
    tool_result(json!({ "addr": ep.addr(), "result": r }).to_string(), false)
}

fn plan_tool(args: &Value) -> Value {
    let s = |k: &str| args.get(k).and_then(Value::as_str).unwrap_or("").to_string();
    let name = s("adapter_name");
    let name_ok = !name.is_empty()
        && name.len() <= 64
        && name.chars().all(|c| c.is_alphanumeric() || " -_()".contains(c));
    if !name_ok {
        return tool_result("adapter_name: solo letras, numeros, espacios y -_() (max. 64)".into(), true);
    }
    let ip = |k: &str| s(k).parse::<Ipv4Addr>().ok().map(|a| a.to_string());
    let (Some(adapter_ip), Some(gateway)) = (ip("adapter_ip"), ip("physical_gateway")) else {
        return tool_result("adapter_ip y physical_gateway deben ser IPv4 validas".into(), true);
    };
    let dns: Vec<String> = args
        .get("dns")
        .and_then(Value::as_array)
        .map(|a| a.iter().filter_map(|v| v.as_str()?.parse::<Ipv4Addr>().ok().map(|x| x.to_string())).collect())
        .unwrap_or_default();
    let port = args.get("psiphon_port").and_then(Value::as_u64).and_then(|p| u16::try_from(p).ok()).unwrap_or(1086);
    let plan = TunnelPlan {
        adapter_name: name,
        adapter_ip,
        physical_gateway: gateway,
        psiphon_socks: Endpoint::loopback(port),
        dns,
    };
    let mut text = String::from("NO EJECUTADO. Comandos previstos (Windows, administrador):\n");
    for c in windows_route_commands(&plan) {
        text.push_str(&format!("  {c}\n"));
    }
    text.push_str("Deshacer:\n");
    for c in windows_teardown_commands(&plan) {
        text.push_str(&format!("  {c}\n"));
    }
    tool_result(text, false)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn call_tool(name: &str, args: Value) -> Value {
        let req = json!({"jsonrpc":"2.0","id":9,"method":"tools/call","params":{"name":name,"arguments":args}});
        let resp: Value = serde_json::from_str(&handle_line(&req.to_string()).unwrap()).unwrap();
        resp["result"].clone()
    }

    #[test]
    fn initialize_announces_tools_capability() {
        let r = handle_line(r#"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}"#).unwrap();
        let v: Value = serde_json::from_str(&r).unwrap();
        assert_eq!(v["id"], 1);
        assert_eq!(v["result"]["protocolVersion"], PROTOCOL_VERSION);
        assert!(v["result"]["capabilities"]["tools"].is_object());
    }

    #[test]
    fn notifications_have_no_response() {
        assert!(handle_line(r#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#).is_none());
    }

    #[test]
    fn unknown_method_and_bad_json_return_errors() {
        let v: Value = serde_json::from_str(&handle_line(r#"{"jsonrpc":"2.0","id":2,"method":"x/y"}"#).unwrap()).unwrap();
        assert_eq!(v["error"]["code"], -32601);
        let p: Value = serde_json::from_str(&handle_line("no json").unwrap()).unwrap();
        assert_eq!(p["error"]["code"], -32700);
    }

    #[test]
    fn tools_list_has_four_read_only_tools() {
        let v: Value = serde_json::from_str(&handle_line(r#"{"jsonrpc":"2.0","id":3,"method":"tools/list"}"#).unwrap()).unwrap();
        let names: Vec<&str> = v["result"]["tools"].as_array().unwrap().iter().map(|t| t["name"].as_str().unwrap()).collect();
        assert_eq!(names, vec!["ltc_status", "ltc_discover", "ltc_probe_socks", "ltc_plan_tunnel"]);
    }

    #[test]
    fn status_never_claims_tunnel_active() {
        let r = call_tool("ltc_status", json!({}));
        let text = r["content"][0]["text"].as_str().unwrap();
        assert!(text.contains("\"tunnel_active\":false"));
        assert_eq!(r["isError"], false);
    }

    #[test]
    fn probe_rejects_port_zero_and_bad_types() {
        assert_eq!(call_tool("ltc_probe_socks", json!({"port": 0}))["isError"], true);
        assert_eq!(call_tool("ltc_probe_socks", json!({"port": 70000}))["isError"], true);
        assert_eq!(call_tool("ltc_probe_socks", json!({}))["isError"], true);
    }

    #[test]
    fn plan_is_text_only_and_validates_input() {
        let ok = call_tool("ltc_plan_tunnel", json!({
            "adapter_name": "LTC Tunnel", "adapter_ip": "10.8.0.2", "physical_gateway": "192.168.1.1", "dns": ["10.8.0.1"] }));
        let text = ok["content"][0]["text"].as_str().unwrap();
        assert!(text.starts_with("NO EJECUTADO"));
        assert!(text.contains("route add 0.0.0.0 mask 128.0.0.0 10.8.0.2"));
        let bad_ip = call_tool("ltc_plan_tunnel", json!({"adapter_name":"x","adapter_ip":"10.8.0.2; rm","physical_gateway":"1.1.1.1"}));
        assert_eq!(bad_ip["isError"], true);
        let bad_name = call_tool("ltc_plan_tunnel", json!({"adapter_name":"a&b","adapter_ip":"10.0.0.2","physical_gateway":"1.1.1.1"}));
        assert_eq!(bad_name["isError"], true);
    }
}
