# Odoo 19 → 20 cutover per tenant (PLAN P6)

Fresh Odoo 20 DB + master-data import (OpenUpgrade 19→20 not usable, PLAN §3). Rehearsed on
`expomedia20_staging` (P5, 2026-12-18). Pool: `odoo/pool-a20` (`odoo20-pool-a`), same role, subnet and
secrets as `pool-a`; a migrated tenant keeps its DB name and Keycloak client.

## Before the window
1. `odoo/pool-a20/odoo.conf` `dbfilter` lists the tenant DB; `docker compose up -d` in `odoo/pool-a20`.
2. Data repo `odoo-data-expomedia` on the branch with the 20 tooling; `tools/export-users-19.sh <db>` works.

## Window (expomedia ≈ 15 min)
| # | Step | Command |
|---|---|---|
| 1 | backup 19 DB + filestore | `pg_dump -Fc expomedia_prod` → `/opt/infra/backups/odoo/`, tar of `odoo_pool_a_data:/filestore/expomedia_prod` |
| 2 | route to the 20 pool (requests get "no DB" until step 4) | `ODOO_POOL=pool-a20 scripts/render-client-route.sh expomedia prod --host erp.expomedia.id` |
| 3 | rename the 19 DB (kept for rollback) | terminate its backends, `ALTER DATABASE expomedia_prod RENAME TO expomedia_prod_v19` |
| 4 | new DB + modules | `ODOO_POOL=pool-a20 scripts/provision-odoo-db.sh expomedia prod --host erp.expomedia.id`, then `odoo -i <odoo-image tools/modules-pool.txt> --without-demo --stop-after-init` |
| 5 | data | parity (`--set SOURCE_DB=expomedia_prod_v19`) → `run-import.sh` → `configure_standard` → `run-copy-users.sh` (export from `_v19`) → trust_banks / set_avco / fix_track_inventory → parity |
| 6 | SSO + tenant check | `ODOO_POOL=pool-a20 scripts/provision-odoo-sso.sh expomedia prod`, `scripts/odoo-tenant-config.sh expomedia prod --tenant-check strict` |
| 7 | restart pool, checks | `docker restart odoo20-pool-a`; checklist §10.5 (login, SSO, PDF, websocket, mail queue, cron) |

Mail: every `res.users` write containing `login` mails "Security Update" — the 20 tooling only writes changed
login/email; check `mail_mail` before the first cron run.

## Rollback
`ALTER DATABASE expomedia_prod RENAME TO expomedia_prod_v20_failed; ALTER DATABASE expomedia_prod_v19 RENAME TO
expomedia_prod;` then `scripts/render-client-route.sh expomedia prod --host erp.expomedia.id` (pool-a). The 19 pool
never stopped serving bct/demo; the 19 filestore stayed in `odoo_pool_a_data`.

## After ≥ 7 days stable (P7)
Drop `expomedia_prod_v19` (after a final dump), remove `odoo_pool_a_data:/filestore/expomedia_prod`.
