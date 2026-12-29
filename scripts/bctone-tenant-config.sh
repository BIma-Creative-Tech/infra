#!/usr/bin/env bash
# Konfigurasi tenant BCTOne self-serve (job `bctone_tenant_config`, ADR 0019 #3/#4). IDEMPOTEN.
#
#   scripts/bctone-tenant-config.sh <slug> <prod|demo|staging> --plan <bctone-free|bctone-umkm|bctone-bisnis>
#       [--pack <fnb|retail|jasa|bengkel|distribusi|manufaktur|kecantikan|lainnya|hotel|rental|perkebunan|laundry|logistik>]
#       [--addon payroll ...] [--non-pkp] [--lang <id_ID|en_US>] [--limit <metric>=<int> ...] [--disable] [--dry-run]
#
# Prasyarat: DB <slug>_<env> sudah ada (job odoo_db_provision) dan submodule addons/shared pool memuat
# sh_bct_tenant_agent >= 19.0.1.1.0. Slug `platform` ditolak (exit 3).
# Langkah:
#  1. install sh_bct_tenant_agent (one-off --stop-after-init) bila belum (menarik `account`); --disable tidak meng-install.
#     --pack: modul paket industri ikut di-install (daftar per pack di `case "$PACK"` di bawah; semua + l10n_id,
#     hanya modul Odoo CE yang ada di image pool). Modul yang sudah ter-install tidak disentuh (tanpa -u).
#     Juga modul tampilan UI_MODULES (bctone_brand, bctone_chatter_bottom) bila ada di image pool, dengan atau tanpa
#     --pack; tanpa modul itu dilewati dengan log.
#     Paket juga memasang modul produk BCTOne (BCTONE_FINANCE + vertikal: fnb→bctone_fnb, retail→bctone_retail,
#     jasa→bctone_helpdesk, …; lihat BCTONE_VERTICAL) bila image punya /opt/odoo/addons/bctone; DB dengan
#     custom_accounting_* → blocker.
#     --addon payroll: modul katalog "Penggajian" (bctone_payroll + PPh 21/BPJS + lembur absensi + cuti; di pack
#     perkebunan juga upah borongan). --non-pkp: bctone_l10n_id_pkp + company utama "Tidak Kena PPN" (vat_disabled);
#     satu arah — tanpa --non-pkp status PKP tidak disentuh (kembali ke PKP = manual oleh konsultan).
#  2. kunci HMAC per tenant = HMAC-SHA256(master, "bctone-usage:<slug>") (sama dengan control-plane
#     src/lib/usage-ingest.ts tenantUsageKey). Master: /etc/infra-jobs/bctone-usage-<instance>.secret (600 root, di luar
#     git; nilai sama dengan USAGE_INGEST_SECRET CP instance itu). Ditulis ke <pool>/secrets/oidc/bct-usage.<db>
#     (0440 root:$ODOO_GID, hex tanpa newline) — dir yang sudah di-mount ro sebagai $SH_OIDC_SECRET_DIR. --disable
#     menghapus file kunci.
#  3. ICP lewat odoo shell: sh_bct_tenant_agent.enabled (1|0), tenant_slug, endpoint, plan, limit.<metric> (metrik tanpa
#     --limit = dikosongkan = tanpa batas) + signal_changes().
#     Company utama Indonesia dengan chart selain `id` (account ter-install sebelum l10n_id → generic_coa) dimuat ulang
#     dengan chart `id` (IDR) selama belum ada data akuntansi; sudah ada jurnal → PERINGATAN, tidak diubah.
#     Bahasa (owner 2026-12-29): tenant Indonesia (l10n_id + company utama ID) → id_ID diaktifkan + default partner/user
#     baru; user internal yang ada dipindah ke id_ID HANYA saat id_ID baru diaktifkan (rerun tidak menimpa pilihan user
#     di Preferences). --lang en_US = bahasa tidak disentuh (mis. DB demo Apps Store yang harus berbahasa Inggris).
# Kunci TIDAK pernah dicetak. Output baris terakhir:
#   RESULT db=<db> mode=<enabled|disabled> changed=<n> [blockers=<n>]
set -euo pipefail
LIB="$(dirname "${BASH_SOURCE[0]}")/lib"
# shellcheck source=lib/odoo-pools.sh
source "$LIB/odoo-pools.sh"
# shellcheck source=lib/odoo-exec.sh
source "$LIB/odoo-exec.sh"
PLATFORM_SLUG=platform
MODULE=sh_bct_tenant_agent
MIN_MODULE=19.0.1.1.0
# Tampilan BCTOne (logo login, favicon, judul, footer email; default Indonesia/IDR/Asia/Jakarta) — platform addons
# odoo-addons-athera, owner 2026-12-20: hanya tenant BCTOne baru (skrip ini), tidak di tenant lama.
BRAND_MODULE=bctone_brand
# Modul tampilan untuk semua tenant BCTOne baru: <dir addons di image>/<modul>. owner 2026-12-23: chatter di bawah form
# (odoo-addons-bctone, dari athera_chatter_bottom), sama dengan ERP prod (Expomedia, bct, demo).
UI_MODULES=("platform/${BRAND_MODULE}" "bctone/bctone_chatter_bottom")
METRICS=(users devices outlets trx_per_month omzet_per_month ai_prompts_per_day)
refuse() { echo "ERROR: DITOLAK: $*" >&2; exit 3; }

