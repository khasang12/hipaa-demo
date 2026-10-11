#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"
banner "D7 Backup and point-in-time restore (C9, 45 CFR 164.308(a)(7)(ii)(A)-(B), (D))"

if [ "$MODE" = before ]; then
  say "Is WAL archived? Is there any backup?"
  psql_su "SHOW archive_mode" | xargs echo "archive_mode ="
  docker compose exec -T db sh -c 'echo "files in /backups/wal: $(ls /backups/wal | wc -l)"'
  verdict 0 "no WAL archive and no base backup: a 'DELETE FROM clinical_notes' would be permanent"
fi

say "Base backup (pg_basebackup -> /backups/base)"
docker compose exec -T db sh -c 'rm -rf /backups/base && pg_basebackup -U postgres -D /backups/base -X stream && du -sh /backups/base'

before=$(psql_su "SELECT count(*) FROM clinical_notes")
T0=$(psql_su "SELECT now()")
echo "clinical_notes rows = $before, T0 = $T0"
sleep 1

say "Incident: DELETE FROM clinical_notes"
psql_su "DELETE FROM clinical_notes" | xargs echo
psql_su "SELECT count(*) FROM clinical_notes" | xargs echo "rows now ="
seg=$(psql_su "SELECT pg_walfile_name(pg_switch_wal())")
until [ "$(psql_su "SELECT coalesce(last_archived_wal >= '$seg', false) FROM pg_stat_archiver")" = t ]; do sleep 0.5; done

say "Restore base backup + replay WAL until T0"
start=$(date +%s)
docker compose stop db >/dev/null 2>&1
docker compose run --rm --no-deps -T --entrypoint sh db -c "
  rm -rf \"\$PGDATA\"/* && cp -a /backups/base/. \"\$PGDATA\"/ &&
  printf \"restore_command = 'cp /backups/wal/%%f %%p'\nrecovery_target_time = '$T0'\nrecovery_target_action = 'promote'\n\" >> \"\$PGDATA/postgresql.auto.conf\" &&
  touch \"\$PGDATA/recovery.signal\" && chown -R postgres:postgres \"\$PGDATA\"" >/dev/null 2>&1
docker compose start db >/dev/null 2>&1
until [ "$(psql_su "SELECT pg_is_in_recovery()" 2>/dev/null)" = f ]; do sleep 1; done
rto=$(( $(date +%s) - start ))

after=$(psql_su "SELECT count(*) FROM clinical_notes")
echo "clinical_notes rows after restore = $after"
echo "RTO measured: ${rto}s"
echo "RPO: data up to T0 ($T0) recovered"

[ "$after" = "$before" ] && ok=1 || ok=0
verdict $ok "rows before delete=$before, after restore=$after"
