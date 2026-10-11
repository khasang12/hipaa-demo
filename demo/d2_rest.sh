#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"
banner "D2 Encryption at rest (C2, 45 CFR 164.312(a)(2)(iv))"

psql_su "CHECKPOINT" >/dev/null   # flush shared buffers so the data files hold current rows

say "grep -r -a '$NAME' /var/lib/postgresql/data/base"
docker compose exec -T db sh -c "grep -r -a -o -h '.\{0,10\}$NAME.\{0,20\}' /var/lib/postgresql/data/base | head -3"
data_hits=$(docker compose exec -T db sh -c "grep -r -a -l '$NAME' /var/lib/postgresql/data/base | wc -l" | tr -d ' ')
echo "files containing the name: $data_hits"

say "Stored value of patients.full_name"
psql_su "SELECT left(full_name::text, 60) FROM patients WHERE id = '$PID'"

if [ "$MODE" = after ]; then
  say "pg_dump | age -r <recipient> > /backups/dump.sql.age"
  docker compose exec -T db sh -c 'pg_dump -U postgres mediconnect | age -r "$(cat /secrets/backup.agekey.pub)" > /backups/dump.sql.age && ls -l /backups/dump.sql.age'
  dump_hits=$(docker compose exec -T db sh -c "grep -a -c '$NAME' /backups/dump.sql.age" | tr -d ' ')
  say "Decrypt with the private key: dump is intact"
  docker compose exec -T db sh -c 'age -d -i /secrets/backup.agekey /backups/dump.sql.age | grep -c "^COPY public\." | xargs echo "tables in decrypted dump:"'
else
  say "pg_dump > /backups/dump.sql"
  docker compose exec -T db sh -c 'pg_dump -U postgres mediconnect > /backups/dump.sql && ls -l /backups/dump.sql'
  dump_hits=$(docker compose exec -T db sh -c "grep -a -c '$NAME' /backups/dump.sql" | tr -d ' ')
fi
echo "grep -c '$NAME' backup = $dump_hits"

say "Authorized read through the API (admin)"
got=$(api "$(token admin.hoa)" "$API/patients/$PID" | jq -r .full_name)
echo "full_name = $got"

[ "$data_hits" = 0 ] && [ "$dump_hits" = 0 ] && [ "$got" = "$NAME" ] && ok=1 || ok=0
verdict $ok "plaintext matches: data files=$data_hits, backup=$dump_hits; API returns '$got'"
