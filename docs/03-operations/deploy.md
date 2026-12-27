# Deploy stack lewat GitHub Actions (P1b A3, 2026-12-16)

Keputusan owner 2026-12-16: deploy otomatis dari GitHub Actions setelah merge ke `main`; key SSH user `deploy` dikunci
ke forced command. Image tiap stack di-pin **tag + digest di git** (compose), jadi deploy = merge PR.

## Alur

1. PR mengubah file di direktori stack (mis. baris `image:` di `web/clients/bct/docker-compose.yml`) → CI 6 cek hijau → merge.
2. Workflow `.github/workflows/deploy.yml`, job `plan`: file berubah (`before..sha`) → stack di `deploy/stacks.txt` yang
   direktorinya tersentuh. Tidak ada → selesai tanpa deploy.
3. Job `deploy` (environment **`production`**, **tanpa approval**: owner 2026-12-16 — merge PR yang sudah lolos CI = persetujuan) → SSH `deploy@31.97.50.221:2221` (retry exit 255 maks 4x bergantian port 2221/22, host key entri `[IP]:2221` via `HostKeyAlias`; 2026-12-16 dua kali timeout di 2221 tanpa jejak di sshd)
   dengan key CI → forced command `/usr/local/sbin/infra-deploy-ssh` hanya menerima `deploy <sha40> <stack>...` →
   `sudo /usr/local/sbin/infra-deploy --rev <sha40> <stack>...`.
4. `infra-deploy` (root): `flock`; `/opt/infra` harus di branch `main` tanpa perubahan tracked; `git fetch origin main`;
   rev harus ada di `origin/main`; fast-forward ke rev (umask 022) kecuali HEAD sudah memuatnya; **ditolak bila diff
   menyentuh submodule** (addons Odoo live → manual). Per stack, dari direktori stack (agar `COMPOSE_FILE` di `.env`
   ikut): `docker compose pull --quiet && docker compose up -d --remove-orphans`, lalu tunggu semua container healthy
   (maks 180 s; container `Exited` ≠ 0 / `unhealthy` → gagal). Log: `journalctl -t infra-deploy -t infra-deploy-ssh`.

Manual dari GitHub: Actions → deploy → *Run workflow* → isi stack (spasi). Manual di server (admin, tanpa sync git):
`sudo /usr/local/sbin/infra-deploy <stack>`.

## Proteksi `main`

Sejak 2026-12-27 (owner): `main` wajib lewat PR dengan 6 check (actionlint, gitleaks, semgrep, trivy-fs-config,
hadolint, shellcheck), 0 approval, force push dan hapus branch diblokir, dan **berlaku juga untuk admin**
(`enforce_admins`). Tidak ada yang bisa push langsung ke `main`, termasuk token CI repo aplikasi. Server hanya
`git fetch`, jadi `infra-deploy` tidak terpengaruh. Push darurat: matikan sementara "Do not allow bypassing" di
Settings → Branches, lalu nyalakan lagi.

## PR dari repo aplikasi

`bct-website` (`.github/workflows/deploy.yml`, G-56) membuat PR di repo ini dengan token `INFRA_PR_TOKEN`
(fine-grained PAT, hanya repo infra: Contents + Pull requests rw, Actions read; disimpan di environment `infra-pr`
repo bct-website, branch `main`):
- **Staging:** CI hijau di push `main` bct-website → PR `bot/bct-staging-sha-<12>` yang mengganti baris `image:`
  `staging/web-clients/bct/docker-compose.yml`, auto-merge setelah check hijau → deploy di atas.
- **Produksi:** Run workflow `deploy` di bct-website → PR `bot/bct-production-<tag>` yang menyalin image staging ke
  `web/clients/bct/docker-compose.yml`, hanya bila run deploy staging untuk image itu sukses. Owner merge = deploy.
- Rollback: revert PR bot. Mematikan: variable `INFRA_PR_ENABLED` ≠ `true` di bct-website, lalu tutup PR `bot/bct-*`
  yang masih terbuka. Pertama dipakai 2026-12-27: PR #189 (staging) dan #190 (prod) → `sha-a7f4930a980b`.

## Allowlist

`deploy/stacks.txt` (repo) → `/etc/infra-deploy/stacks` (ansible). Mengubahnya: PR, lalu di server
`cd /opt/infra/ansible && /opt/ansible-venv/bin/ansible-playbook site.yml --tags deploy_path --check --diff` → tanpa `--check`.
Sengaja tidak di allowlist: Odoo (submodule + `-u` modul), Keycloak (SSO), mail, Traefik, Postgres, observability,
DRMS (image via `.env`).

## Rollback

Revert PR → merge → deploy jalan lagi dengan commit revert. Migrasi DB (control-plane drizzle) hanya maju: cek dulu
seperti di `control-plane.md` §Rollback.

## Kunci & secret

- `authorized_keys` user `deploy` (ansible, `exclusive`): `infra_ssh_pubkey` (admin) + `deploy_ci_pubkey`, keduanya
  `restrict,command="/usr/local/sbin/infra-deploy-ssh"`. sshd `Match User deploy`: tanpa TTY/forwarding.
- GitHub environment `production` (repo infra): tanpa reviewer, hanya branch `main`; secret `DEPLOY_SSH_KEY` (private key CI) dan
  `DEPLOY_KNOWN_HOSTS` (`ssh-keyscan -p 2221` host). Rotasi: buat key baru → PR `deploy_ci_pubkey` → ansible → ganti secret.
- Task ansible `authorized_keys admin` (tag `users`) ber-`exclusive: true`: server = persis `infra_ssh_pubkey`
  (group_vars). 2026-12-17 owner memutuskan hanya kunci itu (SHA256:MsoLhFK1…) yang tetap; 3 kunci lain
  (athera-claude-migrate-20260929, ditled-deploy@laptop, hermes-desktop@rog-ade; tidak dipakai ≥ 1 bulan) dihapus
  lewat `--tags users` (check-mode: 1 perubahan). `--tags users` aman dijalankan lagi. Kunci admin baru = PR ke group_vars.
  Untuk deploy path pakai `--tags deploy_path`.

## Deploy gagal di koneksi SSH
Bila semua percobaan gagal (exit 255), commit sudah di main tetapi belum diterapkan. Dari VPS (root):
`infra-deploy --rev <sha40 merge commit> <stack>...` (jalur dan pemeriksaan sama), atau Re-run job di GitHub.
Contoh 2026-12-16: PR #98 → `infra-deploy --rev <sha> web/clients/pacetara` lokal.
