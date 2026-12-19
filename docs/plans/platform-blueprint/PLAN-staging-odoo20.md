# Staging Odoo 19 → 20 (after P7)

Decided by the owner 2026-12-19. Same method as the prod cutover (`docs/03-operations/odoo20-cutover.md`):
fresh Odoo 20 DB + master-data import, DB names and hosts unchanged. Staging only, no client SLA.

## Current state (2026-12-19)
| DB (Odoo 19, `odoo-staging`) | Host(s) | Use |
|---|---|---|
| `expomedia_staging` (300 MB) | `expomedia-erp.staging.bimacreative.tech`, `demo-erp.expomedia.id` (hand-made alias) | UAT/training, last login 18-12, 11 SO / 19 moves |
| `demo_staging` (30 MB) | `demo.staging.bimacreative.tech` | last login 03-10 |
| `bcttest_staging` (56 MB) | none | never logged in |

`odoo20-staging` holds the P5 rehearsal `expomedia20_staging` (`expomedia-erp20.staging.bimacreative.tech`).

## Decisions
- Expomedia: new `expomedia_staging` on Odoo 20 (not re-pointing hosts at `expomedia20_staging`); staging
  transactions are not carried over (no 19→20 data path); the 19 DB stays as `expomedia_staging_v19` + dump.
- Demo staging migrated as well (modules of `demo_staging` available on 20, with demo data, like `demo_demo`).
- `bcttest_staging`: final dump, then drop.

## Steps
| # | Step |
|---|---|
| S0 | `staging/odoo20/odoo.conf` dbfilter `^[a-z0-9_]+_staging$`; recreate `odoo20-staging`; check the dbfilter inside the container. |
| S1 | expomedia: backup DB + filestore → `ODOO_POOL=staging20 scripts/render-client-route.sh expomedia staging` → terminate + rename to `expomedia_staging_v19` → `ODOO_POOL=staging20 scripts/provision-odoo-db.sh expomedia staging` → `-i` modules-pool.txt `--without-demo` → data repo: parity (SOURCE_DB=`_v19`) → run-import → configure_standard → copy users (export from `_v19`) → trust_banks / set_avco / fix_track_inventory → `provision-odoo-sso.sh` → `odoo-tenant-config.sh --tenant-check` → `_v19` owner → postgres → alias `expomedia-staging-alias.yml` → `odoo20-staging-*` → check `mail_mail` before the cron → §10.5 on every staging host. |
| S2 | demo: same pattern for `demo_staging` / `demo.staging.bimacreative.tech` (modules from `_v19`, with demo data). |
| S3 | `bcttest_staging`: dump + drop. |
| S4 | `scripts/lib/odoo-pools.sh`: staging default → `staging20`; stop `odoo-staging`. After ≥ 7 days: drop `*_staging_v19`, `expomedia20_staging` + its route/Keycloak client, volume `odoo_staging_data`. **Done 2026-12-19** (see runbook §Staging). |

Rollback per tenant: rename the 20 DB away, rename `_v19` back, owner → `odoo_staging`, render the route with the
19 pool (`ODOO_POOL=staging`). `odoo-staging` keeps running until S4. No longer possible since the 2026-12-19 cleanup.