usage() {
  echo "pemakaian: $0 <slug> <prod|demo|staging> --plan <bctone-free|bctone-umkm|bctone-bisnis> [--pack <pack>] [--addon payroll ...] [--non-pkp] [--lang id_ID|en_US] [--limit m=n ...] [--disable] [--dry-run]" >&2
  exit 2
}
[[ $EUID -eq 0 ]] || die "harus root"
[[ $# -ge 2 ]] || usage
validate_slug_env "$1" "$2"; shift 2
[[ "$SLUG" != "$PLATFORM_SLUG" ]] || refuse "slug ${PLATFORM_SLUG} bukan tenant BCTOne"
PLAN=""; ENABLE=1; PACK=""; NON_PKP=0; LANG_CODE=id_ID
ADDONS=()
declare -A LIMIT=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --plan) [[ $# -ge 2 ]] || usage; PLAN="$2"; shift 2 ;;
    --pack) [[ $# -ge 2 ]] || usage; PACK="$2"; shift 2 ;;
    --addon)
      [[ $# -ge 2 ]] || usage
      case "$2" in payroll) ;; *) die "--addon harus payroll" ;; esac
      [[ " ${ADDONS[*]} " != *" $2 "* ]] || die "--addon $2 duplikat"
      ADDONS+=("$2"); shift 2 ;;
    --non-pkp) NON_PKP=1; shift ;;
    --lang) [[ $# -ge 2 ]] || usage; LANG_CODE="$2"; shift 2 ;;
    --limit)
      [[ $# -ge 2 ]] || usage
      [[ "$2" =~ ^([a-z_]{1,32})=(0|[1-9][0-9]{0,11})$ ]] || die "--limit harus <metric>=<int>"
      m="${BASH_REMATCH[1]}"; v="${BASH_REMATCH[2]}"
      [[ " ${METRICS[*]} " == *" $m "* ]] || die "metrik tidak dikenal: $m"
      [[ -z "${LIMIT[$m]:-}" ]] || die "--limit $m duplikat"
      LIMIT[$m]="$v"; shift 2 ;;
    --disable) ENABLE=0; shift ;;
    --dry-run) DRY=1; shift ;;
    *) usage ;;
  esac
done
case "$PLAN" in bctone-free|bctone-umkm|bctone-bisnis) ;; *) die "--plan harus bctone-free|bctone-umkm|bctone-bisnis" ;; esac
case "$LANG_CODE" in id_ID|en_US) ;; *) die "--lang harus id_ID|en_US" ;; esac
case "$PACK" in
  "") PACK_MODULES=() ;;
  fnb) PACK_MODULES=(l10n_id point_of_sale pos_restaurant stock) ;;
  retail) PACK_MODULES=(l10n_id point_of_sale stock sale_management purchase) ;;
  jasa) PACK_MODULES=(l10n_id sale_management project hr_timesheet sale_timesheet crm) ;;
  bengkel) PACK_MODULES=(l10n_id point_of_sale stock repair sale_management purchase) ;;
  distribusi) PACK_MODULES=(l10n_id stock sale_management purchase crm) ;;
  manufaktur) PACK_MODULES=(l10n_id mrp stock sale_management purchase) ;;
  kecantikan) PACK_MODULES=(l10n_id point_of_sale stock) ;;
  lainnya) PACK_MODULES=(l10n_id sale_management project) ;;
  # owner 2026-12-22: 5 pack vertikal dari modul Athera (odoo-addons-bctone 73ec0d4)
  hotel) PACK_MODULES=(l10n_id sale_management point_of_sale pos_restaurant stock) ;;
  rental) PACK_MODULES=(l10n_id sale_management stock) ;;
  perkebunan) PACK_MODULES=(l10n_id stock sale_management purchase hr) ;;
  laundry) PACK_MODULES=(l10n_id point_of_sale sale_management stock) ;;
  logistik) PACK_MODULES=(l10n_id stock sale_management purchase) ;;
  *) die "--pack harus fnb|retail|jasa|bengkel|distribusi|manufaktur|kecantikan|lainnya|hotel|rental|perkebunan|laundry|logistik" ;;
