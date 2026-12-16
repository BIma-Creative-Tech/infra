# AI: 9router + Ollama (P1b A6, 2026-12-16)

Compose kedua stack sekarang di git. State tetap di luar repo dan dirujuk dengan path absolut:

| Stack | Compose (git) | State (tidak di git) | Catatan |
|---|---|---|---|
| 9router | `ai/9router/docker-compose.yml` | `/opt/9router/` — `data/` (SQLite), `.env` (600, secret), skrip `gen-env.sh`, `sqlite-snapshot.sh`, `apply-*.sh`, `keycloak/provision-9router-sso.sh` | API publik `https://9router.bimacreative.tech/v1/*`, dashboard hanya SSO (role `9router.access`). Rute Traefik `traefik/dynamic/platform/9router.yml`, pengecualian CRS + allowlist dashboard di `security/crowdsec/` (identik dengan salinan di `/opt/9router`). |
| ollama | `ai/ollama/docker-compose.yml` | `/opt/ollama/models` | Tanpa port host; 9router memanggil `http://ollama:11434` lewat network `9router_default` (milik project 9router → jalankan 9router dulu). Root di container (image resmi menyimpan model di `/root/.ollama`). |

Menjalankan / menerapkan perubahan: `cd /opt/infra/ai/<stack> && docker compose up -d`. Image dipin tag + digest; upgrade = PR
yang mengganti baris `image:`. Tidak ada di allowlist deploy otomatis (`deploy/stacks.txt`) — deploy manual.
Compose lama di `/opt/9router` dan `/opt/ollama` diganti nama menjadi `*.moved-to-infra` agar tidak ada dua sumber.
