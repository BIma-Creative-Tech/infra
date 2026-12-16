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
