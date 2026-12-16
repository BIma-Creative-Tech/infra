# Inventory: srv2001692 (Phase 0, read-only)

Date: 2026-12-16. Source: commands run on the host this day. No changes made, no secrets read.
Placeholders `<BRAND>/<DOMAIN>/<ORG>`/DNS are not decided yet; this file moves to `~/work/<BRAND>/infra/docs/` later.

## Key fact
This VPS **already runs a structured multi-client platform** (repo `/opt/infra`, GitHub `BIma-Creative-Tech/infra`, VERSION 0.2.0,
19 ADRs in `docs/adr/`, own CLAUDE.md). Most blueprint principles already exist under different names.
Phase 1 should therefore be a **gap analysis + Odoo 19→20 upgrade**, not a rebuild.

## 1. Host
| Item | Value |
|---|---|
| OS | Ubuntu 24.04.5 LTS, kernel 6.8.0-147 |
| CPU / RAM | 4 vCPU / 15 GiB (used 7.7 GiB, available 8.0 GiB) |
| Swap | /swapfile 4 G (**3.5 G used**) + /swapfile2 4 G; no zram |
| Disk | / 193 G, 105 G used (55 %), 88 G free |
| OS users (uid ≥ 1000) | admin (sudo), deploy, sysbox, hermes-agent |
| Firewall | UFW active: 2221, 22 (sshd fallback), 80, 443, 25, 465, 587, 993 |
| Listening | public: 22, 2221, 80, 443, 25, 465, 587, 993. Localhost only: 8080 (crowdsec), 8443 (traefik admin) |
| Timers | infra-healthcheck (5 min), container-metrics, datamart-refresh, restic-backup 01:30, restic-prune (Sun 03:00), restic-restore-test (monthly, 1st 04:00), mail-tls-export |
| cron | no root crontab; /etc/cron.d only e2scrub_all, sysstat |

## 2. Docker
- Docker 29.8.1, Compose v5.5.1. 55 containers (48 running), 27 compose projects, nearly all under `/opt/infra/**/docker-compose.yml`.
- Disk: images 51.6 GB (16.3 reclaimable), volumes 6.3 GB, build cache 6.3 GB (4.1 reclaimable).
- Stacks: traefik, crowdsec, postgres, keycloak (SSO), mail (docker-mailserver 16.0.1) + 2× Roundcube, observability
  (Prometheus, Grafana, Loki, Alloy, node-exporter, Uptime Kuma), umami, control-plane (+ staging), mail-mcp,
  9router, ollama, Odoo prod + staging, DRMS/proyekkas prod + stg, pacetara (11 containers), web sites (bct, expomedia,
  ditled, starter, fitlokal API).
- Outside `/opt/infra`: `/opt/9router`, `/opt/ollama`.

