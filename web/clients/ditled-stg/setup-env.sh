#!/usr/bin/env bash
# Creates the staging .env (600 root) ONCE: fresh PAYLOAD_SECRET, DATABASE_URI for the shared cluster (DB/role
# ditled_stg, password PG_DITLED_STG_PASSWORD from the postgres stack env), EPENYIARAN_* copied from prod .env.
# Prerequisite (P1b A5): bash /opt/infra/postgres/scripts/bootstrap.sh && bash /opt/infra/postgres/scripts/init-roles.sh
# Will not overwrite an existing .env. Run as root: bash /opt/infra/web/clients/ditled-stg/setup-env.sh
# The image tag is NOT in .env: it is pinned in docker-compose.yml (git).
set -euo pipefail
D=/opt/infra/web/clients/ditled-stg
PROD_ENV=/opt/infra/web/clients/ditled/.env
PG_ENV=/opt/infra/postgres/.env
[[ -e "$D/.env" ]] && { echo "$D/.env already exists — not overwritten"; exit 1; }

PW="$(grep -E '^PG_DITLED_STG_PASSWORD=' "$PG_ENV" | head -n1 | cut -d= -f2-)"
[[ ${#PW} -ge 32 && "$PW" =~ ^[A-Za-z0-9]+$ ]] \
  || { echo "PG_DITLED_STG_PASSWORD missing/invalid — run bootstrap.sh + init-roles.sh first" >&2; exit 1; }
umask 077
{
  echo "PAYLOAD_SECRET=$(openssl rand -hex 32)"
  echo "DATABASE_URI=postgres://ditled_stg:$PW@postgres:5432/ditled_stg"
  grep -E '^EPENYIARAN_(API_URL|API_KEY)=' "$PROD_ENV" || true
} > "$D/.env"
unset PW
chown root:root "$D/.env"; chmod 600 "$D/.env"
echo "== $D/.env created; keys:"; sed 's/=.*/=…/' "$D/.env"
grep -q '^EPENYIARAN_API_KEY=.' "$D/.env" || echo "NOTE: EPENYIARAN_API_KEY is empty → Penyiaran card shows 'Menunggu integrasi'"
