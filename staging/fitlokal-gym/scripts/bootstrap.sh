#!/usr/bin/env bash
# Membuat secret staging FitLokal Gym bila belum ada. Aman diulang: file yang sudah ada tidak diubah, nilai tidak dicetak.
# Jalankan sebagai root, sekali sebelum `docker compose up -d` pertama.
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "harus root" >&2; exit 1; }
D="$(cd "$(dirname "${BASH_SOURCE[0]}")/../secrets" && pwd)"
# Service account Firebase harus sudah dipasang manual.
[[ -s "$D/fcm-sender.json" ]] || { echo "fcm-sender.json belum ada di $D" >&2; exit 1; }
umask 077
chmod 700 "$D"

for n in pg_superuser pg_owner pg_login; do
  if [[ -s "$D/$n.secret" ]]; then echo "$n: sudah ada"; else openssl rand -hex 32 > "$D/$n.secret"; echo "$n: dibuat"; fi
done

HOST=fitlokal-gym-stg-db:5432/gym
if [[ -s "$D/migrate.env" ]]; then echo "migrate.env: sudah ada"; else
  printf 'MIGRATE_DATABASE_URL=postgres://gym_owner:%s@%s\n' "$(<"$D/pg_owner.secret")" "$HOST" > "$D/migrate.env"
  echo "migrate.env: dibuat"
fi
# PHOTO_KEY hilang berarti foto yang sudah tersimpan tidak bisa dibuka lagi.
if [[ -s "$D/app.env" ]]; then echo "app.env: sudah ada"; else
  qr="$(openssl rand -hex 32)"; photo="$(openssl rand -base64 32)"
  printf 'DATABASE_URL=postgres://gym_login:%s@%s\nQR_SECRET=%s\nPHOTO_KEY=%s\n' "$(<"$D/pg_login.secret")" "$HOST" "$qr" "$photo" > "$D/app.env"
  echo "app.env: dibuat"
fi

# Dibaca uid 999 (postgres) dan uid 1000 (node) lewat bind mount. Dir 0700 root menutup akses dari host.
chown 999:999 "$D"/pg_*.secret; chmod 400 "$D"/pg_*.secret
chown 1000:1000 "$D/fcm-sender.json"; chmod 400 "$D/fcm-sender.json"
chmod 600 "$D"/*.env
echo "selesai"