## 3. Odoo instances
| | odoo-pool-a (prod) | odoo-staging |
|---|---|---|
| Image | `odoo:19.0-20260908@sha256:1441…` (official CE, digest-pinned) | `odoo:19.0-20260908` |
| Compose | /opt/infra/odoo/pool-a/docker-compose.yml | /opt/infra/staging/odoo/docker-compose.yml |
| Config | /opt/infra/odoo/pool-a/odoo.conf (644 root) | /opt/infra/staging/odoo/odoo.conf |
| workers / cron / db_maxconn | 4 / 1 / 8 | 4 / 1 / 6 |
| limit_memory soft/hard | 640 / 896 MiB | 512 / 768 MiB |
| limit_time cpu/real | 120 / 300 | 120 / 300 |
| mem_limit / cpus | 3328m / 2.0 | (stg compose) |
| dbfilter | `^[a-z0-9_]+_(prod\|demo)$` + header module | `^[a-z0-9_]+_staging$` + header module |
| list_db / proxy_mode | False / True | False / True |
| server_wide_modules | base,rpc,web,sh_dbfilter_header,sh_session_cookie | same |
| addons_path | /mnt/extra-addons/{shared,platform,clients/*} | same |
| data_dir | /var/lib/odoo (volume `odoo_pool_a_data`) | volume `odoo_staging_data` |
| Secrets (location/keys only) | `.env` (PGHOST/PGPORT/PGUSER/PGPASSWORD, ODOO_ADMIN_PASSWD), `secrets/oidc/` → /run/sh-oidc | same layout |
- Edition: **Community** (0 modules with OEEL license in any DB).
- Addons are git submodules in `/opt/infra/odoo/pool-a/addons/`: `shared` @64f8a8a, `platform` (= odoo-addons-athera) @23bdca8,
  `clients/expomedia` @6ed8334. Bind-mounted read-only, not baked into an image.
- `/opt/src/odoo-addons-shared` (main @1773770, 2026-10-04) does **not** contain the deployed commit 64f8a8a → local clone stale or different remote.
- Hostname→DB already works via own module `sh_dbfilter_header` (Traefik sets the header per router), same idea as blueprint §4.

## 4. Databases
Single cluster: container `postgres` = **PostgreSQL 16.15**, max_connections 200, shared_buffers 512MB, not published to the host.
| DB | Size | Used by |
|---|---|---|
| expomedia_prod | 127 MB | Odoo prod (erp.expomedia.id) |
| bct_prod | 81 MB | Odoo prod (bct.erp.bimacreative.tech) |
| demo_demo | 31 MB | Odoo prod (demo.erp.bimacreative.tech) |
| expomedia_staging 300 MB, demo_staging, bcttest_staging, e2e_*_staging (4) | ~56 MB each | Odoo staging |
| pk_drms 127 MB, pk_drms_stg, pk_drms_stg__old | | DRMS / proyekkas |
| keycloak, control_plane(+_staging), datamart, umami, fitlokal, ditled | small | apps |
Other Postgres containers (outside the single cluster): `pacetara-postgres` (postgis 16-3.5), `web-ditled-stg-db` (postgres 16.15).

Odoo DB details (base 19.0.1.3 in all):
| DB | Installed modules | Non-Odoo-SA modules | Active internal users | account_move | stock_move |
|---|---|---|---|---|---|
| expomedia_prod | 199 | 65 (11 `cl_expomedia_*`, ~50 `custom_*` platform, sh_auth_oidc, sh_dbfilter_header) | 20 | **0** | 0 |
| bct_prod | 138 | 23 (custom_* accounting/coretax, l10n_id by vitraining.com, sh_*) | 2 | 0 | 0 |
| demo_demo | 30 | sh_auth_oidc, sh_dbfilter_header | 2 | (no account module) | – |
| expomedia_staging | 199 | as prod | 30 | 19 (2026-11-27…30) | 74 |
- No OCA modules detected (ADR 0003 "odoo-no-oca"). No Enterprise modules (`custom_account_ee_features` is in-house).
- **Custom code to port for Odoo 20: ~65 modules** (platform `custom_*`, `cl_expomedia_*`, `sh_*`) + vitraining `l10n_id`.

## 5. Filestore
pool-a: bct_prod 16M, demo_demo 9.5M, expomedia_prod 18M (names match DBs).
staging: matches for existing DBs, plus **orphan folders with no DB** (~400 MB): expomedia_d2911bm_staging, expomedia_d2911cc_staging,
test_d2911_paycfm/paypic/paypic2/paypic3_staging, tbast2911/tlines2911/tvenue2911_staging.

## 6. Reverse proxy
- Traefik v3.7.13, file provider `/opt/infra/traefik/dynamic/{clients,middlewares,platform}`, admin on 127.0.0.1:8443, CrowdSec v1.8.1 (AppSec).
- Certificates: Let's Encrypt (YE2), sampled expiry Feb 2027 (erp.expomedia.id 27-02, bct.erp 01-02, auth 20-02).
- `/web/database/*` blocked: `https://erp.expomedia.id/web/database/manager` → **403**.
- Domains found: bimacreative.tech (+ www, auth, cp, grafana, status, analytics, mail, webmail, mcp-mail, 9router, pace*, drms-kas, fitlokal-api,
  ditled, bct.erp, demo.erp, *.staging.bimacreative.tech); expomedia.id (erp, demo-erp, mail, webmail, www); expomedia.co.id (+ www).

## 7. Other services
Keycloak SSO (auth.), docker-mailserver (+ Roundcube webmail for 2 domains), Grafana/Prometheus/Loki/Alloy, Uptime Kuma (status.),
Umami analytics, control-plane (Next.js, tenant lifecycle), DRMS/proyekkas (Next.js+Payload), pacetara (separate stack), 9router + Ollama (AI gateway),
mail-mcp, client websites (bct, expomedia, ditled, starter).

## 8. Backup
- restic daily 01:30: pg_dump per DB + Odoo filestore + config + mail → local repo `/opt/infra/backups/restic` (same disk),
  then `restic copy` off-site to Backblaze B2 (active since 2026-09-27, ADR 0006). Last run 2026-12-16 01:32: success.
- Prune weekly (Sun 03:00). Automated restore test monthly: last 2026-12-01, success.

## 9. Source code
- Infra repo `/opt/infra` is on branch `fix/crowdsec-pacetara-waf` with **48 uncommitted changes** (incl. odoo.conf, odoo compose, submodule pointers).
  `git fetch` from this session failed (SSH alias `github-infra`), so sync with GitHub was not verified.
- App repos in `/opt/src/*` (odoo-addons-{shared,athera,expomedia}, proyekkas, control-plane, web-*, bctone…).

## 10. Risk findings (critical → low)
1. **High**: running config differs from git: infra checkout on a feature branch with 48 uncommitted files; deployed shared addons commit not in local clone. Hard to reproduce/rollback.
2. **High**: memory pressure: 3.5 G of the 4 G primary swap in use, no zram. Running Odoo 20 in parallel for rehearsal needs headroom.
3. **Medium**: Odoo 19 → 20 means porting ~65 in-house modules; OpenUpgrade 20.0 availability unconfirmed. Expomedia prod has **0 accounting/stock entries** so far, so a cutover is cheapest now.
4. **Medium**: Pacetara images use `:latest` (breaks own pin rule in CLAUDE.md §0.12) and its own Postgres; ditled staging has its own Postgres (blueprint: one cluster).
5. **Medium**: Addons are bind-mounted from host submodules, not baked into a CI-built image (blueprint §1.2/§1.4).
6. **Low**: Postgres 16 (blueprint target 17); primary backup repo on the same disk (off-site B2 copy mitigates).
7. **Low**: ~400 MB orphan staging filestores; 16 GB reclaimable images + 4 GB build cache.
8. **Low**: SSH on both 22 and 2221 (22 labelled "fallback").
