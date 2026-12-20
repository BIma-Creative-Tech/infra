#!/usr/bin/env bash
# Ingest raw data mart (ADR 0016 #1): DB Odoo <slug>_<env> → schema raw_<slug>_<env> di DB `datamart`.
#   datamart/ingest.sh <slug> <env> [<db> <profile>]   (root; dipanggil datamart-refresh.sh)
#   <db> default <slug>_<env>; <profile> default <slug> (direktori datamart/ingest/<profile>; boleh gabungan '+',
#   mis. `_base+_pos` untuk
#   tenant BCTOne fnb/retail yang ditemukan otomatis dari control-plane). Slug boleh '-' (slug control-plane); nama
#   schema memakai '_' (raw_<slug_>_<env>), kolom client_slug di mart tetap slug asli (dbt union_tenants).
# Setiap tabel = datamart/ingest/<profile>/<tabel>.sql (SELECT eksplisit) + DDL di _ddl.sql.
# COPY TO STDOUT dari DB sumber (psql superuser via peer di container postgres, seperti backup.sh), lalu
# SATU transaksi di datamart: CREATE SCHEMA/TABLE IF NOT EXISTS → TRUNCATE → COPY … FROM STDIN (data inline).
# Gagal di tengah = rollback, raw lama tetap. Baris terakhir: RESULT …
set -euo pipefail
umask 077
slug=${1:?pemakaian: ingest.sh <slug> <env> [<db> <profile>]}
env=${2:?pemakaian: ingest.sh <slug> <env> [<db> <profile>]}
src_db=${3:-${slug}_${env}}
profile=${4:-$slug}
[[ "$slug" =~ ^[a-z0-9][a-z0-9_-]{2,29}$ && "$env" =~ ^(prod|demo|staging)$ && "$src_db" =~ ^[a-z0-9_]{3,63}$ \
   && "$profile" =~ ^_?[a-z0-9_]{3,30}(\+_?[a-z0-9_]{3,30}){0,4}$ ]] || { echo "slug/env/db/profile tidak valid" >&2; exit 2; }
here=$(cd "$(dirname "$0")" && pwd)
IFS=+ read -ra profs <<< "$profile"
dirs=(); for p in "${profs[@]}"; do dirs+=("$here/ingest/$p"); done
schema="raw_${slug//-/_}_${env}"
for dir in "${dirs[@]}"; do [[ -f "$dir/_ddl.sql" ]] || { echo "tidak ada $dir/_ddl.sql" >&2; exit 2; }; done

psql_src() { docker exec -i postgres psql -U postgres -d "$src_db" -v ON_ERROR_STOP=1 -X -q "$@"; }
exists=$(docker exec postgres psql -U postgres -XtAc "SELECT 1 FROM pg_database WHERE datname = '$src_db'")
if [[ "$exists" != 1 ]]; then
  echo "RESULT slug=$slug env=$env status=skip reason=no_source_db"
  exit 0
fi

tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT
{
  echo "\\set ON_ERROR_STOP 1"
  echo "SET client_min_messages = warning;"
  echo "BEGIN;"
  echo "CREATE SCHEMA IF NOT EXISTS $schema;"
  for dir in "${dirs[@]}"; do sed "s/{{schema}}/$schema/g" "$dir/_ddl.sql"; done
  for f in $(for dir in "${dirs[@]}"; do ls "$dir"/[a-z]*.sql; done); do
    table=$(basename "$f" .sql)
    query=$(grep -v '^[[:space:]]*--' "$f" | tr '\n' ' ')
    echo "TRUNCATE $schema.$table;"
    # plan 18: `-- optional-table: <tabel>` = tabel milik modul opsional; tidak ada di DB sumber → raw dibiarkan kosong.
    opt=$(sed -n 's/^--[[:space:]]*optional-table:[[:space:]]*\([a-z0-9_]*\).*/\1/p' "$f" | head -1)
    if [[ -n "$opt" && $(psql_src -tAc "SELECT to_regclass('public.$opt') IS NOT NULL") != t ]]; then
      continue
    fi
    echo "COPY $schema.$table FROM STDIN;"
    psql_src -c "COPY ($query) TO STDOUT"
    echo '\.'
  done
  # pemilik raw = superuser (COPY); runner dbt (role datamart) hanya perlu baca
  echo "GRANT USAGE ON SCHEMA $schema TO datamart; GRANT SELECT ON ALL TABLES IN SCHEMA $schema TO datamart;"
  echo "COMMENT ON SCHEMA $schema IS 'ingest $(date -u +%Y-%m-%dT%H:%M:%SZ) dari $src_db';"
  echo "COMMIT;"
} > "$tmp"

docker exec -i postgres psql -U postgres -d datamart -X -q -v ON_ERROR_STOP=1 < "$tmp" >/dev/null
rows=$(docker exec postgres psql -U postgres -d datamart -XtAc \
  "SELECT string_agg(relname || '=' || n_live_tup, ' ' ORDER BY relname) FROM pg_stat_user_tables WHERE schemaname = '$schema'")
echo "RESULT slug=$slug env=$env status=ok schema=$schema bytes=$(stat -c %s "$tmp") $rows"
