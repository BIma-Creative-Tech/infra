# Odoo Platform Blueprint

Reference platform: Odoo CE 20 on one VPS (4 vCPU / 16 GB). Generic placeholders:
`<org>` (GitHub org), `<domain>` (main domain), `<slug>` (client name, lowercase, 2–30 chars).
Copy this file to the other VPS (e.g. `docs/BLUEPRINT.md` in its infra repo) and give it to Claude there.

---

## 1. Core principles (non-negotiable)

1. **One PostgreSQL cluster** for every Odoo instance and app. One role + DB per instance/client,
   `REVOKE CONNECT ON DATABASE … FROM PUBLIC`. Never publish Postgres to the host. No per-project DB container
   (only `profiles: [local]` for tests).
2. **One base image** `ghcr.io/<org>/<brand>-odoo:<odoo>-<version>` = official `odoo:<ver>` (digest-pinned) + shared addons.
   Dedicated clients use `FROM <brand>-odoo` and add **only** an addons layer.
3. **Hybrid client model**
   - *shared*: client has no custom code → one DB on the `odoo-shared` instance.
   - *dedicated*: client has custom addons → own container from its own repo image, same Postgres.
   - Shared → dedicated = "promote" (DB moves with it, no data copy outside the cluster).
4. **Images are built in CI**, pulled from GHCR. The VPS never builds (except bootstrap). Keep the last 2 tags.
5. **`/srv/<brand>` = runtime only** (compose, odoo.conf, secrets, data), root-owned, never hand-edited.
   Source code lives in git repos (workspace `~/work/<brand>`). Same folder names in both.
6. **Admin UIs never public**: Traefik dashboard, monitoring, file-server admin bind to `127.0.0.1` → SSH tunnel.
7. **Every change ends with a check** (command + result) written to `docs/PROGRESS.md`.
   Decisions go to `docs/DECISIONS.md` (date, decision, reason) and are not re-opened.

## 2. Target layout

```
~/work/<brand>/                         # git repos (source)
  infra/                                # <brand>-infra: Ansible, platform stacks, scripts, docs (DECISIONS/PROGRESS/RUNBOOK)
  odoo-saas/shared/                     # <brand>-odoo-shared: base image + shared addons + odoo-shared instance
  templates/client-template/            # template for <brand>-client-<slug> repos (canonical deploy.yml)
  clients/<slug>/                       # <brand>-client-<slug>: odoo/addons, odoo/odoo.conf, website/, apps/, docs/

/srv/<brand>/                           # runtime (root-owned)
  platform/{proxy,postgres,mail,files,monitoring}/
  odoo-saas/shared/{compose.yaml,odoo.conf,secrets/,data/}   # filestore in data/
  clients/<slug>/client.env             # registry: MODE, DOMAIN, STATE, CREATED
  clients/<slug>/odoo/                  # dedicated only: compose.yaml, odoo.conf, secrets/, data/
  clients/<slug>/files/                 # SFTP chroot (quota)
  deploy-allowlist                      # "<app> <compose dir>" lines for the deploy forced command
  backups/                              # restic repo (700)
```

## 3. Components

| Layer | Choice | Notes |
|---|---|---|
| Host IaC | Ansible `connection: local`, idempotent | `make apply` from infra repo |
| Runtime | Docker CE + Compose plugin | one compose project per service/client; networks `proxy` + `db` (external) |
| Proxy | Traefik v3, **file provider** for Odoo routers | wildcard LE via Cloudflare DNS-01; HTTP-01/TLS-ALPN for client-owned domains; trusts Cloudflare IPs |
| Edge security | CrowdSec (sshd + Traefik bouncer), UFW | only 22/80/443 (+ mail/SFTP ports if used) |
| DB | PostgreSQL 17, single cluster | 16 GB host: `max_connections≈150`, `shared_buffers 2GB`, `effective_cache_size 6GB`, `work_mem 8–16MB`. No PgBouncer (Odoo bus uses LISTEN/NOTIFY) |
| Mail | docker-mailserver (+ Roundcube) or external SMTP | Odoo sends via `smtp_*` in odoo.conf, `from_filter` = noreply@ |
| Files | SFTPGo, one chrooted user per client, quota | admin UI on 127.0.0.1 |
| Monitoring | Beszel + Uptime Kuma | UIs on 127.0.0.1, email alerts |
| Backup | restic + systemd timer 02:00 local | `pg_dump -Fc` every DB + globals, filestores, configs, mail; keep 7 daily + 4 weekly; off-site via `restic copy` (S3/R2) |
| Memory safety | zram ≈25 % RAM + swapfile | compose `mem_limit` on every container |

## 4. Hostname → database (the key trick)

