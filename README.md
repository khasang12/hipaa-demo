# MediConnect HIPAA Demo

This is a local, offline demo of seven HIPAA Security Rule controls on a synthetic telehealth API. Every demo runs twice: once in `before` mode (insecure) and once in `after` mode (hardened). Same schema shape, same seed data.

All data is synthetic (Faker, `synthetic=true`, MRNs `SYN-xxxx`, notes prefixed `SYNTHETIC:`).

Using an AI coding agent? Point it at `AGENTS.md` (Claude Code loads it through `CLAUDE.md`). The original spec is `docs/technical-plan.md`, and the visual overview is `architecture.html`.

## Prerequisites

- Docker Desktop (macOS, Apple Silicon) or Docker Engine with Compose v2 (Linux)
- `make`, `bash`, `curl`, `jq`, `openssl`
- Optional, for typing TOTP codes by hand (D3 browser login): `oathtool`. On macOS install it with `brew install oath-toolkit`; on Debian/Ubuntu use `sudo apt install oathtool`.
- Free ports on 127.0.0.1: 8080, 8443, 8081

## Get the keys

`secrets/` and `.env` are git-ignored. A fresh clone has neither, and the stack will not start without them.

1. **Ask a teammate for the keys bundle.** It contains the `secrets/` folder and the `.env` file. Get it over a private channel (an encrypted DM or a password manager share), never through the repo, email or a public chat. Then copy both into the repo root:
   ```bash
   cp -R /path/to/bundle/secrets /path/to/bundle/.env .
   chmod 600 secrets/ca.key
   ```
   Use the shared bundle on the presenter's laptop. Then the certificates, the age backup key and the passwords match the evidence captured for the report.
2. **If nobody can share it**, generate your own: `make certs keys`. The demos work the same way. Only the key material differs.

To package your keys for a teammate: `tar czf hipaa-keys.tgz secrets .env`. Send the archive privately, then delete your copy.

## Commands

```bash
make certs keys          # only if you did not get the keys bundle: local CA + TLS certs, field key, log key, age backup key, passwords (.env)
make up-before           # or: make up-after   (rebuilds stack from empty volumes and seeds)
make demo-d1 MODE=before # D1..D7; output also saved to evidence/dN_<mode>.txt
make summary             # after mode: PASS/FAIL table (evidence/summary.txt)
make test                # unit tests in the api container (RBAC, masking, crypto)
make reset               # clean seeded state in the current mode
make backup              # base backup (after mode)
make down
```

A typical live run:

```bash
make up-before
for n in 1 2 3 4 5 6 7; do make demo-d$n MODE=before; done
make up-after
for n in 1 2 3 4 5 6 7; do make demo-d$n MODE=after; done
make summary
```

`MODE` must match the running stack. The scripts stop with a hint if it does not.

### Optional: D3 browser login (about 30 s per mode)

After `make demo-d3`, show the same control in a browser:

1. Open http://localhost:8081/realms/mediconnect/account in a private window.
2. Sign in as `rec.lan` with `Summer2026!`.
3. **Before mode:** the account page opens right away, showing "Lan Tran" and the username `rec.lan`. The password alone was enough.
4. **After mode:** Keycloak asks for a one-time code. Generate one and enter it:
   ```bash
   brew install oath-toolkit   # once, if `oathtool` is not found (macOS)
   oathtool --totp "$(printf %s demo-otp-rec-lan-2026 | xxd -p)"
   # no oathtool? use the demo helper (computes the code in the api container):
   bash -c '. demo/lib.sh; totp rec.lan'
   ```
   A wrong code shows "Invalid authenticator code". A valid code opens the account page.

Use a private window or sign out between modes. The browser keeps the Keycloak session cookie, so it could skip the login entirely.

## Demo, challenge and CFR mapping

| Demo | Control | Challenge | 45 CFR | Script |
|---|---|---|---|---|
| D1 | Encryption in transit (TLS) | C3 | §164.312(e)(1), (e)(2)(ii) | `demo/d1_transit.sh` |
| D2 | Encryption at rest | C2 | §164.312(a)(2)(iv) | `demo/d2_rest.sh` |
| D3 | MFA | C4 | §164.312(d), §164.312(a)(2)(i) | `demo/d3_mfa.sh` |
| D4 | RBAC / minimum necessary | C5 | §164.312(a)(1), §164.502(b) | `demo/d4_rbac.sh` |
| D5 | Audit log | C6 | §164.312(b) | `demo/d5_audit.sh` |
| D6 | PHI masking in logs | C7 | §164.502(b), §164.308(a)(4) | `demo/d6_logs.sh` |
| D7 | Backup and point-in-time restore | C9 | §164.308(a)(7)(ii)(A)–(B), (D) | `demo/d7_restore.sh` |