esac
# Modul produk BCTOne (odoo-addons-bctone, /opt/odoo/addons/bctone di image) — owner 2026-12-20: semua paket memakai
# stack keuangan BCTOne (app Keuangan, Akuntansi, Aset, Anggaran + laporan, follow-up, deferred, PPh Final) + modul
# vertikal paket. Tidak pernah di DB yang memakai custom_accounting_* (keduanya menyusun ulang menu Akuntansi).
BCTONE_FINANCE=(bctone_finance bctone_accounting bctone_finance_reports bctone_accounting_reports bctone_l10n_id_reports
  bctone_account_followup bctone_asset bctone_account_deferred bctone_budget bctone_l10n_id_pph_final)
case "$PACK" in
  fnb) BCTONE_VERTICAL=(bctone_fnb) ;;
  retail) BCTONE_VERTICAL=(bctone_retail) ;;
  jasa) BCTONE_VERTICAL=(bctone_helpdesk) ;;
  # owner 2026-12-22: scan barcode gudang di pack dengan stok besar; 5 pack vertikal baru
  hotel) BCTONE_VERTICAL=(bctone_fnb bctone_hotel bctone_hotel_pos) ;;
  rental) BCTONE_VERTICAL=(bctone_sale_recurring bctone_rental bctone_rental_recurring bctone_rental_fleet) ;;
  perkebunan) BCTONE_VERTICAL=(bctone_plantation) ;;
  laundry) BCTONE_VERTICAL=(bctone_laundry) ;;
  logistik) BCTONE_VERTICAL=(bctone_3pl bctone_stock_barcode) ;;
  *) BCTONE_VERTICAL=() ;;
esac
case "$PACK" in retail|distribusi|manufaktur) BCTONE_VERTICAL+=(bctone_stock_barcode) ;; esac
# Add-on katalog (control-plane MODULES): modul bctone_* tambahan, lepas dari pack.
BCTONE_ADDON=()
for a in "${ADDONS[@]}"; do
  case "$a" in
    payroll)
      BCTONE_ADDON+=(bctone_payroll bctone_l10n_id_payroll bctone_payroll_attendance bctone_payroll_holidays)
      [[ "$PACK" != perkebunan ]] || BCTONE_ADDON+=(bctone_plantation_payroll) ;;
  esac
