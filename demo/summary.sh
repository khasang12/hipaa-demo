#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"
[ "$MODE" = after ] || { echo "summary checks the hardened stack. Run: make up-after"; exit 2; }
mkdir -p evidence

# D7 last: it restarts the database.
checks=(
  "ePHI encrypted in transit|d1_transit|D1 grep = 0"
  "ePHI encrypted at rest|d2_rest|D2 grep = 0"
  "MFA enforced|d3_mfa|D3 password-only rejected"
  "Minimum necessary|d4_rbac|D4 receptionist /notes = 403"
  "Access audited|d5_audit|D5 rows >= 2, tamper blocked"
  "No PHI in logs|d6_logs|D6 grep = 0"
  "Restore works|d7_restore|D7 row count equal"
)

printf '| %-26s | %-30s | %-6s |\n|%s|%s|%s|\n' Criterion Check Result ------------------------------------------------------------ --------
pass=0
for c in "${checks[@]}"; do
  IFS='|' read -r crit script check <<<"$c"
  if bash "demo/$script.sh" >"evidence/summary_$script.txt" 2>&1; then res=PASS; pass=$((pass + 1)); else res=FAIL; fi
  printf '| %-26s | %-30s | %-6s |\n' "$crit" "$check" "$res"
done
echo
echo "$pass/${#checks[@]} PASS (per-check output in evidence/summary_*.txt)"
[ "$pass" = "${#checks[@]}" ]
