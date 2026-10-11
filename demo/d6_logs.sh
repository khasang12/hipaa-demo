#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"
banner "D6 PHI in logs (C7, 45 CFR 164.502(b), 164.308(a)(4))"

body="{\"patient_name\": \"$NAME\", \"dob\": \"$DOB\", \"diagnosis\": \"Type 2 diabetes mellitus (E11.9)\"}"
say "Client posts a malformed note (missing 'note' field) that contains PHI"
echo "$body"
api "$(token dr.minh)" -X POST -H 'Content-Type: application/json' -d "$body" -w '  HTTP %{http_code}\n' \
  "$API/patients/$PID/notes"
sleep 1

say "docker compose logs api (last 4 lines)"
docker compose logs --no-log-prefix api | tail -4

hits=$(docker compose logs api | grep -c -e "$NAME" -e "$DOB")
say "grep -c '$NAME|$DOB' api logs = $hits"
[ "$hits" = 0 ] && ok=1 || ok=0
verdict $ok "PHI matches in API logs: $hits"
