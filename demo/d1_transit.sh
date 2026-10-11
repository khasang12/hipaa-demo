#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"
banner "D1 Encryption in transit (C3, 45 CFR 164.312(e)(1), (e)(2)(ii))"

T=$(token dr.minh)
CAP=evidence/d1_capture_$MODE.txt
mkdir -p evidence

say "tcpdump on the internal network (nginx->api :8000, api->db :5432)"
# The sniffed bearer token is redacted so evidence files are safe to commit; the header itself still shows in clear.
docker compose exec -T sniffer timeout 6 tcpdump -l -i any -A -s0 'tcp port 8000 or tcp port 5432' 2>/dev/null |
  LC_ALL=C sed -E 's/(Bearer )[A-Za-z0-9._-]+/\1<redacted-jwt>/g' >"$CAP" &
sleep 2
say "Doctor opens patient record and notes via $API"
api "$T" "$API/patients/$PID" >/dev/null
api "$T" "$API/patients/$PID/notes" >/dev/null
wait

hits=$(grep -a -c "$NAME" "$CAP")
say "Capture ($(wc -l <"$CAP" | tr -d ' ') lines, saved to $CAP). Readable PHI:"
grep -a -o ".\{0,30\}$NAME.\{0,50\}\|.\{0,15\}diagnosis.\{0,45\}" "$CAP" | head -4
[ "$hits" = 0 ] && echo "${DIM}(none - payload is TLS records only)${RESET}"

if [ "$MODE" = after ]; then
  say "Plain HTTP on :8080 is redirected"
  curl -s -o /dev/null -w 'HTTP %{http_code} -> %{redirect_url}\n' http://localhost:8080/healthz
  say "TLS 1.1 is refused by nginx"
  curl -s -o /dev/null --tls-max 1.1 --cacert secrets/ca.crt "$API/healthz" && echo "accepted" || echo "handshake refused"
fi
say "DB connection with sslmode=disable"
docker compose exec -T -e PGPASSWORD="$APP_DB_PASSWORD" db \
  psql "host=db user=app dbname=mediconnect sslmode=disable" -tAc "select 'connected without TLS'" 2>&1 | head -2

say "grep -c '$NAME' capture = $hits"
[ "$hits" = 0 ] && ok=1 || ok=0
verdict $ok "PHI on the wire: $hits matches"