What each mode does:

| Demo | before | after |
|---|---|---|
| D1 | HTTP on :8080, plain HTTP nginx→api, DB `ssl=off`. The sniffer sees the name and diagnosis. | TLS 1.2+ on :8443 with HSTS, :8080 returns 301, TLS nginx→api, DB `hostssl` only. `sslmode=disable` is refused. |
| D2 | Name readable in the PG data files and in `pg_dump`. | AES-256-GCM ciphertext columns. Dump encrypted with `age`. API still decrypts. |
| D3 | Password alone returns a token. | Password alone gives `invalid_grant`. Password + TOTP works. Failures show in Keycloak events. |
| D4 | Receptionist gets notes (200). | Receptionist gets demographics only, `/notes` returns 403. |
| D5 | No audit rows. | Every patient access is logged, including denials. UPDATE/DELETE on `audit_log` is blocked. |
| D6 | Malformed body logged with name, DOB and diagnosis. | JSON allow-list logs: `request_id, path, status, actor, patient_ref` (HMAC). |
| D7 | No WAL archive and no backup. | `pg_basebackup` + WAL archive. Delete all notes, then PITR to T0. Row count matches and RTO is measured. |

## AWS to local mapping

| AWS component | Local stand-in |
|---|---|
| ALB + WAF terminating TLS | `nginx` (`nginx/after.conf`) |
| API on ECS | `api`: FastAPI, Python 3.12 |
| RDS PostgreSQL | `db`: PostgreSQL 16 (+ `age` for backup encryption) |
| KMS | `secrets/master.key`, mounted as a Compose secret and used by `api/app/crypto.py` |
| IAM Identity Center / SSO + MFA | `keycloak` 25, realm `mediconnect` |
| CloudTrail / audit | `audit_log` table, append-only (grants + trigger) |
| RDS PITR / snapshots | WAL archiving + `pg_basebackup` to the `backups` volume |
| Network sniffing point | `sniffer` (netshoot) sharing the api network namespace |

**Encryption at rest:** RDS + KMS encrypts the whole storage volume. This demo encrypts PHI columns in the application instead. That is stricter (DB admins and dumps only see ciphertext), but it is not the same control.

## Seeded identities (demo only)

| User | Role | Password | TOTP seed (after mode) |
|---|---|---|---|
| `dr.minh` | doctor | `Summer2026!` | `demo-otp-dr-minh-2026` |
| `rec.lan` | receptionist | `Summer2026!` (the "leaked password") | `demo-otp-rec-lan-2026` |
| `admin.hoa` | admin | `Summer2026!` | `demo-otp-admin-hoa-2026` |

These credentials are committed on purpose. They exist only in this local demo. To generate a code by hand: `oathtool --totp "$(printf %s demo-otp-rec-lan-2026 | xxd -p)"`.

Real secrets (TLS keys, field key, log key, age key, DB and Keycloak admin passwords) are generated into `secrets/` and `.env`. Both are git-ignored.

Demo patient: `Tran Thi Demo`, DOB `1985-03-14`, id `00000000-0000-4000-8000-000000000001`.

## Known limitations

- Column-level encryption in the API simulates storage encryption with KMS. It is not identical to RDS encryption at rest. The master key encrypts fields directly; there is no per-record data key (envelope).
- Keycloak stands in for the cloud identity provider. The MFA control is the same in principle.
- `otpPolicyCodeReusable=true` lets several demo steps share one TOTP window. Production should keep it `false`.
- The API checks the JWT signature and expiry but not `iss`/`aud`.
- Administrative safeguards (policies, training, BAAs) are not covered. They are documents in the report appendix.
- Single host, no high availability. One TLS certificate is used for every hop.
- D7 uses PITR (not the dump fallback). Restore replaces the DB volume in place.

## Troubleshooting

- **`run make keys`** error from compose: run `make certs keys` first.
- **Port already in use**: free 8080/8443/8081 or stop the other stack (`make down`).
- **D3 after fails with `invalid_grant` on the TOTP step**: the host clock is out of sync. TOTP needs the clock within ±30 s.
- **Stack in the wrong mode**: `make up-after` (or `up-before`). Switching mode wipes and re-seeds the DB, because the PHI column types differ.
- **Anything odd**: `make reset`. Logs: `docker compose logs api db keycloak`.
