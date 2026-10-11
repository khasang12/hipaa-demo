#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"
banner "D4 RBAC / minimum necessary (C5, 45 CFR 164.312(a)(1), 164.502(b))"

DR=$(token dr.minh)
REC=$(token rec.lan)

for who in "dr.minh:$DR" "rec.lan:$REC"; do
  user=${who%%:*}; t=${who#*:}
  say "$user  GET /patients/{id}"
  api "$t" "$API/patients/$PID" | jq -c .
  say "$user  GET /patients/{id}/appointments"
  api "$t" "$API/patients/$PID/appointments" | jq -c 'if type == "array" then "\(length) appointments" else . end'
  say "$user  GET /patients/{id}/notes"
  api "$t" "$API/patients/$PID/notes" | jq -c 'if type == "array" then .[0] | {diagnosis, note} else . end'
done

dr_notes=$(api "$DR" -o /dev/null -w '%{http_code}' "$API/patients/$PID/notes")
rec_notes=$(api "$REC" -o /dev/null -w '%{http_code}' "$API/patients/$PID/notes")
say "notes status: doctor=$dr_notes receptionist=$rec_notes"

[ "$dr_notes" = 200 ] && [ "$rec_notes" = 403 ] && ok=1 || ok=0
verdict $ok "receptionist /notes = $rec_notes"
