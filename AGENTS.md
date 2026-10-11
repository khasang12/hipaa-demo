# AGENTS.md

Read this first, then `README.md`. The original spec is `docs/technical-plan.md`, and `architecture.html` is the visual report.

## What this repo is

This is a local Docker Compose demo for a CO5159 course assignment. It shows seven HIPAA Security Rule controls (D1–D7) on synthetic patient data for "MediConnect", a telehealth API. One codebase runs in two modes:

- `before`: insecure. Each demo script ends in `GAP` (exit 1).
- `after`: hardened. Each demo script ends in `PASS` (exit 0).

The presenter (TV4) runs it live in about 7 minutes and captures evidence into `evidence/`.

## First run on a new machine

1. Get the keys. Ask a teammate for the `secrets/` folder and the `.env` file, sent over a private channel (see README "Get the keys"). If nobody can share them, run `make certs keys`. Never commit `secrets/` or `.env`, and never paste their contents into chat, issues or logs.
2. `make up-after`. This rebuilds from empty volumes and seeds the data (about 30 s once images are cached; the first build pulls images).
3. `make summary` should print `7/7 PASS`. `make test` should print 3 `ok` lines.

Prerequisites: Docker with Compose v2, `make`, `bash`, `curl`, `jq`, `openssl`. `oathtool` is optional, for typing TOTP codes by hand. If it is missing, ask the user to run `brew install oath-toolkit` on macOS (it needs their approval), or use `bash -c '. demo/lib.sh; totp rec.lan'`. Ports 8080, 8443 and 8081 must be free on 127.0.0.1.

## Commands

| Command | What it does |
|---|---|
| `make up-before` / `make up-after` | Wipe the volumes, start the stack in that mode, seed. Writes the mode to `.mode`. |
| `make demo-dN MODE=<mode>` | Run demo N (1–7). Output goes to `evidence/dN_<mode>.txt`. `MODE` must match `.mode`. |
| `make summary` | After mode only. Runs all 7 checks and prints the PASS/FAIL table. |
| `make test` | Unit tests inside the api container. |
| `make reset` | Clean seeded state in the current mode. |
| `make down` | Stop the stack. |

The demo scripts are the integration tests. A script exits 0 only when the control works.

## Where things live

| Control | Main files |
|---|---|
| D1 TLS in transit | `nginx/after.conf`, `db/pg_hba.after.conf`, `compose.after.yml` (uvicorn TLS) |
| D2 encryption at rest | `api/app/crypto.py`, `scripts/seed.py`, `db/Dockerfile` (age) |
| D3 MFA | `keycloak/realm-after.json` (OTP credentials, `otpPolicyCodeReusable`) |
| D4 RBAC | `api/app/auth.py` (`POLICY`, `allowed`), `api/app/main.py` |
| D5 audit | `api/app/audit.py`, `db/init/02_audit.sql` (grants + trigger) |
| D6 log masking | `api/app/logging_filter.py` (allow-list formatter, HMAC `patient_ref`) |
| D7 PITR | `db/postgresql.after.conf`, `demo/d7_restore.sh` |

Shared demo helpers are in `demo/lib.sh`: `token USER`, `totp USER`, `api TOKEN ...`, `psql_su SQL`, `verdict`.

## Rules that are easy to break

- **Synthetic data only.** Never add real patient data. The demo patient is `Tran Thi Demo`, DOB `1985-03-14`, id `00000000-0000-4000-8000-000000000001`. The scripts grep for this name, so keep it ASCII.
- **Both modes share one codebase and one seed.** Mode differences belong in `compose.<mode>.yml` or behind `app.AFTER`, never in a fork of the code.
- **Switching mode wipes the DB.** The PHI columns are `text`/`date` in before mode and `bytea` in after mode (`db/init/01_schema.sql` reads `PHI_TEXT`/`PHI_DATE`).
- **Never regenerate `secrets/master.key` on a stack that has data.** Old ciphertext becomes unreadable. `gen-keys.sh` already refuses to overwrite it.
- **Every realm user needs `default-roles-mediconnect` in `realmRoles`.** Listing roles explicitly skips Keycloak's defaults. Without them, the browser account page spins forever, because its API returns 401.
- **The demo password and TOTP seeds are committed on purpose.** They live in `keycloak/realm-*.json` and `demo/lib.sh`. Real secrets do not.
- **Keep the scripts compatible with macOS bash 3.2.** No associative arrays, no `mapfile`.
- **The sniffer uses `network_mode: service:api`.** If you recreate `api`, recreate `sniffer` with it (`docker compose up -d api sniffer`).
- **Keep it small.** The spec targets under 1,500 lines of app code, and it is about 770 now. Add a feature only when a demo needs it.

## Verifying a change

1. `make up-after && make summary`: expect `7/7 PASS`.
2. `make test`: expect 3 `ok` lines.
3. `make up-before`, then run `make demo-dN MODE=before` for N = 1…7: every demo should end with `GAP`.
4. Before committing: `git status` must not list `secrets/`, `.env` or `.mode`. Run `git grep -n "BEGIN .*PRIVATE KEY"` and expect no output.

## Troubleshooting

- `No space left on device` during `initdb`: the Docker disk is full. `docker builder prune` frees build cache. Ask the owner before you prune anything else.
- Docker Desktop window is open but `docker info` hangs: run `docker desktop restart`.
- D3 after fails at the TOTP step: the host clock is off by more than 30 s.
- A script says "Stack is running in 'X' mode": run `make up-<mode>` or pass the matching `MODE`.