```
browser → Cloudflare → Traefik router per host (sets header X-Odoo-Dbfilter: ^<slug>_prod$)
        → odoo-shared (8069 http, 8072 /websocket) → Postgres DB <slug>_prod
```
- odoo.conf: `dbfilter = ^$` (matches nothing by default), `proxy_mode = True`, `list_db = False`.
- A **server-wide module** reads `X-Odoo-Dbfilter` and uses it as the dbfilter (fullmatch), only when `proxy_mode` is on.
  - Odoo ≤ 18: OCA `dbfilter_from_header` (server-tools). Odoo 19/20: write your own small module `<brand>_dbfilter` (OCA had no 20.0 port as of 2026-12; check again).
  - Do **not** use Odoo's `X-Odoo-Database` header: stateless session, browsers can't log in.
- Traefik `headers.customRequestHeaders` **overwrites** any client-sent value → safe.
- One file per client in the proxy's dynamic dir, `client-<slug>.yml`:
```yaml
http:
  routers:
    acme:    {rule: "Host(`acme.<domain>`) || Host(`erp.acme.co.id`)", entryPoints: [websecure], middlewares: [acme-db], service: odoo-shared}
    acme-ws: {rule: "(Host(`acme.<domain>`) || Host(`erp.acme.co.id`)) && PathPrefix(`/websocket`)", entryPoints: [websecure], middlewares: [acme-db], service: odoo-shared-ws}
  middlewares:
    acme-db: {headers: {customRequestHeaders: {X-Odoo-Dbfilter: "^acme_prod$"}}}
```
- odoo-shared has **no Traefik labels** (avoids the default router). Block `/web/database/*` at Traefik.
- Suspend = swap the router to a maintenance service (records stay).

## 5. Odoo config & sizing (16 GB host; scale proportionally)

odoo.conf (instance mounts its own over the image default):
```ini
[options]
addons_path = /mnt/<brand>-addons            ; dedicated: ,/mnt/extra-addons
data_dir = /var/lib/odoo
http_interface = 0.0.0.0
proxy_mode = True
list_db = False
admin_passwd = <unique strong per instance>
server_wide_modules = base,rpc,web,<dbfilter module>
dbfilter = ^$
```
| Instance | workers | cron | db_maxconn | limit_memory soft/hard | mem_limit |
|---|---|---|---|---|---|
| odoo-shared | 2 | 1 | 32 | 640/768 MiB | 3g |
| internal ERP | 1–2 | 1 | 16 | same | ~1.5g |
| dedicated (each) | 1 | 1 | 8 | same | ~1g |
`limit_time_cpu/real = 600/1200`. DB password via compose `secrets:` file (`PASSWORD_FILE`), never env/plain conf.
Healthcheck: `GET /web/health`.

## 6. Repos & CI/CD

- Polyrepo per deployable: `<brand>-infra`, `<brand>-odoo-shared`, `<brand>-client-template`, `<brand>-client-<slug>`, internal ERP.
- Every repo: `Makefile` contract `setup|dev|lint|test|build|up|down` (CI calls only these), `docs/{PROGRESS,DECISIONS,ARCHITECTURE}.md`, `CLAUDE.md`.
- Lint: ruff (container). Tests: Odoo `--test-enable` against a throwaway `postgres` container on tmpfs (`profiles: [local]`).
- Branches: `main` protected (PR + CI), `staging` → staging; tag `v*` → production with required reviewer.
- Deploy: GitHub Action builds `ghcr.io/<org>/<image>:<tag>` → SSH with a **forced-command key** for OS user `deploy`
  → `<brand>-deploy <app> <tag>`: checks the allowlist, pulls, `docker compose up -d` with `IMAGE_TAG`, records the tag, prunes dangling images.
- Image tags: `v1.2.3` → `<brand>-odoo:<odoo>-1.2.3` (+ commit sha). Dedicated Dockerfile pins the base by digest.

## 7. Operations (scripts in infra, wrapped by make)

| Task | Command |
|---|---|
| New client | `make client-new CLIENT=<slug> MODE=shared\|dedicated [DOMAIN=…]` → DB + role, DNS record, router file, admin password, registry, repo from template |
| Promote | add module to `odoo/addons`, `make client-promote CLIENT=<slug>` |
| Suspend/resume | `make client-suspend\|client-resume CLIENT=<slug>` (maintenance page) |
| Remove | `make client-remove CLIENT=<slug>` (type slug, final backup first, archive repo) |
| Registry | `make client-list` |
| SFTP user | `make sftp-user CLIENT=<slug>` |
| Restore | `sudo <brand>-restore <db> [snapshot] [target]` (into a **new** DB) |
| App slot (Next.js/API) | `make app-new APP=<name> [DB=1]` |
Generated passwords → files (600/400) + one owner-only credentials summary; never printed.

---

## 8. Migration plan for the existing VPS (do it in this order, one check per step)

