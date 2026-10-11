#!/usr/bin/env bash
# Field-encryption master key, log HMAC key, backup age keypair and service passwords.
# Never overwrites: a new master key would make existing ciphertext unreadable.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p secrets

[ -f secrets/master.key ] || openssl rand -hex 32 > secrets/master.key
[ -f secrets/log.key ] || openssl rand -hex 32 > secrets/log.key
[ -f .env ] || cat > .env <<EOF
PG_PASSWORD=$(openssl rand -hex 16)
APP_DB_PASSWORD=$(openssl rand -hex 16)
KC_ADMIN_PASSWORD=$(openssl rand -hex 16)
EOF

if [ ! -f secrets/backup.agekey ]; then
  docker compose -f compose.yml build db
  docker run --rm --user "$(id -u):$(id -g)" -v "$PWD/secrets:/out" hipaa-demo-db \
    sh -c 'age-keygen -o /out/backup.agekey 2>/dev/null && age-keygen -y /out/backup.agekey > /out/backup.agekey.pub'
fi
chmod 644 secrets/master.key secrets/log.key
echo "keys written to secrets/ and .env"
