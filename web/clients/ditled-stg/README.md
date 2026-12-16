# web/clients/ditled-stg: Staging website Dit. LED

`https://ditled.staging.bimacreative.tech` (wildcard DNS `*.staging`). Created 2026-11-17. Same app as
prod (`web/clients/ditled`), used to try a release before the prod swap.

| What | Where |
|---|---|
| Compose | `docker-compose.yml` (project `web-ditled-stg`: `web-ditled-stg`) |
| Secrets | `.env` (600 root), created by `setup-env.sh`: `PAYLOAD_SECRET`, `DATABASE_URI`, `EPENYIARAN_*` (copied from prod) |
| DB | shared Postgres cluster, DB + owner role `ditled_stg` (connlimit 10), network `db-ditled-stg` 10.100.32.0/24 |
| Uploads | `/srv/ditled-stg/data` (1001:1001, 0700) |
| Traefik route | `/opt/infra/traefik/dynamic/clients/web-ditled-stg.yml` (source: `web-ditled-stg.yml.pending`) |

**DB history (P1b A5, 2026-12-17):** until then a dedicated Postgres container (`web-ditled-stg-db`), because the
cluster's pg_hba bind mount had a stale inode. Moved with pg_dump/pg_restore (80 tables, row counts identical);
old data dir `/srv/ditled-stg/pg` and dump `/root/ditled-stg-a5-20261217-004558.dump` kept for rollback.
**pg_hba lesson:** the cluster mounts `postgres/conf/pg_hba.conf` as a single file; any git write replaces the
inode and the running server keeps reading the old one. Add lines by writing the file in place (`cat new > file`),
`git reset <PR commit>` (so the merge leaves the file untouched), merge, then `SELECT pg_reload_conf()`.
Password: `PG_DITLED_STG_PASSWORD` (postgres env, `bootstrap.sh`), wired by `a5-switch-env.sh`.

**Separate image (-stg tag):** `NEXT_PUBLIC_SERVER_URL` is inlined at build time (metadataBase, CMS links), so the
staging image is built with the staging URL from the same commit as prod. The led-website CI does this (job
`image-stg`, tag `sha-<12>-stg`) and pushes to `ghcr.io/bctech-adm/led-website`. The tag + digest are pinned in `docker-compose.yml` (git), not in `.env`:
deploy = infra PR that changes the `image:` line, then

```bash
cd /opt/infra/web/clients/ditled-stg && docker compose pull web && docker compose up -d web
```

Rollback = revert that PR and run the same command.

**Data:** `mirror-from-prod.sh` = prod pg_dump (read-only) → restore to staging + media rsync, sanitized
(questions/Tanya Dit. LED, attachments, visitor_logs, sessions). CMS users are kept (same passwords as prod). The prod dump in /root is deleted automatically after restore (or on failure).
Umami is off on staging. Email has no adapter (console), same as prod.

Remove staging: `docker compose down`, delete the route file, `rm -rf /srv/ditled-stg`.