> Rule: **no downtime-causing step without a fresh verified backup** and the owner's OK. Never delete the old setup until the new one has run clean for a while.

| # | Step | Check |
|---|---|---|
| 0 | **Inventory (read-only)**: `docker ps -a`, compose files, Odoo versions, `odoo.conf` per instance, Postgres containers/clusters + DB list + sizes, filestore paths, nginx/Traefik/Caddy configs, domains (DNS), cron/backup jobs, open ports (`ss -tlnp`), disk/RAM. Write it to `docs/INVENTORY.md` | file exists, every running container accounted for |
| 1 | **Backup now**: `pg_dumpall --globals-only` + `pg_dump -Fc` per DB + tar of every filestore and config, copied off the box | `pg_restore -l` lists objects; restore one DB into a scratch DB and log in |
| 2 | **Decide & record** in `DECISIONS.md`: Odoo version(s) to keep, which clients are shared vs dedicated, domain scheme, which existing pieces stay (e.g. keep nginx vs move to Traefik) | owner approved |
| 3 | **Infra repo + layout**: create `<brand>-infra` (Ansible local, platform stacks), create `/srv/<brand>` tree; networks `proxy`, `db` | `make lint` passes; `docker network ls` |
| 4 | **Single Postgres**: start platform Postgres 17; for each old DB: role + `pg_restore` into it (`<slug>_prod`), `REVOKE CONNECT … FROM PUBLIC`. Mismatched major versions → dump/restore, never copy data dirs | row counts / `SELECT count(*) FROM res_users` match old DB |
| 5 | **Base image**: `<brand>-odoo-shared` repo, Dockerfile `FROM odoo:<ver>@sha256…` + shared addons + dbfilter module; CI pushes to GHCR | `make test` green; image in GHCR |
| 6 | **Proxy**: Traefik with file provider, wildcard cert, CrowdSec; run in parallel on a test hostname first | `curl -sI https://test.<domain>` 200, valid cert |
| 7 | **Move clients one by one** (start with the smallest): restore DB + filestore (`data/filestore/<db>`), router file with DB header, switch DNS, then stop the old container | login works, attachments open, `/websocket` connects, cron runs (check `ir_cron` lastcall) |
| 8 | **Hardening**: `list_db=False`, unique `admin_passwd`, `/web/database/*` blocked, Postgres not published, admin UIs on 127.0.0.1, UFW ports only what's needed | `curl https://<host>/web/database/manager` → 403/404; `ss -tlnp` shows no 5432 on 0.0.0.0 |
| 9 | **Backups + monitoring**: restic timer, off-site copy, Uptime Kuma monitor per host, Beszel | `systemctl list-timers`; one test restore into a new DB |
| 10 | **CI/CD**: deploy user + forced-command key, allowlist, `deploy.yml` in each repo | tag a patch release → container runs new digest |
| 11 | **Decommission old pieces** (owner OK per item): old Postgres containers, old proxies, dangling volumes | disk freed; all monitors green for ≥ 7 days first |

Common pitfalls when tidying an existing Odoo VPS:
- Filestore must match the DB name: renaming a DB means renaming `filestore/<db>` too.
- `database.uuid` / `web.base.url` in `ir_config_parameter`: fix after moving hosts (set `web.base.url.freeze` if needed).
- Mixed Odoo versions can share the Postgres cluster but **not** the base image: one base image per Odoo major.
- Enterprise or OCA addons: pin them in the base image (shared) or the client image (dedicated), never mount from a random host folder.
- Bus/longpolling: route `/websocket` (Odoo ≥ 16) or `/longpolling` (≤ 15) to port 8072, workers > 0.

## 9. Seed CLAUDE.md for the other VPS

```markdown
# <brand> workspace
Odoo platform on one VPS. Source of truth: infra/docs/DECISIONS.md, then infra/docs/PROGRESS.md. Blueprint: infra/docs/BLUEPRINT.md.
## Rules
- One PostgreSQL cluster; never add a per-project DB service (only profiles: [local]).
- One base image <brand>-odoo per Odoo major; dedicated clients add only an addons layer. Images built in CI.
- /srv/<brand> is runtime only (root-owned); code lives in ~/work/<brand> repos.
- Never read/print .env or secrets. No destructive command or production change without the owner's OK.
- Admin UIs on 127.0.0.1 only. Every change ends with a check written to PROGRESS.md.
```

---

## 10. Upgrade plan: Odoo < 20 → 20 (Community)