done
PKP_MODULE=bctone_l10n_id_pkp
[[ $NON_PKP -eq 0 ]] || BCTONE_ADDON+=("$PKP_MODULE")
[[ -z "$PACK" || $ENABLE -eq 1 ]] || die "--pack tidak berlaku dengan --disable"
[[ ${#ADDONS[@]} -eq 0 && $NON_PKP -eq 0 || $ENABLE -eq 1 ]] || die "--addon/--non-pkp tidak berlaku dengan --disable"
case "$TENANT_ENV" in
  staging) INSTANCE=staging; ENDPOINT="https://cp.staging.${PLATFORM_DOMAIN}/api/bctone/usage" ;;
  *) INSTANCE=prod; ENDPOINT="https://cp.${PLATFORM_DOMAIN}/api/bctone/usage" ;;
esac
MASTER_FILE="/etc/infra-jobs/bctone-usage-${INSTANCE}.secret"
KEY_FILE="$(oidc_secret_dir)/bct-usage.${DB_NAME}"
log "plan=${PLAN} enable=${ENABLE} mode=$([[ $DRY -eq 1 ]] && echo dry-run || echo apply)"

container_running "$PG_CONTAINER" || die "container $PG_CONTAINER tidak berjalan"
container_running "$POOL_CONTAINER" || die "container $POOL_CONTAINER tidak berjalan"
if [[ $DRY -eq 0 ]]; then
  exec 8>"/run/lock/odoo-provision-${DB_NAME}.lock"
  flock -w 60 8 || die "provisioning ${DB_NAME} sedang berjalan (lock)"
fi
DB_EXISTS=1
if [[ $DRY -eq 1 && -z "$(pgq "SELECT 1 FROM pg_database WHERE datname = '${DB_NAME}'")" ]]; then
  DB_EXISTS=0; block "DB ${DB_NAME} belum ada (job odoo_db_provision)"
else
  require_tenant_db
fi

# ---- 1. modul
module_version() {
  [[ $DB_EXISTS -eq 1 ]] || return 0
  pgq "SELECT coalesce(latest_version, '') FROM ir_module_module WHERE name = '${MODULE}' AND state = 'installed'" "$DB_NAME"
}
# 19 pools mount addons at /mnt/extra-addons, the Odoo 20 image bakes them into /opt/odoo/addons.
avail="$(docker exec "$POOL_CONTAINER" sh -c "test -f /mnt/extra-addons/shared/${MODULE}/__manifest__.py \
  || test -f /opt/odoo/addons/shared/${MODULE}/__manifest__.py && echo yes" || true)"
ver="$(module_version)"
if [[ $ENABLE -eq 1 ]]; then
  if [[ -z "$ver" ]]; then
    if [[ "$avail" != yes ]]; then
      block "${MODULE} tidak ada di addons/shared ${POOL} — naikkan submodule dulu (docs/03-operations/odoo.md)"
    elif change "install ${MODULE} (one-off --stop-after-init)"; then
      odoo_cli -i "$MODULE" --stop-after-init --log-level=warn
      ver="$(module_version)"
      [[ -n "$ver" ]] || die "${MODULE} gagal di-install"
    fi
  fi
  # modul tampilan (brand, chatter bawah): install sekali bila ada di image pool; image lama tanpa modul → dilewati
  for ui in "${UI_MODULES[@]}"; do
    ui_mod="${ui#*/}"
    ui_state="$([[ $DB_EXISTS -eq 1 ]] && pgq "SELECT state FROM ir_module_module WHERE name = '${ui_mod}'" "$DB_NAME" || true)"
    [[ "$ui_state" != installed ]] || continue
    ui_avail="$(docker exec "$POOL_CONTAINER" sh -c "test -f /opt/odoo/addons/${ui}/__manifest__.py && echo yes" || true)"
    if [[ "$ui_avail" != yes ]]; then
      log "LEWATI: ${ui_mod} tidak ada di image ${POOL} (naikkan odoo-image dulu)"
    elif change "install ${ui_mod} (one-off --stop-after-init)"; then
      odoo_cli -i "$ui_mod" --stop-after-init --log-level=warn
      [[ "$(pgq "SELECT state FROM ir_module_module WHERE name = '${ui_mod}'" "$DB_NAME")" == installed ]] \
        || die "${ui_mod} gagal di-install"
    fi
  done
  # modul BCTOne paket: hanya bila image punya /opt/odoo/addons/bctone; DB dengan custom_accounting_* → blocker
  if [[ ${#PACK_MODULES[@]} -gt 0 ]]; then
    if docker exec "$POOL_CONTAINER" test -d /opt/odoo/addons/bctone; then
      legacy="$([[ $DB_EXISTS -eq 1 ]] && pgq "SELECT string_agg(name, ',') FROM ir_module_module WHERE state = 'installed' AND name LIKE 'custom\_accounting%'" "$DB_NAME" || true)"
      if [[ -n "$legacy" ]]; then
        block "DB memakai ${legacy}: modul keuangan BCTOne tidak dipasang (bentrok menu Akuntansi)"
      else
        PACK_MODULES+=("${BCTONE_FINANCE[@]}" "${BCTONE_VERTICAL[@]}")
      fi
    else
      log "LEWATI: modul bctone_* tidak ada di image ${POOL} (naikkan odoo-image dulu)"
    fi
  fi
  # add-on katalog (--addon/--non-pkp): diminta eksplisit → modul tidak ada di image = blocker
  if [[ ${#BCTONE_ADDON[@]} -gt 0 ]]; then
    for m in "${BCTONE_ADDON[@]}"; do
      if docker exec "$POOL_CONTAINER" test -f "/opt/odoo/addons/bctone/${m}/__manifest__.py"; then
        PACK_MODULES+=("$m")
      else
        block "${m} tidak ada di image ${POOL} (naikkan odoo-image dulu)"
      fi
    done
  fi
  # paket industri: hanya modul yang belum ter-install (tidak pernah -u otomatis)
  if [[ ${#PACK_MODULES[@]} -gt 0 ]]; then
    missing=()
    for m in "${PACK_MODULES[@]}"; do
      st="$([[ $DB_EXISTS -eq 1 ]] && pgq "SELECT state FROM ir_module_module WHERE name = '${m}'" "$DB_NAME" || true)"
      [[ "$st" == installed ]] || missing+=("$m")
    done
    if [[ ${#missing[@]} -gt 0 ]]; then
      csv="$(IFS=,; echo "${missing[*]}")"
      if change "install pack ${PACK:--}$([[ ${#ADDONS[@]} -gt 0 || $NON_PKP -eq 1 ]] && echo " + add-on"): ${csv} (one-off --stop-after-init)"; then
        odoo_cli -i "$csv" --stop-after-init --log-level=warn
        for m in "${missing[@]}"; do
          [[ "$(pgq "SELECT state FROM ir_module_module WHERE name = '${m}'" "$DB_NAME")" == installed ]] || die "modul ${m} gagal di-install"
        done
      fi
    else
      log "pack ${PACK:--}: semua modul sudah ter-install"
    fi
  fi
  if [[ -n "$ver" ]] && ! version_ge "$ver" "$MIN_MODULE"; then
    block "${MODULE} ${ver} < ${MIN_MODULE}: backup DB lalu -u ${MODULE} (skrip tidak meng-upgrade otomatis)"
  fi
fi

# ---- 2. kunci per tenant
file_meta() { stat -c '%a %u:%g' "$1" 2>/dev/null || true; }
if [[ $ENABLE -eq 1 ]]; then
  if [[ ! -f "$MASTER_FILE" || -L "$MASTER_FILE" || "$(file_meta "$MASTER_FILE")" != "600 0:0" ]]; then
    block "master ${MASTER_FILE} tidak ada / bukan 600 root:root (lihat docs/03-operations/bctone.md)"
  else
    KEY_HEX="$(python3 - "$MASTER_FILE" "$SLUG" <<'PY'
import hashlib, hmac, sys
raw = open(sys.argv[1], 'rb').read(4097).rstrip(b'\n')
if not 32 <= len(raw) <= 4096 or any(c < 0x21 or c > 0x7e for c in raw):
    sys.exit('master tidak valid')
print(hmac.new(raw, b'bctone-usage:' + sys.argv[2].encode(), hashlib.sha256).hexdigest())
PY
)" || die "master ${MASTER_FILE} tidak valid (32..4096 karakter ASCII cetak)"
    [[ "$KEY_HEX" =~ ^[0-9a-f]{64}$ ]] || die "kunci turunan tidak valid"
    [[ -d "$(oidc_secret_dir)" ]] || die "$(oidc_secret_dir) tidak ada — jalankan odoo-pool-bootstrap.sh ${POOL}"
    if [[ -f "$KEY_FILE" && ! -L "$KEY_FILE" ]] && cmp -s <(printf '%s' "$KEY_HEX") "$KEY_FILE"; then
      log "file kunci: isi sesuai"
      if [[ "$(file_meta "$KEY_FILE")" != "440 0:${ODOO_GID}" ]]; then
        change "file kunci: mode/owner → 0440 root:${ODOO_GID}" && { chown "root:${ODOO_GID}" "$KEY_FILE"; chmod 0440 "$KEY_FILE"; }
      fi
    elif change "file kunci $(basename "$KEY_FILE"): ditulis (0440 root:${ODOO_GID})"; then
      tmp="$(mktemp "$(oidc_secret_dir)/.bct-usage.XXXXXX")"
      printf '%s' "$KEY_HEX" > "$tmp"; chown "root:${ODOO_GID}" "$tmp"; chmod 0440 "$tmp"; mv -f "$tmp" "$KEY_FILE"
    fi
    unset KEY_HEX
  fi
elif [[ -e "$KEY_FILE" || -L "$KEY_FILE" ]]; then
  change "file kunci $(basename "$KEY_FILE"): dihapus (--disable)" && rm -f "$KEY_FILE"
fi

# ---- 3. ICP (hanya bila modul ter-install; --disable tanpa modul = tidak ada yang dimatikan)
if [[ $BLOCKERS -gt 0 ]]; then
  log "odoo shell TIDAK dijalankan (ada blocker)"
elif [[ -z "$ver" ]]; then
  [[ $ENABLE -eq 0 ]] && log "${MODULE} tidak ter-install — tidak ada yang dinonaktifkan"
  [[ $ENABLE -eq 1 && $DRY -eq 1 ]] && log "PLAN: ICP sh_bct_tenant_agent.* ditulis setelah install"
else
  want="'enabled': '${ENABLE}', 'tenant_slug': '${SLUG}', 'endpoint': '${ENDPOINT}', 'plan': '${PLAN}'"
  for m in "${METRICS[@]}"; do want+=", 'limit.${m}': '${LIMIT[$m]:-}'"; done
  # Semua nilai lolos regex (slug, enum plan, angka, FQDN platform) → aman sebagai literal Python.
  out="$(odoo_cli shell --log-level=warn 2>&1 <<PY
ICP = env['ir.config_parameter'].sudo()
# Odoo 20 removed get_param/set_param (typed get_str/set_str…; values are stored as text either way).
icp_get = ICP.get_param if hasattr(type(ICP), 'get_param') else (lambda k: ICP.get_str(k) or False)
icp_set = ICP.set_param if hasattr(type(ICP), 'set_param') else ICP.set_str
want = {${want}}
dry = ${DRY} == 1
n = 0
for key, value in want.items():
    key = 'sh_bct_tenant_agent.' + key
    cur = icp_get(key) or ''
    if cur != value:
        n += 1
        print('CFG_CHANGE %s: %s -> %s' % (key, cur or '-', value or '-'))
        if not dry:
            icp_set(key, value)
# Chart akun Indonesia: sh_bct_tenant_agent menarik `account` sebelum l10n_id pack → company dapat generic_coa (kadang
# USD). Setelah l10n_id ter-install, company utama Indonesia yang belum `id` dimuat ulang dengan chart `id` (IDR) —
# hanya selama Odoo menyatakan belum ada data akuntansi (_existing_accounting); sudah ada jurnal → peringatan saja,
# ganti chart = manual oleh konsultan. Sebelum blok --non-pkp supaya pajak chart baru ikut diatur.
l10n_id = env['ir.module.module'].sudo().search([('name', '=', 'l10n_id'), ('state', '=', 'installed')])
for company in env['res.company'].sudo().search([('parent_id', '=', False)]) if l10n_id else []:
    if company.country_code != 'ID' or company.chart_template == 'id':
        continue
    if company.root_id._existing_accounting():
        print('CFG_WARN company %s: chart %s sudah punya data akuntansi, tidak diganti ke id (manual)' % (company.id, company.chart_template or '-'))
        continue
    n += 1
    print('CFG_CHANGE company %s: chart %s/%s -> id/IDR' % (company.id, company.chart_template or '-', company.currency_id.name))
    if not dry:
        env['account.chart.template'].sudo().try_loading('id', company=company, install_demo=False)
# Pricelist ikut mata uang company: pricelist Default dibuat saat company masih USD (sebelum chart id) dan tidak ikut
# berganti → order baru tetap USD. Hanya company utama Indonesia ber-IDR, hanya pricelist yang belum dipakai order
# (sale/POS); sudah dipakai → peringatan, perbaikan manual. Pricelist tanpa company hanya bila tenant 1 company.
if 'product.pricelist' in env and l10n_id:
    roots = env['res.company'].sudo().search([('parent_id', '=', False)])
    for company in roots:
        if company.country_code != 'ID' or company.currency_id.name != 'IDR':
            continue
        dom = [('currency_id', '!=', company.currency_id.id), ('company_id', 'in', [company.id] + ([False] if len(roots) == 1 else []))]
        for pl in env['product.pricelist'].sudo().with_context(active_test=False).search(dom):
            used = sum(env[m].sudo().search_count([('pricelist_id', '=', pl.id)]) for m in ('sale.order', 'pos.order') if m in env)
            if used:
                print('CFG_WARN pricelist %s (%s): %s, dipakai %d order, tidak diganti ke %s (manual)' % (pl.id, pl.name, pl.currency_id.name, used, company.currency_id.name))
                continue
            n += 1
            print('CFG_CHANGE company %s: pricelist %s (%s) %s -> %s' % (company.id, pl.id, pl.name, pl.currency_id.name, company.currency_id.name))
            if not dry:
                pl.currency_id = company.currency_id
# Bahasa: tenant Indonesia → id_ID aktif (terjemahan modul ter-install dimuat) dan jadi default partner/user baru
# (ir.default res.partner.lang). User internal yang ada dipindah ke id_ID hanya saat id_ID BARU diaktifkan di run ini,
# jadi user yang kemudian memilih bahasa lain di Preferences tidak ditimpa saat rerun. --lang en_US: dilewati.
roots_id = env['res.company'].sudo().search([('parent_id', '=', False)]).filtered(lambda c: c.country_code == 'ID') if l10n_id else []
if '${LANG_CODE}' == 'id_ID' and roots_id:
    Lang = env['res.lang'].sudo().with_context(active_test=False)
    lang = Lang.search([('code', '=', 'id_ID')], limit=1)
    if lang and not lang.active:
        n += 1
        print('CFG_CHANGE lang: id_ID diaktifkan, user internal -> id_ID')
        if not dry:
            env['base.language.install'].sudo().create({'lang_ids': [(6, 0, lang.ids)]}).lang_install()
            env['res.users'].sudo().search([('share', '=', False)]).write({'lang': 'id_ID'})
    elif not lang:
        print('CFG_WARN lang: id_ID tidak ada di res.lang')
    Default = env['ir.default'].sudo()
    if lang and Default._get('res.partner', 'lang') != 'id_ID':
        n += 1
        print('CFG_CHANGE lang: default partner/user baru -> id_ID')
        if not dry:
            Default.set('res.partner', 'lang', 'id_ID')
# --non-pkp: company utama Indonesia → "Tidak Kena PPN" (vat_disabled). Hanya setelah bctone_l10n_id_pkp
# ter-install: tanpa modul itu CE mematikan SEMUA pajak penjualan (termasuk PBJT). Satu arah, tidak pernah dibalik.
if ${NON_PKP} == 1:
    pkp = env['ir.module.module'].sudo().search([('name', '=', '${PKP_MODULE}'), ('state', '=', 'installed')])
    if not pkp:
        print('CFG_PLAN company: Tidak Kena PPN setelah install ${PKP_MODULE}')
    for company in env['res.company'].sudo().search([('parent_id', '=', False)]) if pkp else []:
        if company.country_code == 'ID' and company.vat_disabled_available and not company.vat_disabled:
            n += 1
            print('CFG_CHANGE company %s: PKP -> Tidak Kena PPN' % company.id)
            if not dry:
                company.vat_disabled = True
if dry or not n:
    env.cr.rollback()
else:
    env.cr.commit()
    getattr(env.registry, 'signal_changes', lambda: None)()  # Odoo 19; 20 signals on commit
print('CFG_RESULT changed=%d' % n)
PY
)" || { echo "$out" | tail -n 30 >&2; die "odoo shell gagal"; }
  { grep '^CFG_PLAN ' <<<"$out" || true; } | sed 's/^CFG_PLAN /PLAN: /' | while IFS= read -r line; do log "$line"; done
  { grep '^CFG_WARN ' <<<"$out" || true; } | sed 's/^CFG_WARN /PERINGATAN: /' | while IFS= read -r line; do log "$line"; done
  { grep '^CFG_CHANGE ' <<<"$out" || true; } | sed "s/^CFG_CHANGE \(company\|lang\)/\1/; s/^CFG_CHANGE /ICP /" | while IFS= read -r line; do
    if [[ $DRY -eq 1 ]]; then log "PLAN: ${line}"; else log "UBAH: ${line}"; fi
  done
  n="$(sed -n 's/^CFG_RESULT changed=\([0-9]*\)$/\1/p' <<<"$out" | tail -n1)"
  [[ "$n" =~ ^[0-9]+$ ]] || { echo "$out" | tail -n 30 >&2; die "output odoo shell tidak dikenali"; }
  CHANGED=$((CHANGED + n))
fi

extra=""; [[ $DRY -eq 1 ]] && extra=" blockers=${BLOCKERS}"
echo "RESULT db=${DB_NAME} mode=$([[ $ENABLE -eq 1 ]] && echo enabled || echo disabled) changed=${CHANGED}${extra}"
