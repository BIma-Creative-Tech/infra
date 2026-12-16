# Plan: blueprint gap closure + Odoo CE 19 → 20 (srv2001692)

Date: 2026-12-16. Status: **draft, waiting for owner approval**. Based on INVENTORY.md + DECISIONS.md (D1–D7).
Lives in `docs/plans/platform-blueprint/` (moved in P0).

## 1. Target architecture (current → target → action)

| Component | Current | Target (blueprint) | Action |
|---|---|---|---|
| Infra repo | /opt/infra, feature branch + 48 uncommitted files | clean `main`, every change via PR | **migrate** (P0) |
| Runtime layout | /opt/infra (code + runtime mixed) | blueprint `/srv/<brand>` | **keep** (D3) |
| Postgres | single cluster PG 16.15, not published | single cluster PG 17 | **keep** (D6) |
| Odoo image | official `odoo:19.0` + addons bind-mounted from host submodules | CI-built `ghcr.io/bima-creative-tech/odoo:<ver>-<x.y.z>` with addons baked in | **replace** (P3, done together with 20) |
| Odoo version | CE 19.0 (pool-a + staging) | CE 20.0 | **migrate** (P4–P6) |
| Hostname → DB | `sh_dbfilter_header` + Traefik header | same idea | **keep**, port module to 20 |
| /web/database block, list_db False, proxy_mode | in place (403 verified) | same | **keep** |
| Proxy | Traefik v3.7 file provider + CrowdSec | same | **keep** |
| Backup | restic 01:30 + B2 off-site + monthly restore test | same | **keep**; add a pre-cutover manual snapshot |
| Monitoring | Prometheus/Grafana/Loki/Uptime Kuma | Beszel + Kuma | **keep** (equivalent) |
| Memory | swap 3.5/4 G used, no zram | zram ~25 % + mem_limit everywhere | **migrate** (P1) |
| Deploy | ? (to verify in P0: user `deploy` exists) | forced-command deploy key + allowlist | **gap check** in P0 |
| Pacetara / ditled-stg Postgres | own containers | – | **out of scope** (D7) |
| Orphan staging filestores, reclaimable images | ~400 MB + ~20 GB | clean | **remove** (P7, per item OK) |

## 2. Clients

| Client | DB now | Mode (target) | Domain | DB target | Notes |
|---|---|---|---|---|---|
| expomedia | expomedia_prod | dedicated (11 `cl_expomedia_*`) | erp.expomedia.id | expomedia_prod (Odoo 20) | 20 users, 0 account_move/stock_move |
| bct | bct_prod | shared (platform modules only + `sh_bct_tenant_agent`) | bct.erp.bimacreative.tech | bct_prod | 2 users, 0 entries |
| demo | demo_demo | shared | demo.erp.bimacreative.tech | demo_demo | 30 modules, demo data |
All three stay on one pool (`odoo-pool-a`) until the 20 cutover; "legacy" = still on 19.

## 3. Odoo 19 → 20 (single hop)

### 3.1 OpenUpgrade status (checked 2026-12-16 on github.com/OCA/OpenUpgrade)
- Branch `20.0` exists, last commit 2026-12-15, 11 open PRs.
- `docsource/modules190-200.rst`: **no module marked done**. Of installed core modules: expomedia_prod 132 → 38 "no DB layout changes", **94 without a script**; bct_prod 115 → 36 / **79**.
- Script folders (base, account, mail, stock) contain only `upgrade_analysis.txt` + `noupdate_changes.xml`, **no pre/post-migration scripts**.
- Conclusion: **OpenUpgrade 19→20 is not usable now.**

### 3.2 Recommendation: fresh Odoo 20 DB + data import (all three DBs)
Reason: OpenUpgrade not ready; the prod DBs have **no accounting or stock entries**, so nothing historic is lost. Import = master data
(company, users, partners, products/BoM, chart of accounts mapping, config, SPK/CRM docs if any) via scripts reusing the existing expomedia
master-data import (`/opt/src/odoo-data-expomedia`). Attachments re-imported via the same scripts.
Risk: if expomedia starts posting entries on 19 before cutover, every new entry must be migrated too → **set a freeze date** (Q1).

