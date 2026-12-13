# ADR 0020 — Mail MCP: konektor kustom Claude ke mailbox DMS

- Status: Accepted (user 2026-12-13)
- Konteks keputusan: sesi Lead 2026-12-13

## Konteks

User ingin Claude Duet (dan claude.ai) bisa membaca dan mengirim email dari `mail.bimacreative.tech` (docker-mailserver).
Claude hanya menyediakan konektor bawaan Gmail/Microsoft 365; server IMAP lain harus lewat **custom connector** =
remote MCP server via HTTPS. Custom connector mendukung OAuth (CIMD/DCR/klien sendiri) atau **request header statis**
(`authorization`, `x-api-key`, `x-auth-token`; nilai dikirim apa adanya) — claude.com/docs/connectors/custom/add-unlisted.

## Keputusan

1. **Server MCP:** `ghcr.io/wh1isper/mcp-email-server:1.20.1` (pin digest). BSD-3-Clause, ±430★, rilis 2026-12-10,
   IMAP+SMTP, Streamable HTTP `/mcp`, kebijakan mutasi (`draft,organize,delete,send,append`), whitelist penerima,
   validasi Host/Origin. Alternatif dipertimbangkan: codefuturist/email-mcp (LGPL-3), n24q02m/email (Apache-2, OAuth
   bawaan, jauh lebih kecil komunitasnya).
2. **Mailbox & izin (keputusan user):** satu akun `ade@bimacreative.tech`; baca + `draft,send`; penerima `*`.
   `organize`, `delete`, `append`, `email_command`, unduh/isi lampiran = mati. Duet sendiri meminta persetujuan
   sebelum mengirim.
3. **Paparan:** `https://mcp-mail.bimacreative.tech/mcp` via Traefik saja; container tanpa port host, network
   `mail-mcp-edge` (10.100.44.0/24, internal, traefik+mail-mcp) dan `mail-mcp-mail` (10.100.45.0/24, internal,
   mailserver .2 + mail-mcp). IMAPS 993 / SMTPS 465 dengan verifikasi sertifikat (`extra_hosts`
   mail.bimacreative.tech → 10.100.45.2, pola ADR 0012).
4. **Auth:** server tidak punya auth HTTP → Traefik `basicAuth` (hash apr1, secret acak 48 hex, file
   `traefik/dynamic/platform/mail-mcp-auth.yml` di-.gitignore, dibuat `mail-mcp/scripts/bootstrap.sh`). Di dialog
   connector: header `authorization` = `Basic …`. Ditambah `ipAllowList` rentang outbound Anthropic
   (160.79.104.0/21, 153.61.208.0/20) — dibagi semua pelanggan Anthropic, jadi bukan kontrol tunggal.
   OAuth via Keycloak ditunda: butuh CIMD/DCR + resource metadata; header statis cukup untuk satu pemakai.
5. **WAF:** `crowdsec-ban-only` (tanpa AppSec) — body JSON-RPC berisi teks email bebas, rawan false positive.
6. **Resource:** 0.25 CPU / 256 MiB / pids 64, rootfs read-only, non-root 65534, cap_drop ALL.

## Konsekuensi

- Siapa pun yang memegang nilai header bisa membaca & mengirim dari ade@ → simpan hanya di dialog connector;
  rotasi `bootstrap.sh --rotate` lalu buat ulang connector (Claude tidak mengizinkan ubah auth setelah disimpan).
- Kiriman lewat MCP ikut rate limit outbound Postfix (ADR 0005, 20 s/tujuan Gmail).
- Password mailbox ade@ berubah → perbarui `mail-mcp/.env` lalu `docker compose up -d`.
- Rollback: `docker compose -f mail-mcp/docker-compose.yml down`, hapus `traefik/dynamic/platform/mail-mcp*.yml`,
  `docker network disconnect` traefik/mailserver dari kedua network, hapus A record `mcp-mail`.
