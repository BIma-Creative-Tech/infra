# web/clients/fitlokal — API FitLokal (plan 21)

API aplikasi Android FitLokal (Fastify + Postgres): akun, sinkron, program latihan/rencana makan, scan foto lewat 9router,
validasi langganan Google Play. Host: `https://fitlokal-api.bimacreative.tech`. Plan: `docs/plans/21-fitlokal-api.md`.

**Data sensitif:** tabel `records` memuat profil kesehatan pengguna (penyakit, obat, lingkar perut). Perlakukan sebagai data
pribadi spesifik (UU PDP): jangan salin dump ke luar server tanpa enkripsi, jangan tulis isinya ke log.

## Letak

| Apa | Di mana |
|---|---|
| Sumber aplikasi (build image) | `/home/admin/src/fitlokal-api` (salinan folder `backend/` repo FitLokal, bukan git) |
| Stack | `/opt/infra/web/clients/fitlokal/` (`docker-compose.yml`, `.env` 600 root, `secrets/`) |
| Router Traefik | `/opt/infra/traefik/dynamic/clients/api-fitlokal-prod.yml` |
| Database | DB `fitlokal`, role `fitlokal` (owner) di Postgres shared, network `db-fitlokal` 10.100.31.0/24 |

## Pasang pertama kali (urut, satu verifikasi per langkah)

Prasyarat: DNS `fitlokal-api` A → 31.97.50.221, AAAA kosong (`dig +short … @1.1.1.1` dan `@8.8.8.8`).

```bash
# 1. Postgres: password, network, role+DB, pg_hba  (root)
cd /opt/infra/postgres && ./scripts/bootstrap.sh          # membuat PG_FITLOKAL_PASSWORD + network db-fitlokal
docker network connect db-fitlokal postgres               # live, tanpa recreate
# tambahkan baris pg_hba (sudah ada di repo postgres/conf/pg_hba.conf; salin ke lokasi aktif) lalu reload:
docker exec postgres psql -U postgres -c 'SELECT pg_reload_conf();'
./scripts/init-roles.sh
docker exec postgres psql -U postgres -c '\l' | grep fitlokal       # owner = fitlokal

# 2. Sumber + image  (tag eksplisit, mis. 0.1.0-YYYYMMDDHHMM)
mkdir -p /home/admin/src/fitlokal-api            # salin isi folder backend/ repo FitLokal ke sini
cd /home/admin/src/fitlokal-api && docker build -t api-fitlokal:<tag> .

# 3. Stack + .env
mkdir -p /opt/infra/web/clients/fitlokal/secrets && chmod 755 /opt/infra/web/clients/fitlokal/secrets
cp .env.example .env && chmod 600 .env && chown root:root .env     # isi semua nilai; FITLOKAL_TAG=<tag>
#   DATABASE_URL: pakai PG_FITLOKAL_PASSWORD dari /opt/infra/postgres/.env
#   NINE_ROUTER_API_KEY: buat key khusus FitLokal di dashboard 9router; NINE_ROUTER_MODEL = model yang mendukung gambar

# 4. Jalankan
cd /opt/infra/web/clients/fitlokal && docker compose up -d
docker compose ps                                  # healthy
docker logs --tail 50 api-fitlokal-prod            # migrasi berjalan, tidak ada error
docker exec api-fitlokal-prod node scripts/seed.js # sekali: 152 makanan + 9 program

# 5. Router (setelah DNS pre-check lolos)
cp /opt/infra/traefik/dynamic/clients/api-fitlokal-prod.yml …    # bila belum di lokasi aktif
docker exec traefik kill -HUP 1
curl -sS https://fitlokal-api.bimacreative.tech/health            # {"ok":true}
```

## Operasi

```bash
docker compose -f /opt/infra/web/clients/fitlokal/docker-compose.yml ps
docker logs --tail 100 api-fitlokal-prod
# update: salin sumber baru, docker build -t api-fitlokal:<tag-baru> ., ubah FITLOKAL_TAG di .env, docker compose up -d
# rollback: kembalikan FITLOKAL_TAG lama, docker compose up -d
# backup DB: docker exec postgres pg_dump -U postgres -Fc fitlokal > fitlokal.dump   (simpan terenkripsi)
```

Dataset makanan dapat diperbarui tanpa rilis APK lewat `POST /v1/admin/foods` (header `x-admin-token`), lihat README FitLokal.