### 3.3 Modules to port (in-house, ~70 modules with manifest, ~105k lines py/xml/js, all have tests/)
| Size | Count | Examples |
|---|---|---|
| L (> 5k lines) | 3 | custom_accounting_reports (15.9k), custom_project_portfolio, custom_accounting_full |
| M (1.5–5k) | 15 | custom_doc_trace, custom_hr_payroll_id, custom_accounting_asset, custom_tax_id, custom_approval_engine, custom_coretax… |
| S (< 1.5k) | 52 | cl_expomedia_*, sh_*, smaller custom_* |
Plus third-party `l10n_id` by vitraining.com in bct_prod → find a 20.0 version or replace with core `l10n_id`.
Order: `sh_dbfilter_header`, `sh_session_cookie`, `sh_auth_oidc` first (needed to even log in), then core platform (`custom_core`…), accounting, then `cl_expomedia_*`.
Known 20 changes to check per module: config-param API, view/OWL changes, removed/renamed core fields (diff against odoo 20.0 source in the container, never guess).
Enterprise modules: none.

## 4. Execution order (one step per turn; production steps need owner "ok")

| # | Step | Change | Check | Rollback | Downtime |
|---|---|---|---|---|---|
| P0 | Infra hygiene (D4) | commit the 48 changes on proper branches → PRs; reconcile `/opt/src/odoo-addons-shared` with deployed 64f8a8a; move these docs into /opt/infra/docs | `git status` clean, PRs merged, submodule commits on GitHub | none needed (docs/git only) | 0 |
| P1 | Memory headroom | zram ~25 % RAM (Ansible role) | `zramctl`, swap use drops | disable zram unit | 0 |
| P2 | Fresh verified backup | manual restic snapshot + `pg_dump -Fc` of 3 prod DBs, test-restore one into a scratch DB | `pg_restore -l`, login on scratch | – | 0 |
| P3 | Odoo 20 base image | repo for image: `FROM odoo:20.0-<date>@sha256` + addons baked in, CI build → GHCR | image in GHCR, `make test` green | keep 19 image | 0 |
| P4 | Port modules on a branch `feat/odoo20-port` | per group, tests green on Odoo 20 throwaway DB | `--test-enable` exit 0 per module | branch only | 0 |
| P5 | Odoo 20 staging instance `odoo20-staging` (parallel to 19 staging) + fresh DBs + data import, router `*.staging` | new compose + router file | checklist §10.5 (login + SSO, rights, sequences, attachments, PDF, mail, cron, websocket) | stop container, remove router | 0 (staging) |
| P6 | Prod cutover per client (demo → bct → expomedia) in an approved window | freeze 19 (maintenance router), final import, switch router to `odoo20-pool-a` | checklist §10.5 on prod + 24 h monitoring | switch router back to 19 pool (kept stopped, untouched) | ~30–60 min per client |
| P7 | Cleanup after ≥ 7 days stable | stop 19 pools, remove orphan filestores, prune images (per-item OK) | disk freed, monitors green | restore from backup | 0 |

## 5. Resources during the parallel run
- RAM: odoo20-staging ~1.5–2 GiB (2 workers, mem_limit 2g) + test DBs on existing cluster. Available ~8 GiB but swap nearly full → **do P1 (zram) first**, and stop the 19 staging pool during heavy porting tests if needed.
- Prod cutover: odoo20-pool-a needs the same 3.3 GiB as pool-a; both run only during the cutover window, then 19 pool stops.
- Disk: + ~2 GB image, + < 1 GB DBs/filestores. 88 G free → OK.

## 6. Open questions for the owner
1. Freeze date: until when may expomedia keep using Odoo 19 prod without posting accounting/stock entries? [default: no postings on 19 until cutover; if postings are needed earlier, re-plan]
2. Porting effort is large (~105k lines, 3 L modules). Accept 20 as target now, or stay on 19 (supported for years) and revisit when OpenUpgrade 20.0 is ready? [default: start P0–P3 now; decide on P4 after porting the 3 `sh_*` + `custom_core` as a spike]
3. Third-party `l10n_id` (vitraining) in bct_prod: replace with core `l10n_id` on 20? [default: yes]
4. Image approach: bake addons into a CI image (blueprint) instead of host bind-mounts? [default: yes, from Odoo 20 onwards; 19 stays as is]
