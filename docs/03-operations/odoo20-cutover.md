# Odoo 19 → 20 cutover per tenant (PLAN P6)

Fresh Odoo 20 DB + master-data import (OpenUpgrade 19→20 not usable, PLAN §3). Rehearsed on
`expomedia20_staging` (P5, 2026-12-18). Pool: `odoo/pool-a20` (`odoo20-pool-a`), same role, subnet and
secrets as `pool-a`; a migrated tenant keeps its DB name and Keycloak client.

## Before the window
1. `odoo/pool-a20/odoo.conf` `dbfilter` lists the tenant DB, then `docker compose up -d --force-recreate odoo` in
   `odoo/pool-a20` and check `docker exec odoo20-pool-a grep ^dbfilter /etc/odoo/odoo.conf`. `odoo.conf` is a
   single-file bind mount: a git checkout writes a new inode that a running container does not see, and Odoo reads
   the file only at start. A plain `docker compose up -d` leaves the container alone (no compose change).
2. Data repo `odoo-data-expomedia` on the branch with the 20 tooling; `tools/export-users-19.sh <db>` works.

## Window (expomedia ≈ 15 min)
| # | Step | Command |
|---|---|---|
| 1 | backup 19 DB + filestore | `pg_dump -Fc expomedia_prod` → `/opt/infra/backups/odoo/`, tar of `odoo_pool_a_data:/filestore/expomedia_prod` |
| 2 | route to the 20 pool (requests get "no DB" until step 4) | `ODOO_POOL=pool-a20 scripts/render-client-route.sh expomedia prod --host erp.expomedia.id` |
| 3 | rename the 19 DB (kept for rollback) | terminate its backends, `ALTER DATABASE expomedia_prod RENAME TO expomedia_prod_v19` |
| 4 | new DB + modules | `ODOO_POOL=pool-a20 scripts/provision-odoo-db.sh expomedia prod --host erp.expomedia.id`, then `odoo -i <odoo-image tools/modules-pool.txt> --without-demo --stop-after-init` |
| 5 | data | `run-parity.sh <pool> expomedia_prod expomedia_prod_v19` → `run-import.sh` → `configure_standard` → `run-copy-users.sh` (export from `_v19`) → trust_banks / set_avco / fix_track_inventory → parity |
| 6 | SSO + tenant check | `ODOO_POOL=pool-a20 scripts/provision-odoo-sso.sh expomedia prod`, `scripts/odoo-tenant-config.sh expomedia prod --tenant-check strict` |
| 7 | restart pool, checks | `docker compose up -d --force-recreate odoo` in `odoo/pool-a20`; checklist §10.5 (login, SSO, PDF, websocket, mail queue, cron) on **every** host the pool serves, not only the migrated one |

Mail: every `res.users` write containing `login` mails "Security Update" — the 20 tooling only writes changed
login/email; check `mail_mail` before the first cron run.

After step 6: `ALTER DATABASE <db>_v19 OWNER TO postgres` (and any parked attempt). Both pools' cron workers walk every
DB their role owns and would log a pg_hba failure every minute for the renamed DB (pg_hba lets the pool role reach only
`*_prod|*_demo`); this also makes the parked DB unreachable from Odoo.

Never re-create a DB under a name a running pool has already loaded without restarting that pool (cron worker
keeps the old registry/caches) — recreate is a prod container action: the owner runs it or asks Claude explicitly.

Route switch last: never point a host at `odoo20-pool-a` before the running container's `dbfilter` admits its DB.
Otherwise `/web/login` answers 303 → `/web/database/selector`, which the route sends to `deny-sink` (no login).

## Rollback
`ALTER DATABASE expomedia_prod RENAME TO expomedia_prod_v20_failed; ALTER DATABASE expomedia_prod_v19 RENAME TO
expomedia_prod; ALTER DATABASE expomedia_prod OWNER TO odoo_pool_a;` then `scripts/render-client-route.sh expomedia prod --host erp.expomedia.id` (pool-a). The 19 pool
kept its filestore in `odoo_pool_a_data`; bct/demo roll back the same way with their own DB names and hosts.

## expomedia, 2026-12-18 (done)
Window 07:25–08:45 WIB. Backups `/opt/infra/backups/odoo/expomedia_prod-20261218-072458-pre-odoo20-{cutover.dump,filestore.tgz}`.
First attempt parked as `expomedia_prod_v20_try1` (parity could not reach `_v19` → chart loaded after import);
second run clean: id_psak/IDR/Asia/Jakarta, 10 journals, product taxes = 19, 20 users (3 SSO-linked), mail queue 0,
§10.5 OK (login 200, SSO 303 → realm platform, db manager 403, websocket 101, SO PDF, attachments), datamart ok.

