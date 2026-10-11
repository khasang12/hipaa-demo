#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"
banner "D5 Audit log (C6, 45 CFR 164.312(b))"

since=$(psql_su "SELECT to_char(now() AT TIME ZONE 'utc', 'YYYY-MM-DD\"T\"HH24:MI:SS\"Z\"')")

say "dr.minh reads patient notes"
api "$(token dr.minh)" -o /dev/null -w 'HTTP %{http_code}\n' "$API/patients/$PID/notes"
say "rec.lan tries to read patient notes"
api "$(token rec.lan)" -o /dev/null -w 'HTTP %{http_code}\n' "$API/patients/$PID/notes"

say "admin.hoa: who accessed patient $PID since $since?"
rows=$(api "$(token admin.hoa)" "$API/audit?patient_id=$PID&since=$since")
echo "$rows" | jq -r '(["AT", "ACTOR", "ROLE", "ACTION", "RESULT", "IP"] | @tsv),
  (.[] | [.at[0:19], .actor, .actor_role, .action, .result, .source_ip] | @tsv)' | column -t -s $'\t'
count=$(echo "$rows" | jq 'length')
denied=$(echo "$rows" | jq '[.[] | select(.result == "denied")] | length')
echo "rows=$count denied=$denied"

if [ "$MODE" = before ]; then
  verdict 0 "no audit trail: 'who viewed patient X?' cannot be answered ($count rows)"
fi

say "Tamper attempt as the application role"
docker compose exec -T -e PGPASSWORD="$APP_DB_PASSWORD" db \
  psql -h db -U app -d mediconnect -c "UPDATE audit_log SET result = 'allowed' WHERE result = 'denied'" 2>&1
app_blocked=$?
say "Tamper attempt as the DB superuser"
psql_su "DELETE FROM audit_log" 2>&1
su_blocked=$?

[ "$count" -ge 2 ] && [ "$denied" -ge 1 ] && [ "$app_blocked" != 0 ] && [ "$su_blocked" != 0 ] && ok=1 || ok=0
verdict $ok "rows=$count (denied=$denied), tamper blocked: app=$([ $app_blocked != 0 ] && echo yes || echo no) superuser=$([ $su_blocked != 0 ] && echo yes || echo no)"
