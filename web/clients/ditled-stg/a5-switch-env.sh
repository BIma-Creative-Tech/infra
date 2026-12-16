#!/usr/bin/env bash
# P1b A5 (2026-12-17) — langkah OWNER (Claude tidak boleh menyentuh berkas env). Jalankan sekali sebagai root:
#   bash /opt/infra/web/clients/ditled-stg/a5-switch-env.sh
# 1. postgres/scripts/bootstrap.sh  → PG_DITLED_STG_PASSWORD (acak) di env stack postgres + network db-ditled-stg
# 2. postgres/scripts/init-roles.sh → role + DB ditled_stg di cluster shared (idempoten; role lain tidak berubah)
# 3. env ditled-stg: DATABASE_URI → postgres://ditled_stg:<pw>@postgres:5432/ditled_stg
#    POSTGRES_PASSWORD (DB container lama) DIBIARKAN untuk rollback.
# Tidak ada nilai rahasia yang dicetak. Container belum diubah: yang berjalan tetap memakai DB lama sampai deploy.
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "harus root" >&2; exit 1; }
PG=/opt/infra/postgres
STG=/opt/infra/web/clients/ditled-stg
PG_ENV="$PG/.env"
STG_ENV="$STG/.env"

bash "$PG/scripts/bootstrap.sh"
bash "$PG/scripts/init-roles.sh" | grep -E "ditled_stg" || { echo "init-roles: ditled_stg tidak dibuat" >&2; exit 1; }

pw="$(grep -E '^PG_DITLED_STG_PASSWORD=' "$PG_ENV" | head -n1 | cut -d= -f2-)"
[[ ${#pw} -ge 32 ]] || { echo "PG_DITLED_STG_PASSWORD tidak ada/terlalu pendek" >&2; exit 1; }
[[ "$pw" =~ ^[A-Za-z0-9]+$ ]] || { echo "password berisi karakter non-alfanumerik (perlu URL-encode) — berhenti" >&2; exit 1; }
[[ -f "$STG_ENV" ]] || { echo "$STG_ENV tidak ada" >&2; exit 1; }

umask 077
tmp="$(mktemp "$STG/.env.tmp.XXXXXX")"
grep -vE '^DATABASE_URI=' "$STG_ENV" > "$tmp" || true
printf 'DATABASE_URI=postgres://ditled_stg:%s@postgres:5432/ditled_stg\n' "$pw" >> "$tmp"
unset pw
chown root:root "$tmp"
chmod 600 "$tmp"
mv -f "$tmp" "$STG_ENV"

echo "== kunci di $STG_ENV:"
sed 's/=.*/=…/' "$STG_ENV"
if grep -q '@postgres:5432/ditled_stg$' "$STG_ENV"; then
  echo "OK: DATABASE_URI menunjuk cluster shared (ditled_stg)"
else
  echo "GAGAL: DATABASE_URI tidak berubah" >&2; exit 1
fi
