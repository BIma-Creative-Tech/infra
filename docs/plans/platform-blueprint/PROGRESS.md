# Progress

## 2026-12-16 Phase 0: inventory (read-only)
- INVENTORY.md written. Check: every running container (48) accounted for in §2.

## 2026-12-16 Phase 1: plan
- PLAN.md + DECISIONS D1–D7. Check: OpenUpgrade 20.0 has only analysis files (base/account/mail/stock: `upgrade_analysis.txt`, `noupdate_changes.xml`); `odoo:20.0-20261215` exists on Docker Hub.

## 2026-12-16 P0: infra git hygiene (in progress)
- Found: `/opt/infra` checkout on `fix/crowdsec-pacetara-waf`, 64 commits behind `origin/main`, 1 local-only commit (9b0333e), 22 modified + many untracked files; 21 extra worktrees in `/opt/infra-wt/`.
- Method: temp git index → tree of the live working tree (`1b995dd`), diffed with `origin/main`; working tree and real index untouched.
- Result: most drift already on main. Real host-only content → PRs (files copied 1:1, built in worktree `/opt/infra-wt/p0-sync`):
  - #70 crowdsec AppSec fix (cherry-pick 9b0333e) + live pacetara routers: CI green
  - #71 pacetara stack (+ shellcheck/hadolint fixes): **semgrep ERROR + trivy DS-0002 (backup image runs as root)**, needs owner decision
  - #72 fitlokal stack + db-fitlokal network/pg_hba/bootstrap: CI green
  - #73 bct-prod tenant route + .gitignore (host backups, e2e routes): CI green
  - #69 (existing, mail-mcp): added commit making bootstrap.sh executable: CI green
- Check: simulated merge of main + #69–#73 vs live tree → only differences: main-newer docs/ansible/compose lines that already match runtime
  (traefik on `mail-mcp-edge`, mailserver on `mail-mcp-mail` verified with docker inspect), staging expomedia submodule d87b7ba vs 6ed8334
  (same tree, `git diff --stat` empty), and host-only files (backups, e2e routes, mail-mcp-auth.yml hash).