## bct + demo, 2026-12-18 (done, with an outage)
Data/route PRs #118–#120 (routes rendered 09:32 WIB). `odoo20-pool-a` had been started at 09:04 with
`dbfilter = ^(expomedia_prod)$`; #118 widened it to `^[a-z0-9_]+_(prod|demo)$` at 09:13 but the container was not
recreated. Result: `bct.erp.bimacreative.tech` and `demo.erp.bimacreative.tech` redirected every login to the denied
DB selector from 09:32 to 23:53 WIB (~14 h); crons kept running (they do not use the HTTP dbfilter). Fixed by
`docker compose up -d --force-recreate odoo`; afterwards all three hosts `/web/login` 200, SSO 303 → realm platform.
Hence the "route switch last" rule and the per-host check in step 7.

## After ≥ 7 days stable (P7)
Drop `expomedia_prod_v19`, `expomedia_prod_v20_try1`, `bct_prod_v19` and `demo_demo_v19` (after a final dump each),
remove their filestores from `odoo_pool_a_data`.

Done 2026-12-19 ~06:15 WIB, owner decision to drop early (day 1 after the bct/demo cutover instead of day 7).
Final dumps (`pg_dump -Fc`, TOC verified) + `odoo_pool_a_data` filestore tarball + `SHA256SUMS` in
`/root/p7-final-20261219/` on the VPS. `expomedia_prod_v20_try1` had `datallowconn = false`; it was allowed only for
the dump and locked again before the drop. Filestores `bct_prod`, `demo_demo`, `expomedia_prod` removed from
`odoo_pool_a_data` (the Odoo 20 pool uses `odoo20_pool_a_data`). Rollback to Odoo 19 = `pg_restore` from those dumps.
Still open: stop/remove the Odoo 19 `odoo-pool-a` container (no Traefik router uses `odoo-pool-a-*` any more);
`odoo-staging` (Odoo 19) still serves expomedia-erp.staging, demo-erp.expomedia.id and demo.staging → move first.

## Staging, 2026-12-19 (done)
Plan `docs/plans/platform-blueprint/PLAN-staging-odoo20.md`. S0 #123: `odoo20-staging` dbfilter `^[a-z0-9_]+_staging$`.
- `expomedia_staging` (hosts `expomedia-erp.staging…`, alias `demo-erp.expomedia.id`): fresh DB, 201 modules, parity from
  `_v19`, master import (693 rows, 0 errors), configure_standard, users (30 internal, 3 SSO-linked; the 3 unlinked are archived
  mockups). The 10 UAT accounts `uji.*` need the name-only employees "Uji …" → created before run-copy-users.
  tenant_check left off (as on 19). Keycloak client `odoo-expomedia-staging` redirect for both hosts.
- `demo_staging`: fresh DB with the 30 modules of `_v19` (`--without-demo`, as before), 2 SSO users copied by hand
  (export-users-19.sh needs hr). Client `odoo-demo-staging`.
- `bcttest_staging` (no route, never used): dump `/root/p7-final-20261219/bcttest_staging.dump` + filestore, dropped.
- Backups `/opt/infra/backups/odoo/{expomedia,demo}_staging-20261219-*-pre-odoo20{.dump,-filestore.tgz}`; 19 DBs parked
  as `*_staging_v19` (owner postgres). All 4 staging hosts: /web/login 200, db manager 403, websocket 101, SSO 303 →
  realm platform-staging with the right client, SO PDF, attachment in filestore, mail queue 0.
- `scripts/lib/odoo-pools.sh`: staging default → `staging20`. Next: stop `odoo-staging`; after ≥ 7 days drop
  `*_staging_v19`, `expomedia20_staging` + route `expomedia20-staging.yml` + client `odoo-expomedia20-staging`, volume
  `odoo_staging_data`.
- Cleanup done 2026-12-19 (owner decision, day 0 instead of day 7): final dumps + filestore tgz of
  `expomedia_staging_v19`, `demo_staging_v19`, `expomedia20_staging` in `/root/cleanup-final-20261219/`; those DBs
  dropped, filestore dirs removed; route `expomedia20-staging.yml` and Keycloak client `odoo-expomedia20-staging`
  (realm platform-staging) deleted; containers `odoo-pool-a` and `odoo-staging` removed; traefik services
  `odoo-pool-a-*`/`odoo-staging-*` and the 19 options of `ODOO_POOL` removed; net-matrix and cpu_priority now name
  the 20 containers. `odoo/pool-a/` stays: pool-a20 uses its `.env` and `secrets/oidc`. Rollback to 19 is no
  longer possible.
- Same day (PR "remove Odoo 19 stacks"): 19 stack files removed from git (compose, odoo.conf, the 6 addons
  submodules, `.gitmodules`); healthcheck now checks `odoo/pool-a20` + `staging/odoo20`. `odoo/pool-a/.env.example` +
  `.gitignore` stay. Untracked leftovers on disk: `odoo/pool-a/pylib`, `staging/odoo/{.env,secrets,pylib}`.
- Note for check scripts: on 20 `ir.attachment.raw` returns a `LocalBinaryFile`, and `create({'datas': …})` asserts; use `raw`.
