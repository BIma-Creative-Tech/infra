# shellcheck shell=bash
# shellcheck disable=SC2034  # library: variabel di file ini dipakai oleh skrip pemanggil (source), bukan di sini
# Pemetaan pool Odoo (T10) — di-source oleh scripts/odoo-pool-bootstrap.sh,
# scripts/provision-odoo-db.sh, scripts/render-client-route.sh. Satu sumber kebenaran.
#
#   env tenant  → pool      container      role Postgres   domain default
#   prod, demo  → pool-a20  odoo20-pool-a  odoo_pool_a     <slug>.erp.bimacreative.tech (prod)   [Odoo 20]
#                                                          demo: --host wajib (tanpa default)
#   staging     → staging20 odoo20-staging odoo_staging    <slug>.staging.bimacreative.tech       [Odoo 20]
#
# Odoo 19 pools (pool-a / odoo-pool-a, staging / odoo-staging) retired 2026-12-19: containers and 19 DBs removed.
# odoo/pool-a still holds the .env + secrets/oidc that pool-a20 uses.
# Tidak ada secret di file ini.

INFRA_DIR="${INFRA_DIR:-/opt/infra}"
PG_CONTAINER="${PG_CONTAINER:-postgres}"
PG_ENV_FILE="$INFRA_DIR/postgres/.env"
TRAEFIK_CONTAINER="${TRAEFIK_CONTAINER:-traefik}"
TRAEFIK_CLIENTS_DIR="$INFRA_DIR/traefik/dynamic/clients"
PLATFORM_DOMAIN="bimacreative.tech"
ODOO_CONF_IN_CONTAINER="/etc/odoo/odoo.conf"
# uid:gid proses Odoo di image resmi (compose `user: "100:101"`; `docker exec odoo20-staging id` → gid=101(odoo)).
# Di host gid 101 = `messagebus` (tanpa anggota) — hanya dipakai sebagai grup file secret OIDC 0440 (ADR 0008).
ODOO_GID=101

SLUG_RE='^[a-z0-9-]{3,30}$'
ENV_RE='^(prod|demo|staging)$'
# FQDN: label huruf kecil/angka/'-' (tidak diawali/diakhiri '-'), minimal 2 label, total ≤ 253.
FQDN_RE='^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$'

die() { echo "ERROR: $*" >&2; exit 1; }

# pool_for_env <env> → set POOL, POOL_DIR, POOL_CONTAINER, POOL_PGUSER, POOL_PG_VAR, POOL_DOMAIN, POOL_SECRETS_DIR
# PLAN P6 (2026-12-18): prod/demo tenants run on the Odoo 20 pool `pool-a20` (odoo/pool-a20, container odoo20-pool-a),
# which shares role, subnet, domain and secrets (odoo/pool-a/secrets) with the retired 19 pool. Staging (2026-12-19):
# the Odoo 20 pool staging20. The 19 pools were removed 2026-12-19, so ODOO_POOL only accepts pool-a20 / staging20.
pool_for_env() {
  case "$1" in
    prod|demo)
      POOL_DIR="$INFRA_DIR/odoo/pool-a"
      POOL_PGUSER=odoo_pool_a; POOL_PG_VAR=PG_ODOO_POOL_A_PASSWORD
      POOL_DOMAIN="erp.$PLATFORM_DOMAIN"
      POOL_SECRETS_DIR="$POOL_DIR/secrets"
      case "${ODOO_POOL:-pool-a20}" in
        pool-a20) POOL=pool-a20; POOL_DIR="$INFRA_DIR/odoo/pool-a20"; POOL_CONTAINER=odoo20-pool-a ;;
        *) die "ODOO_POOL=${ODOO_POOL} tidak cocok dengan env $1 (pool-a20)" ;;
      esac ;;
    staging)
      POOL_PGUSER=odoo_staging; POOL_PG_VAR=PG_ODOO_STAGING_PASSWORD
      POOL_DOMAIN="staging.$PLATFORM_DOMAIN"
      case "${ODOO_POOL:-staging20}" in
        staging20) POOL=staging20; POOL_DIR="$INFRA_DIR/staging/odoo20"; POOL_CONTAINER=odoo20-staging ;;
        *) die "ODOO_POOL=${ODOO_POOL} tidak cocok dengan env $1 (staging20)" ;;
      esac
      POOL_SECRETS_DIR="$POOL_DIR/secrets" ;;
    *) die "env tidak dikenal: $1" ;;
  esac
}
# pool_by_name <pool-a20|staging20> → sama dengan pool_for_env
pool_by_name() {
  case "$1" in
    staging20) ODOO_POOL=staging20 pool_for_env staging ;;
    pool-a20) ODOO_POOL=pool-a20 pool_for_env prod ;;
    *) die "pool tidak dikenal: $1 (pool-a20|staging20)" ;;
  esac
}

# validate_slug_env <slug> <env> → set SLUG, TENANT_ENV, DB_NAME, ROUTE_NAME
validate_slug_env() {
  [[ "$1" =~ $SLUG_RE ]] || die "slug tidak valid: harus cocok $SLUG_RE"
  [[ "$2" =~ $ENV_RE ]] || die "env tidak valid: harus prod|demo|staging"
  SLUG="$1"; TENANT_ENV="$2"
  # '-' → '_' (injektif: slug tidak boleh memuat '_'; env selalu komponen terakhir).
  DB_NAME="${SLUG//-/_}_${TENANT_ENV}"
  [[ "$DB_NAME" =~ ^[a-z0-9_]{1,63}$ ]] || die "nama DB hasil tidak valid"
  ROUTE_NAME="odoo-${SLUG}-${TENANT_ENV}"
  pool_for_env "$TENANT_ENV"
}

# default_host → hostname default tenant (dipakai bila --host tidak diberikan).
# env demo TIDAK punya default: pola `<slug>-demo.erp…` bisa bentrok dengan slug lain
# (`acme` demo vs `acme-demo` prod) → control plane wajib memberi --host eksplisit.
default_host() {
  case "$TENANT_ENV" in
    prod|staging) echo "${SLUG}.${POOL_DOMAIN}" ;;
    demo) die "env demo butuh --host <fqdn> eksplisit" ;;
  esac
}

validate_host() {
  [[ ${#1} -le 253 && "$1" =~ $FQDN_RE ]] || die "hostname tidak valid: $1"
}

# Direktori secret client OIDC per DB (plan 04, ADR 0008 #4): host <pool>/secrets/oidc (0750 root:$ODOO_GID)
# di-mount ro ke container sebagai $SH_OIDC_SECRET_DIR (compose). File: <db>, 0440 root:$ODOO_GID, tanpa newline.
oidc_secret_dir() { echo "$POOL_SECRETS_DIR/oidc"; }

# Nama file secret password admin tenant (600 root, di luar git).
tenant_secret_file() { echo "$POOL_SECRETS_DIR/tenants/${DB_NAME}.admin-password"; }

container_running() {
  [[ "$(docker inspect -f '{{.State.Running}}' "$1" 2>/dev/null)" == "true" ]]
}