- Not committed on purpose: `traefik/dynamic/platform/mail-mcp-auth.yml` (basicAuth hash; ignored by #69).
- Copy of pacetara `.env` that tar put into the worktree was deleted unread.
- Remaining P0: merge PRs (owner) → switch `/opt/infra` to `main` (content-identical, verify diff first) → archive host backups out of the tree → remove stale worktrees (owner OK) → move these docs into `/opt/infra/docs/`.

## New risk found during P0
- `pacetara-deployer` (docker:29.9.3-cli) runs `deploy-loop.sh` with `/var/run/docker.sock` mounted and pulls `:latest` images automatically → unreviewed code reaches prod; root-equivalent container. Goes into the pacetara tidy step.

## 2026-12-16 P0 continued (owner: merge all, continue)
- PR #71: path-scoped exception (trivy DS-0002 in `.trivyignore.yaml`, `nosemgrep` on ENTRYPOINT) for the pacetara backup reference Dockerfile, TEMPORARY until the pacetara repo image runs non-root. CI all green.
- Merged (merge commits): #69, #70, #73, #72, #71 → origin/main `b2b53fa`. `main` has **no branch protection** (blueprint wants protected main) → open item.
- Safety archive before switching: `/root/infra-drift-archive-20261216/pre-switch-tracked-and-untracked.tar` (600; no .env/secrets/acme inside).
- **Incident (~1 min, ~09:53 WIB)**: `git switch -f main` landed on a stale *local* `main`; `git submodule update` then checked out old addon commits
  (platform 9ec557d, staging expomedia 65128dd) into the dirs bind-mounted by odoo-pool-a / odoo-staging, and old tracked files were written.
  Fixed at once: `git checkout -f -B main origin/main` + `git submodule update --checkout` → platform 23bdca8, expomedia 6ed8334, shared 64f8a8a (both pools).
  Check: live tree == origin/main except 2 host-only files; odoo-pool-a/staging logs 15 min: no error, no worker (re)spawn (old code never loaded);
  Traefik no error/warn; no unhealthy container; erp.expomedia.id, bct.erp, demo.erp, expomedia staging /web/login 200, pace 200, drms-kas 200.
  Lesson: never `switch` to a local branch name; always `checkout -B main origin/main`, and update submodules only after the superproject is on the right commit.
- Moved 11 non-secret host backups out of the tree → `/root/infra-drift-archive-20261216/host-backups/`. Check: `git status -s` shows only `staging/erajaya-loyalty/.removed`; crowdsec healthy.
- Left in place (secret-bearing, not touched): `*.env.bak-*` (control-plane stg, expomedia web, fitlokal, control-plane) and `traefik/acme/*.json.bak-*` → owner decides.
- Worktrees: removed 17 merged+clean ones. Kept 5: `cpu-limits` (1 commit, no PR), `webmail-bct` (2 commits, no PR), `ditled-analytics` (PR #34 merged, 1 extra commit),
  `r10` (15 untracked), `r12b` (3 modified, 3523 untracked; CI-runner era, runner decommissioned).

## 2026-12-16 P1: zram + branch protection
- Branch protection on `BIma-Creative-Tech/infra` main: PR required (0 approvals), required checks actionlint/gitleaks/semgrep/trivy-fs-config/hadolint/shellcheck, no force push, no deletion, admins not enforced (emergency path). Check: `gh api .../branches/main/protection` returns these values.
- PR #75 (merged, main c8fcb7f): role `sysctl_swap` gets zram (systemd-zram-generator, `linux-modules-extra-<kernel>` for every installed kernel image, no recommends; meta `linux-image-extra-virtual` rejected: pulled linux-image-generic + ~30 firmware packages).
  `fs.inotify.max_user_watches` in group_vars aligned to live runtime 1048576 (file had 524288; role would have lowered it).
  Slip: a worktree-local `ansible/collections` symlink got into the first commit; removed by a follow-up commit (force-push is blocked by hook); net PR diff clean.
- Applied from /opt/infra: `ansible-playbook site.yml --tags sysctl_swap --diff` → ok=18 changed=4 failed=0.
- Check: `zramctl` → /dev/zram0 zstd 3.9G; `swapon --show` → zram0 prio 100 above swapfiles (-2/-3); unit `systemd-zram-setup@zram0` active; re-run `--check` → changed=0;
  `zram.ko.zst` present for 6.8.0-155; 0 unhealthy containers; erp.expomedia.id 303 (login redirect), drms-kas 200, pace 200.
- Note: the 3.5 GiB already on /swapfile stays there (cold pages); new swap goes to zram. Not forcing `swapoff /swapfile` (heavy IO, no gain).
- Found: **reboot pending** (kernel 6.8.0-155 installed, 147 running) → P1b H2.

## 2026-12-16 P1b plan written (draft): PLAN-P1b-apps.md

## 2026-12-16 P1b answers (owner): Q1 default (remove e2e + pk_drms_stg__old), **Q2 PostGIS → move into the shared cluster**, **Q3 reboot now**, Q4 default (replace pacetara deployer with tag deploys).

## 2026-12-16 P1b H1 hygiene (done)
- Backup first: `/opt/infra/backups/saas-cleanup/20261216-101234-h1` (700/600): pg_dump -Fc of 4 e2e DBs + pk_drms_stg__old (temporarily ALLOW_CONNECTIONS true, set back) + control_plane_staging; e2e filestores, routes, 9 orphan filestores (tar). `pg_restore -l` lists 512–516 / 97 / 29 table-data entries.
- e2e tenants (jasa-kly8c, kopi3, resto, umkm-1k6q3), same procedure as 2026-10-04 (saas-progress.md): `provision-odoo-sso.sh --disable` (re-run → changed=0) → `render-client-route.sh --remove` (hosts 404) → `odoo db drop` (DB + filestore) → CP staging: clients/subscriptions `terminated`, environments absent/removed/disabled, audit `tenant.terminate` (system:ops). KC clients stay disabled; OIDC secret files not removed (secrets dir is off-limits for Claude).
- `DROP DATABASE pk_drms_stg__old` (0 sessions); drms-kas staging 200 after.
- Orphan staging filestores removed (9 folders, ~400 MB, archived): staging filestore list now = existing DBs only.
- `docker rm pw-e2e`, `docker builder prune -f` (4.07 GB), `docker image prune -f` (dangling only). Disk 105 G → 101 G used. Tagged rollback images untouched (19 GB reclaimable → later, keep last 2 tags).
- Check: 0 e2e DBs/filestores/routes; expomedia staging 200.

## 2026-12-16 P1b H2 reboot (owner: "reboot saja")
- Pre-checks: ssh via ssh.socket (enabled; generator listens 22 + 2221; ssh.service "disabled" = normal for socket activation), docker/containerd/ufw enabled, all running containers have restart policy unless-stopped/always, zram generator + modules for 6.8.0-155 present, last restic 01:30 OK.
- Reboot scheduled with `shutdown -r +2` ~10:45 WIB. **Post-reboot check pending**: `sudo bash /root/work/platform-inventory/post-reboot-check.sh`.
- Rebooted 10:31 WIB. Post-reboot check (10:34): kernel **6.8.0-155**, zram0 active (prio 100), swapfiles 0 B used, ssh 22+2221, ufw active, all sites 200/307,
  no unhealthy containers, **but `mailserver` Exited (255) "failed to set up container networking: Address already in use"** → mail ports 25/465/587/993 closed.
- Cause: `mail-mcp` (no fixed IP) started first and took 10.100.45.2 on `mail-mcp-mail`, mailserver's fixed IP.
- Fix (10:36): `docker stop mail-mcp && docker start mailserver && docker start mail-mcp` → mailserver .2, mail-mcp .3. Mail down ~4–5 min (10:31–10:36).
- Check: mailserver healthy, 25/465/587/993 open, mail queue empty, 48 containers running (same list as before reboot), `infra-healthcheck` passes
  and its RESOLVED email went out (swap alarm cleared by reboot), mcp-mail endpoint 403 (unchanged).
- Permanent fix: PR pins mail-mcp to `ipv4_address: 10.100.45.3`. Scan of all networks: `mail-mcp-mail` was the only network mixing fixed and dynamic IPs
  (`webmail-mail` has fixed IPs for all members).

## 2026-12-16 P1b A1 pacetara pin + limits (owner: "sekarang saja")
- PR #78 merged (main dc55471): third-party images tag@digest (running digests), cpus postgres 1.0 / redis 0.25 / s3 0.5 / backup 0.5 / deployer 0.25. Own images stay :latest until A4.
- Applied 10:45:38–10:46:09 WIB: `docker stop pacetara-deployer` → `/opt/infra` `checkout -B main origin/main` → `compose up -d --no-build --pull never`. Recreated postgres, redis, s3, backup, deployer; migrate + s3-init exit 0.
- Check: all healthy, NanoCpus set, Config.Image shows @sha256, pace 200, pace-admin 200, pace-api/health 200. Transient api/worker redis EAI_AGAIN/ETIMEDOUT only during the restart, 0 errors after. Deployer loop restarted. Worktree p1b-a1 removed.

## 2026-12-16 P1b A2 CI images → GHCR, rollout (owner OK per step)
- CI image jobs (push to GHCR only from main, Trivy HIGH/CRITICAL gate): web-expomedia#1 (fa28640), control-plane#18 (9643cc8), infra#79 keycloak (6de6ab8, base 26.8.1 → 26.8.3), led-website#9 (c2a5b4e, Next 16.5.2 / Payload 3.96.0 / sharp 0.35.6).
- Images are now pinned by **tag + digest in git** (not in the stack env file; deploy = PR, rollback = revert + pull/up):
  - ditled stg #80, prod #81 — `ghcr.io/bctech-adm/led-website:sha-c2a5b4e8b88e[-stg]` (DB + data backups in /root/ditled-{stg,prod}-backup).
  - control-plane stg #82, prod #84 — `ghcr.io/bima-creative-tech/control-plane:sha-9643cc8faa1e` (code == 6eb0052, no new migrations).
  - keycloak #85 — `ghcr.io/bima-creative-tech/keycloak:26.8.3-6de6ab88e663`, applied 15:20 WIB (~45 s SSO down). Realms migrated to 26.8.3
    → rollback to 26.8.1 needs a restore of `/root/keycloak-backup/keycloak-20261216-151850-pre-26.8.3.dump`.
- web-expomedia stg + prod: rendered template (image comes from WEB_IMAGE in the stack env file, which Claude may not edit) → owner re-ran
  `provision-web-client.sh` via `/root/work/expomedia-ghcr.sh staging|prod` (keeps a copy of the env file, reads current values with sed).
  Now `ghcr.io/bima-creative-tech/web-expomedia:sha-fa28640f82a1`. The re-render reset staging mem 192m → 256m (template = prod value)
  → #83: the script renders 192m for staging. #84 also tracks the prod odoo render.
- Checks after each step: containers healthy, pages/sitemaps 200, login/auth 200, no error logs; 48 containers healthy at the end.
- bct-website#7 + web-starter#4: Node 24.24.0 base (`sha256:15a7b52d…`) for the red scheduled Trivy (7 HIGH busybox/openssl).
- Open: fitlokal (source not in git; repo location to be decided by the owner).

## 2026-12-16 Web-client image in git (#87)
- Owner's client cannot run `!` → option 1: `provision-web-client.sh` renders the image (tag@digest) into the stack's
  `docker-compose.yml` (template placeholder `__WEB_IMAGE__`), no `WEB_IMAGE` in the env file. 5 stacks re-rendered;
  bct stg+prod moved to bct-website `sha-4513dbeee39d` (Node 24.24.0). Deploy = PR changing `image:`.

## 2026-12-16 P1b A3 deploy path (#88, #91) — owner: GitHub Actions, no approval gate (merge = approval)
- `infra-deploy` v2 (`--rev <sha40> <stack>...`): ff-sync `/opt/infra` to a main commit (clean tree, no submodule
  changes, umask 022), compose from the stack dir (honours `COMPOSE_FILE`; v1 used `-f` and would drop website
  overrides), waits for healthy (fixed in #91: `(health: starting)`), flock, allowlist `/etc/infra-deploy/stacks`
  from `deploy/stacks.txt`. Forced command `infra-deploy-ssh` for both keys of user `deploy` (admin + new CI key);
  stray pasted text line removed. Workflow `deploy.yml`, environment `production` (main only), secrets
  `DEPLOY_SSH_KEY`/`DEPLOY_KNOWN_HOSTS`; SSH connect retry ×3 (#91). Ansible tag `deploy_path`.
- Finding: role `users` task `authorized_keys admin` is `exclusive` with 1 key; admin had 4. Resolved 2026-12-17:
  owner kept only `infra_ssh_pubkey`, the other 3 (unused ≥ 1 month) removed via `--tags users`.
- Tests: forced command rejects shell/non-allowlisted/bad rev; dispatch deploy of starter; merge-triggered deploys
  of pacetara (#90, first attempt SSH timeout → rerun OK), ditled-stg (#93), ditled + pacetara (#94).

## 2026-12-16 P1b A4 pacetara (#89, #90)
- Overlay renamed `docker-compose.override.yml` (plain compose would start Caddy on 80/443). 7 app services pinned to
  `ghcr.io/bctech-adm/pacetara-*:8351952713c9@sha256:…` (= running content; `latest` is an index wrapping the same
  amd64 manifests). `pacetara-deployer` (docker.sock, auto-pull `latest`) removed. Pacetara in the deploy allowlist.
- Release automation: bctech-adm/pacetara PR #1 (CI job `release-infra` opens an auto-merge pin PR in infra;
  KEPUTUSAN #323). Waiting for the owner's `INFRA_RELEASE_TOKEN`. infra repo: allow auto-merge + delete branch on merge ON.
- Open: backup image non-root (pacetara repo Dockerfile).

## 2026-12-16 P1b A6 AI stacks (#92)
- `ai/9router`, `ai/ollama` compose in git; state stays in `/opt/9router` (data, env, scripts) and `/opt/ollama/models`
  via absolute paths. No restart (dry-run + up -d = Running). Old compose files renamed `*.moved-to-infra`.

## 2026-12-16 P1b X1 memory (#93–#95)
- Source: `infra_container_memory_*` (container-metrics.timer → textfile → Prometheus, 15 days). Peak working set sum
  9.5 GiB vs 30 GiB of limits; 0 OOM kills. Lowered: ditled-stg 768m→384m, ditled prod 1g→512m, pacetara-postgres
  1g→512m. Raised (often at limit): grafana 384m→512m (GOMEMLIMIT 440MiB), crowdsec 384m→512m, umami 256m→384m,
  webmail 128m→192m, node-exporter 32m→48m (GOMEMLIMIT 40MiB). Ollama stays 4g (owner). Untouched by design: Odoo
  (4 workers), pacetara-api (KTP OCR), Keycloak (heap follows limit). 47 containers healthy afterwards.
- Remaining P1b: A5 ditled-stg DB → shared cluster (needs the owner to change DATABASE_URI in the env file).

## 2026-12-16/17 P1b wrap-up (#97–#105, #10)
- #97: `pacetara_backups` volume added to restic `MEDIA_VOLUMES` (pacetara backups had never left the VPS: no
  rclone.conf, own PostGIS is not in the cluster dump). Manual restic run OK.
- Non-root pacetara (owner: uid-share): pacetara PR #2 (backup `USER 1000` + supercronic; s3/s3-init run as 1000 =
  seaweed), infra #98 pins backup `69ec786642bc`, temporary DS-0002 exception removed; volumes s3data + backups
  chowned 1000. s3 write/read/delete + manual backup.sh OK.
- Deploy SSH: #99 retry alternates 2221/22 (HostKeyAlias), #100 logs runner IP on failure. Intermittent runner→VPS
  connect timeouts remain (suspect CrowdSec CAPI blocklist covering some GitHub Actions ranges; unproven).
  Recovery: re-run the job or `infra-deploy --rev <sha> <stack>` locally.
- A4 release automation verified: pacetara CI job `release-infra` (secret `INFRA_RELEASE_TOKEN`, fine-grained,
  resource owner BIma-Creative-Tech) opened #102, auto-merged after 6 checks, deploy OK.
- fitlokal A2: source imported into private repo BIma-Creative-Tech/fitlokal-api (== live 0.2.0-202611071336),
  CI → GHCR (node 22.24.0-alpine pinned, npm removed from runtime, smoke test with Postgres); infra #101 pins
  `sha-cd10e35e0c73@sha256:22ce67ed…`, stack in the deploy allowlist; auto-deploy OK.
- SSH keys (#103): admin keeps only `infra_ssh_pubkey`; `--tags users` is now safe to run.
- A5 (#104, #105): ditled-stg uses the shared cluster (role/DB `ditled_stg`, network db-ditled-stg 10.100.32.0/24,
  pg_hba); dedicated DB container removed. 80 tables / 45720 rows identical after restore. Note: pg_hba.conf is a
  single-file bind mount → git checkout writes a new inode the container does not see; write in place, then reload.
- Old PRs: #11 closed (superseded), #10 merged (`.gitmodules` → GitHub URLs, pins unchanged).
- X4 done in #90/#98 (postgis, valkey, seaweedfs, tileserver pinned by digest).
- Remaining: X8/Q2 pacetara PostGIS → shared cluster (needs a PostGIS-capable cluster image = cluster restart window
  for all prod DBs); X6 root in ollama/9router (optional; crowdsec + mailserver need root).

## 2026-12-17 X8 pacetara PostGIS → shared cluster (owner Q2; #107–#111)
- Image (#107, #108): `ghcr.io/bima-creative-tech/postgres-postgis:16.16-postgis3.7.0-141813c569b5@sha256:acdd6b68…`
  = postgres:16.16-bookworm + PGDG PostGIS 3.7.0 (3.5 no longer on PGDG; 3.7 has no tiger_geocoder), gosu removed
  (Trivy: Go stdlib CVEs; image runs as 999). Name `postgres` on GHCR was denied (write_package) → `postgres-postgis`.
- Cluster swap (#109): 16.15 → 16.16, ~9 s outage 2026-12-17 02:33 WIB, all 46 containers healthy afterwards.
  16.16 REINDEX items (unconstrained bpchar btree, gist_trgm_ops): none in any DB. Backup
  `/root/pg-cluster-backup/pg_dumpall-20261217-022952-pre-16.16-postgis.sql.gz`.
- Role/DB (#110): `pacetara` owner (not superuser), connlimit 22, password = pacetara's POSTGRES_PASSWORD copied to
  `PG_PACETARA_PASSWORD` (pacetara env file unchanged), network db-pacetara 10.100.33.0/24, pg_hba written in place.
- Cutover (#111) ~07:36 WIB, < 1 min downtime: api/worker/backup stopped → `pg_dump -e postgis -e pg_trgm -e plpgsql
  -N tiger -N tiger_data -N topology` → old container stopped → extensions pre-created as superuser → `pg_restore
  --role=pacetara` with TOC minus EXTENSION/COMMENT ON EXTENSION/`spatial_ref_sys` data (no custom SRIDs) → 63 tables /
  14907 rows identical → merge = auto-deploy (migrate OK, /health database ok). Host `postgres` now = cluster.
- Note: old Alpine (musl) collation sorted byte-wise; cluster glibc en_US.utf8 → text ORDER BY may differ slightly.
- 2026-12-19: old container `pacetara-postgres` + volume `pacetara_pgdata` removed (2 days stable on the cluster,
  nightly backup dumps from the cluster). Kept: final dump `/root/pg-cluster-backup/pacetara-final-20261217-073612.dump`
  and a volume tarball `/root/pg-cluster-backup/pacetara_pgdata-volume-20261219-141911.tgz`.
- Rollback now: revert #111, `docker compose --profile own-db up -d postgres` (fresh empty volume) and restore the final
  dump into it; writes made after the 2026-12-17 cutover would be lost.
- pacetara DB now also in the cluster's per-DB restic dump (offsite).

## P7 — old Odoo 19 databases (2026-12-19)
- Dropped `expomedia_prod_v19`, `expomedia_prod_v20_try1`, `bct_prod_v19`, `demo_demo_v19` after final dumps in
  `/root/p7-final-20261219/`; old filestores removed from `odoo_pool_a_data`. Details: `docs/03-operations/odoo20-cutover.md`.
- Open: stop `odoo-pool-a` (unrouted); migrate staging hosts off `odoo-staging` (Odoo 19) before retiring it.

## Staging → Odoo 20 (2026-12-19)
- S0 #123 dbfilter; S1 expomedia_staging, S2 demo_staging fresh on `odoo20-staging`; S3 bcttest_staging dropped; staging
  default pool → staging20. Details: `docs/03-operations/odoo20-cutover.md` §Staging. Open: stop `odoo-staging`, P7-style
  cleanup ≥ 2026-12-26.
