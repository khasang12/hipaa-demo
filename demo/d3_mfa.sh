#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"
banner "D3 MFA (C4, 45 CFR 164.312(d), 164.312(a)(2)(i))"

short='{error, error_description, access_token: (if .access_token then .access_token[0:20] + "..." else null end)}'

say "Attacker logs in as rec.lan with the leaked password only"
pw_resp=$(token_response rec.lan)
echo "$pw_resp" | jq -c "$short"
pw_ok=$(echo "$pw_resp" | jq -r 'if .access_token then 1 else 0 end')

if [ "$MODE" = before ]; then
  verdict $([ "$pw_ok" = 0 ] && echo 1 || echo 0) "password-only login $([ "$pw_ok" = 1 ] && echo succeeded || echo rejected)"
fi

say "Real user adds the TOTP code from the authenticator app"
code=$(totp rec.lan)
echo "totp=$code"
otp_resp=$(token_response rec.lan "$code")
echo "$otp_resp" | jq -c "$short"
otp_ok=$(echo "$otp_resp" | jq -r 'if .access_token then 1 else 0 end')

say "Keycloak login events (LOGIN_ERROR)"
admin=$(curl -s "$KC/realms/master/protocol/openid-connect/token" -d grant_type=password -d client_id=admin-cli \
  -d username=admin --data-urlencode "password=$KC_ADMIN_PASSWORD" | jq -r .access_token)
events=$(curl -s -H "Authorization: Bearer $admin" "$KC/admin/realms/mediconnect/events?type=LOGIN_ERROR&max=3")
echo "$events" | jq -r '.[] | "\(.time / 1000 | todate)  \(.type)  user=\(.details.username)  error=\(.error)  ip=\(.ipAddress)"'
logged=$(echo "$events" | jq 'length')

[ "$pw_ok" = 0 ] && [ "$otp_ok" = 1 ] && [ "$logged" -gt 0 ] && ok=1 || ok=0
verdict $ok "password-only rejected=$([ "$pw_ok" = 0 ] && echo yes || echo no), password+TOTP accepted=$([ "$otp_ok" = 1 ] && echo yes || echo no), failures logged=$logged"
