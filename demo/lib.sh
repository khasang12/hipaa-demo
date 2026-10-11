# Sourced by every demo script. Works with macOS bash 3.2.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

RUNNING=$(cat .mode 2>/dev/null) || { echo "Stack is not up. Run: make up-before (or make up-after)"; exit 2; }
MODE=${MODE:-$RUNNING}
[ "$MODE" = "$RUNNING" ] || { echo "Stack is running in '$RUNNING' mode. Run: make up-$MODE"; exit 2; }
export COMPOSE_FILE="compose.yml:compose.$MODE.yml"
set -a; . ./.env; set +a

PID=00000000-0000-4000-8000-000000000001
NAME="Tran Thi Demo"
DOB=1985-03-14
PASSWORD='Summer2026!'   # demo-only credential, shared by the three synthetic staff users
KC=http://localhost:8081
TOKEN_URL=$KC/realms/mediconnect/protocol/openid-connect/token

if [ "$MODE" = after ]; then
  API=https://localhost:8443; CURL=(curl -s --cacert secrets/ca.crt)
else
  API=http://localhost:8080; CURL=(curl -s)
fi

RED=$'\033[1;41;97m'; GREEN=$'\033[1;42;30m'; BOLD=$'\033[1m'; DIM=$'\033[2m'; RESET=$'\033[0m'

banner() {
  local color=$RED; [ "$MODE" = after ] && color=$GREEN
  printf '\n%s %s %s  %s%s%s\n' "$color" "$(echo "$MODE" | tr a-z A-Z)" "$RESET" "$BOLD" "$1" "$RESET"
}
say() { printf '\n%s> %s%s\n' "$BOLD" "$*" "$RESET"; }

# Demo-only TOTP seeds; must match keycloak/realm-after.json.
otp_secret() {
  case $1 in
    dr.minh) echo demo-otp-dr-minh-2026 ;;
    rec.lan) echo demo-otp-rec-lan-2026 ;;
    admin.hoa) echo demo-otp-admin-hoa-2026 ;;
  esac
}

# RFC 6238 code; same as: oathtool --totp "$(printf %s "$secret" | xxd -p)"
totp() {
  docker compose exec -T api python -c '
import hmac, hashlib, struct, sys, time
m = hmac.new(sys.argv[1].encode(), struct.pack(">Q", int(time.time()) // 30), hashlib.sha1).digest()
o = m[-1] & 15
print("%06d" % ((struct.unpack(">I", m[o:o + 4])[0] & 0x7fffffff) % 1000000))' "$(otp_secret "$1")"
}

# token_response USER [TOTP]
token_response() {
  curl -s "$TOKEN_URL" -d grant_type=password -d client_id=mediconnect-api -d "username=$1" \
    --data-urlencode "password=$PASSWORD" ${2:+-d "totp=$2"}
}

# token USER -> access token (adds a TOTP code in after mode)
token() {
  local code=""
  [ "$MODE" = after ] && code=$(totp "$1")
  token_response "$1" "$code" | jq -r '.access_token // empty'
}

# api TOKEN CURL_ARGS...
api() { "${CURL[@]}" -H "Authorization: Bearer $1" "${@:2}"; }

psql_su() { docker compose exec -T db psql -U postgres -d mediconnect -tAc "$1"; }

# verdict CONTROL_OK MESSAGE ; exit 0 when the control works, 1 when the gap is present
verdict() {
  if [ "$1" = 1 ]; then
    printf '\n%s PASS %s %s\n' "$GREEN" "$RESET" "$2"; exit 0
  fi
  local label=FAIL; [ "$MODE" = before ] && label=GAP
  printf '\n%s %s %s %s\n' "$RED" "$label" "$RESET" "$2"; exit 1
}
