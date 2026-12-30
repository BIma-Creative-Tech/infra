# ADR 0022 — Java Stunt opsi B: MySQL khusus staging untuk inventory/rental di dalam website

- **Status:** accepted (keputusan user 2026-12-30)
- **Tanggal:** 2026-12-30
- **Penulis:** Lead
- **Terkait:** ADR 0010 (network per konsumen), CLAUDE.md §0.9/§0.12/§3.5; repo web `sarangrumah/stunt-team-hub`
  (PR #5 guard auth, PR #6 fondasi ops).

## Context

1. Java Stunt punya opsi A: BCTOne/Odoo `bctone_jobrent*` di `javastunt.staging`. Klien minta alternatif: inventory,
   jasa rental, PO, opname, keuangan ringan, dan dashboard dibangun di dalam website mereka sendiri (tanpa Odoo).
2. Produksi website **tetap di Jagoan shared hosting** milik klien: cPanel Passenger menjalankan `deployment/app.js`
   (Express) dengan **MySQL**. Keputusan user 2026-12-30.
3. Platform kita tidak menjalankan MySQL/MariaDB (semua DB di Postgres bersama). Supaya staging meniru prod (dialek SQL,
   migrasi, collation), staging butuh MySQL.

## Decision

1. **Pengecualian terbatas:** satu container `mysql:8.0` (pin digest) **khusus staging** Java Stunt opsi B, stack
   `staging/javastunt-ops/`. Bukan layanan bersama; klien/proyek lain tidak boleh memakainya. Prod tidak pernah di VPS.
2. **Resource:** MySQL `cpus 0.5`, `mem_limit 512m`, `innodb-buffer-pool-size 128M`, `performance-schema OFF`,
   `max-connections 30`. API `cpus 0.5`/`256m`, migrate one-shot `192m`.
3. **Network:** `db-javastunt-ops-stg` `10.100.34.0/24` `internal` (blok `db-*`, ADR 0010), anggota MySQL + api + migrate.
   Tanpa port host. API juga di `web-edge` (Traefik → :3001).
4. **Secret** sebagai file (`secrets/*.secret`, tidak di git); app membaca `DB_PASSWORD_FILE`.
5. **Routing:** `javastunt-admin.staging.bimacreative.tech` (SPA admin + API, same-origin untuk cookie ops SameSite=Strict);
   `javastunt-web.staging…` path `/api/`, `/jobrent/` → api, sisanya SPA publik yang sudah ada (termasuk `/uploads/`, di-redirect ke CMS prod).
6. **Backup:** tidak ada (data uji; bisa di-reset dan di-seed ulang). Data asli klien tidak disimpan di staging tanpa
   persetujuan user.

## Consequences

- Satu engine DB tambahan untuk dipatch (staging saja). Hapus stack ini bila klien memilih opsi A atau setelah go-live
  opsi B selesai diuji.
- Opsi A (Odoo `javastunt.staging`) tetap berjalan tanpa perubahan sampai klien memilih.
