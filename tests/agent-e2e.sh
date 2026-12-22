#!/bin/sh
# Prueba de extremo a extremo de la interfaz para agentes (sin preguntas, solo JSON).
# Requiere PowerShell 7 (pwsh) en el PATH o en $PWSH. Ejecutar desde la raiz del repositorio.
# Usa proxies falsos en 127.0.0.1 y una app de prueba. No toca el proxy del sistema ni red real.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PWSH="${PWSH:-pwsh}"
WORK="$(mktemp -d)"
export LTC_HOME="$WORK/home"
HTTP_PORT="${HTTP_PORT:-19087}"
SOCKS_PORT="${SOCKS_PORT:-19086}"
FAIL=0
ok()   { echo "  OK    $1"; }
bad()  { echo "  FALLO $1"; FAIL=$((FAIL+1)); }
ltc()  { "$PWSH" -NoProfile -File "$ROOT/ltc.ps1" "$@"; }
json() { ltc "$@" 2>"$WORK/stderr.txt"; }

cleanup() { kill "$P1" "$P2" 2>/dev/null; rm -rf "$WORK"; }
trap cleanup EXIT

# 1) Proxies falsos (Psiphon simulado)
"$PWSH" -NoProfile -File "$ROOT/tests/FakeProxy.ps1" -Port "$HTTP_PORT" -Mode http-204 -MaxSeconds 240 >/dev/null 2>&1 &
P1=$!
"$PWSH" -NoProfile -File "$ROOT/tests/FakeProxy.ps1" -Port "$SOCKS_PORT" -Mode socks-204 -MaxSeconds 240 >/dev/null 2>&1 &
P2=$!
sleep 6

# 2) App de prueba: registra las variables de proxy que recibe
APP="$WORK/app/fakeapp.sh"; mkdir -p "$WORK/app"
cat > "$APP" <<EOF
#!/bin/sh
printf 'HTTP=%s\nSOCKS=%s\nALL=%s\nNO=%s\n' "\$HTTP_PROXY" "\$ALL_PROXY" "\$ALL_PROXY" "\$NO_PROXY" > "$WORK/app/out.txt"
sleep 2
EOF
chmod +x "$APP"

echo "== Agente: configuracion desde cero"
ltc proxy set-manual --http-proxy "127.0.0.1:$HTTP_PORT" --socks-proxy "127.0.0.1:$SOCKS_PORT" >/dev/null 2>&1 && ok "proxy manual guardado" || bad "set-manual"
ltc proxy set-manual --http-proxy "10.0.0.5:8080" >/dev/null 2>&1; [ $? -eq 2 ] && ok "rechaza proxy fuera de loopback (codigo 2)" || bad "acepto proxy remoto"
ltc apps set-path claude-code "$APP" >/dev/null 2>&1 && ok "ruta de app guardada" || bad "apps set-path"
ltc apps set-path claude-code "$WORK/no-existe.exe" >/dev/null 2>&1; [ $? -eq 2 ] && ok "rechaza ejecutable inexistente" || bad "acepto ejecutable inexistente"
echo "sk-prueba-no-real" | ltc secret set arena-token --stdin >/dev/null 2>"$WORK/secret-err.txt"
if grep -q "sk-prueba-no-real" "$WORK/secret-err.txt" "$WORK/stderr.txt" 2>/dev/null; then bad "el valor del secreto aparece en la salida"; else ok "el secreto no aparece en la salida"; fi

echo "== Agente: comprobacion"
json proxy test --json > "$WORK/test.json"
grep -q '"OK_VERIFIED"' "$WORK/test.json" && ok "proxy HTTP validado (OK_VERIFIED)" || bad "proxy no validado"
json capabilities --json > "$WORK/caps.json"; grep -q '"connect <id>' "$WORK/caps.json" && grep -q '"exitCodes"' "$WORK/caps.json" && ok "capabilities publica el contrato (connect, codigos de salida)" || bad "capabilities"

echo "== Agente: conexion"
json connect claude-code --dry-run --json > "$WORK/dry.json"; rc=$?
[ $rc -eq 0 ] && grep -q '"DRY_RUN"' "$WORK/dry.json" && ok "dry-run correcto (codigo 0, DRY_RUN)" || bad "dry-run (codigo $rc)"
[ -s "$WORK/app/out.txt" ] && bad "dry-run lanzo la app" || ok "dry-run no lanzo la app"

json connect claude-code --json > "$WORK/conn.json"; rc=$?
[ $rc -eq 0 ] && ok "connect devuelve 0" || bad "connect codigo $rc"
grep -q '"LAUNCHED"' "$WORK/conn.json" && ok "estado LAUNCHED" || bad "estado LAUNCHED"
grep -q '"trafficVerified": false' "$WORK/conn.json" && ok "trafficVerified=false (no se afirma tunel)" || bad "trafficVerified"
grep -q '"pid": [0-9]' "$WORK/conn.json" && ok "PID devuelto" || bad "PID"
sleep 3
grep -q "HTTP=http://127.0.0.1:$HTTP_PORT" "$WORK/app/out.txt" 2>/dev/null && ok "la app recibio HTTP_PROXY con el endpoint validado" || bad "la app no recibio HTTP_PROXY"
sed 's/^/        /' "$WORK/app/out.txt" 2>/dev/null | head -4

rm -f "$WORK/app/out.txt"
json connect claude-code --socks --json > "$WORK/socks.json"
grep -q '"LAUNCHED"' "$WORK/socks.json" && ok "connect --socks lanzo con SOCKS5 validado" || bad "connect --socks"
sleep 3
grep -q "SOCKS=socks5h\?://127.0.0.1:$SOCKS_PORT" "$WORK/app/out.txt" 2>/dev/null && ok "la app recibio ALL_PROXY SOCKS5" || bad "ALL_PROXY no coincide con SOCKS5"

echo "== Agente: sin proxy validado (debe negarse)"
ltc proxy clear-manual >/dev/null 2>&1
json connect claude-code --json > "$WORK/neg.json"; rc=$?
[ $rc -eq 4 ] && grep -q '"PROXY_NOT_VERIFIED"' "$WORK/neg.json" && ok "sin proxy: codigo 4 y PROXY_NOT_VERIFIED" || bad "sin proxy deberia negarse (codigo $rc)"

echo "== Agente: salida JSON pura"
for c in "status --json" "doctor --json" "apps list --json" "ai providers --json"; do
  json $c > "$WORK/pure.json"; "$PWSH" -NoProfile -Command "Get-Content -Raw '$WORK/pure.json' | ConvertFrom-Json | Out-Null" 2>/dev/null \
    && ok "stdout es JSON valido: ltc $c" || bad "stdout no es JSON: ltc $c"
done

echo
if [ "$FAIL" -eq 0 ]; then echo "RESULTADO: todas las comprobaciones del agente OK"; exit 0; fi
echo "RESULTADO: $FAIL comprobacion(es) fallida(s)"; exit 1