### 10.1 Facts that decide the approach
- **Major versions cannot be skipped.** Each step is one major: e.g. 15 → 16 → 17 → 18 → 19 → 20. Every step = migrate DB + filestore + every custom/OCA addon.
- **Community edition**: Odoo's official upgrade service (upgrade.odoo.com) is for Enterprise subscriptions. For CE use **OCA OpenUpgrade** (one branch per target version: branch `19.0` migrates 18 → 19, branch `20.0` migrates 19 → 20).
- **Gate before starting**: check on github.com/OCA/OpenUpgrade that the target branch exists and that **every installed module** is covered (`docsource/modules*.rst` lists the status per module). As of 2026-12, 18 → 19 scripts are published. A 20.0 branch could not be confirmed, so check it again before you plan the 19 → 20 step.
- If a module has no migration script: (a) write it yourself (`migrations/<ver>/pre|post-migrate.py`), (b) uninstall it before the upgrade and reinstall it after (its data is lost), or (c) stay on the last version that works and start a fresh 20 DB with a data import (last resort).

### 10.2 Decision per database (record it in DECISIONS.md)
| Situation | Path |
|---|---|
| Small DB, few transactions, little history needed | **Fresh Odoo 20 DB + data import** (master data + opening balances). Often faster than 3–4 OpenUpgrade hops |
| Full accounting history needed / many years of data | **OpenUpgrade chain**, one hop at a time |
| Many custom modules | Port the modules first (10.4), then run the chain |

### 10.3 Pipeline (for every hop N → N+1; never on production)
| # | Step | Check |
|---|---|---|
| 1 | Inventory: `SELECT name, latest_version FROM ir_module_module WHERE state='installed'`; mark each module as core / OCA / custom / Enterprise / unknown | every installed module has an owner and a target-version plan |
| 2 | Copy prod into a scratch DB `<slug>_upg` (restore `pg_dump -Fc` + copy the filestore to the new DB name) | scratch DB loads on version N |
| 3 | Clean up: uninstall unused modules, finish/cancel stuck records, archive junk | Odoo N starts on the scratch DB without errors |
| 4 | Build an **upgrade image** for N+1: `odoo:<N+1>` + OpenUpgrade `<N+1>` (`openupgrade_framework` in `server_wide_modules`, `openupgrade_scripts` in `upgrade_path`) + OCA/custom addons already ported to N+1 | image builds in CI |
| 5 | Run: `odoo -d <slug>_upg -u all --stop-after-init --load=base,web,openupgrade_framework --upgrade-path=<openupgrade_scripts>/scripts` and save the full log | exit code 0; `grep -E "ERROR|CRITICAL"` in the log returns nothing (or only known, recorded issues) |
| 6 | Functional test on N+1 (checklist 10.5) | checklist all green |
| 7 | Repeat 4–6 until 20 | DB at 20.0, `ir_module_module` has no `to upgrade` |
Keep each hop's dump (`<slug>_upg_v17.dump`, …): you can restart from any hop without starting over.

### 10.4 Porting custom addons (per hop)
- Bump `version` in `__manifest__.py` to `<N+1>.0.x.y.z`; add `migrations/<N+1>.0.x.y.z/` scripts for renamed fields/models.
- Typical breaking areas: views (`tree` → `list` in 18, `attrs`/`states` → Python expressions in 17), OWL frontend (16+), `name_get` → `_compute_display_name` (17), config parameter API (`get_param` → `get_str` etc. in 20), removed/renamed core fields.
- Each module needs tests that pass on the new version (`make test` in a throwaway DB) **before** the data migration.
- OCA modules: use the OCA branch for that version; if a module has no port yet, port it or replace it.

### 10.5 Acceptance checklist (on the final 20 DB)
- Users can log in (incl. 2FA); access rights per group are unchanged.
- Accounting: trial balance and partner ledger **equal** to the old DB at the same date (export both, diff); open invoices/payments match; draft entries still draft.
- Stock: on-hand quantity and valuation per product/location equal to the old DB.
- Sequences continue (next invoice/SO/PO number).
- Attachments/images open (filestore OK); reports (PDF) print; outgoing mail works.
- Scheduled actions run (`ir_cron` lastcall updates); website/portal pages load; `/websocket` connects.

### 10.6 Go-live (per client)
1. Announce a freeze window. Set prod read-only (maintenance page via the router).
2. Final `pg_dump` + filestore copy → run the whole recorded chain (scripted, same commands as the rehearsal).
3. Run checklist 10.5 → switch the router/DNS to the Odoo 20 container → monitor 24 h.
4. **Rollback**: keep the old container + DB untouched (stopped) until the client signs off; rolling back = switch the router back.
5. After sign-off + ≥ 7 days: archive the old dumps to off-site and remove the old container (owner's OK).

### 10.7 Where this fits in section 8
Do the upgrade **after** step 4 (single Postgres) and **before** step 7 (moving clients onto the new platform): move each client straight onto the Odoo 20 platform. Do not move an old-version instance first and then upgrade it there. Until a client is upgraded, it runs as a "legacy" dedicated container (`odoo:<old>` image, same Postgres, own router) and is listed in the registry with `STATE=legacy`.
