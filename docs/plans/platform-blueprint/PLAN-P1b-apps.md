# P1b: tidy every running app (D8). Draft, waiting for owner approval

Date: 2026-12-16. Read-only survey (docker inspect of 55 containers, compose files, extra Postgres containers).
Rules: one app per step, each step = PR + check + rollback; anything that recreates a prod container needs owner "ok" and a window.

## 1. Cross-cutting findings
| # | Finding | Evidence | Blueprint rule |
|---|---|---|---|
| X1 | Sum of `mem_limit` of running containers = **27.1 GiB** on a 15.6 GiB host (all containers have a limit; ollama alone 4 GiB) | docker inspect | memory safety |
| X2 | Images **built on the VPS** (no registry, no digest): `api-fitlokal`, `control-plane`, `infra/keycloak` (custom optimized), `web-ditled` (prod + stg), `web-expomedia:dev-7a97b41` | `docker images` (no registry prefix) | §1.4 images built in CI |
| X3 | Images on **`:latest`**: pacetara backend/api/worker/migrate, admin, web, wa-otp, backup (8 containers) | docker inspect | CLAUDE.md §0.12 no latest |
| X4 | Tag-only, no digest: postgis 16-3.5-alpine, valkey 8.1.11, seaweedfs 4.53, tileserver-gl v5.7.0, docker:29.9.3-cli, playwright | docker inspect | digest pin |
| X5 | **Docker socket** mounted in `pacetara-deployer` (auto-pull loop of `:latest`, recreates prod) = root-equivalent + unreviewed deploys | mounts + deploy-loop.sh | §6 deploy via forced-command key |
| X6 | Root user in: ollama, 9router, pacetara-backup, pacetara-postgres/redis/s3, crowdsec, mailserver (last two need root) | `.Config.User` empty | least privilege |
| X7 | No CPU limit: pacetara-postgres, -redis, -s3, -backup, -deployer | NanoCpus 0 | §3 limits on every container |
| X8 | Extra Postgres containers outside the shared cluster: `pacetara-postgres` (PostGIS 3.5 + topology, tiger_geocoder, pg_trgm; DB 24 MB), `web-ditled-stg-db` (DB 24 MB, plain) | psql | §1.1 one cluster |
| X9 | Leftovers: 4 e2e staging tenants (DB + route + filestore), `pk_drms_stg__old` DB, ~400 MB orphan staging filestores, exited `pw-e2e`, 5 old worktrees, ~20 GB reclaimable images/build cache, 7 kernel module dirs, **reboot pending** (kernel 6.8.0-155 installed, 147 running) | inventory | hygiene |
| X10 | Secret-bearing host backups in the tree: `*.env.bak-*` (4), `traefik/acme/*.json.bak-*` (8) | ls | owner decides (not touched) |

## 2. Per app
| App | Now | Target | Actions | Prod impact |
|---|---|---|---|---|
| **pacetara** (11 ctr, repo bctech-adm/pacetara) | `:latest` ×8, auto-deployer with docker.sock, own PostGIS, backup image root, no CPU limits on data services | CI builds tagged images (sha/semver) → GHCR; deploy by tag via the platform deploy path (forced-command key + allowlist), deployer removed; data services pinned by digest + CPU limits; backup image non-root | a) pin current running digests in compose (no change in what runs) b) add CPU limits c) CI in pacetara repo: tag images d) replace deployer with `infra-deploy pacetara <tag>` e) non-root backup image, drop the temp trivy/semgrep exception f) PostGIS: **keep own container** for now (see Q2) | a/b: recreate pacetara (~1 min) in a window; d: none if tags equal |
| **ditled** prod + stg | prod on shared cluster; stg own Postgres; images built on VPS | images via CI → GHCR; stg DB on shared cluster (`ditled_stg`, own role, connlimit) | move stg DB (dump/restore, switch env, stop old db), CI image build | stg only (~5 min) |
| **fitlokal** API | built on VPS, plan 21 | CI image → GHCR | CI + deploy by tag | recreate (~30 s) |
| **control-plane** (+ staging, workers) | `control-plane:6eb0052` built on VPS | CI image → GHCR | CI + deploy by tag | recreate |
| **web-expomedia** | `dev-7a97b41` built on VPS | CI image (release tag) | CI + tag | recreate |
| **keycloak** | `infra/keycloak:26.8.1-optimized` built on VPS | CI build of the optimized image → GHCR, digest pin | CI only; same version | recreate (~1 min, SSO blip) |
| **DRMS/proyekkas**, **bct web**, **web-starter**, **umami**, **observability**, **mail/webmail**, **traefik/crowdsec**, **mail-mcp** | already GHCR/official + digest pinned | — | none (only X1 limit review) | — |
| **9router**, **ollama** (`/opt/9router`, `/opt/ollama`, outside infra repo) | digest pinned, run as root, compose outside git | compose tracked in infra repo; non-root if the image allows | move compose into `/opt/infra/ai/{9router,ollama}` via PR, symlink-free; try `user:` | recreate (~10 s each) |
| **Odoo** | covered by PLAN.md P3–P6 | — | — | — |

## 3. Order (after P1 zram)
1. **H1 hygiene (no prod impact)**: remove e2e staging tenants via `tenant-state`/control-plane path, drop `pk_drms_stg__old`, orphan staging filestores, `pw-e2e`, image/build-cache prune of **unused** images only (not `docker system prune`), each with a list first.
2. **H2 reboot window** for kernel 6.8.0-155 (zram modules for 155 already installed by P1). Checks: all containers healthy, zram active after boot.
3. **A1 pacetara pin + limits** (a, b) in a window.
4. **A2 CI images** for fitlokal, control-plane, web-expomedia, ditled, keycloak (one PR per repo) + deploy by tag.
5. **A3 platform deploy path** (`infra-deploy` forced command + allowlist), then **A4 pacetara deployer removal** + backup non-root.
6. **A5 ditled-stg DB** → shared cluster.
7. **A6 9router/ollama** compose into infra repo.
8. **X1 memory review**: lower limits where peak usage (Prometheus `container_memory_working_set_bytes` 30 d max) is far below the limit.

## 4. Questions (default in brackets)
1. Remove e2e staging tenants (e2e-jasa, e2e-kopi3, e2e-resto, e2e-umkm) and `pk_drms_stg__old`? [yes, after a final dump to the archive]
2. pacetara PostGIS: move into the shared cluster (needs PostGIS in the platform Postgres image = new image for the shared cluster) or keep its own container? [keep own container, pinned + limited; revisit with PG17]
3. Reboot window for the pending kernel: when? [tonight 22:00 WIB, ~3 min downtime for everything]
4. pacetara auto-deploy: OK to replace the deployer with tag-based deploys triggered from pacetara CI? [yes]
