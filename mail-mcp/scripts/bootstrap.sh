#!/usr/bin/env bash
# Bootstrap stack mail-mcp (ADR 0020). Idempoten. Jalankan sebagai root di VPS:
#   sudo /opt/infra/mail-mcp/scripts/bootstrap.sh            # network + .env (jika belum ada) + auth Traefik (jika belum ada)
#   sudo /opt/infra/mail-mcp/scripts/bootstrap.sh --rotate   # secret connector baru (connector Claude harus dibuat ulang)
# Secret connector TIDAK disimpan di repo: hanya hash apr1 di traefik/dynamic/platform/mail-mcp-auth.yml (di-.gitignore);
# nilai header ditulis ke /root/mail-mcp-connector-header.txt (600) untuk ditempel operator di dialog connector.
set -euo pipefail
INFRA=/opt/infra
STACK=$INFRA/mail-mcp
AUTH_YML=$INFRA/traefik/dynamic/platform/mail-mcp-auth.yml
HEADER_OUT=/root/mail-mcp-connector-header.txt
ROTATE=${1:-}

[[ $EUID -eq 0 ]] || { echo "jalankan sebagai root" >&2; exit 1; }

net() { # name subnet
  docker network inspect "$1" >/dev/null 2>&1 || docker network create --driver bridge --internal --subnet "$2" "$1" >/dev/null
  echo "network $1: $(docker network inspect "$1" --format '{{range .IPAM.Config}}{{.Subnet}}{{end}} internal={{.Internal}}')"
}
net mail-mcp-edge 10.100.44.0/24
net mail-mcp-mail 10.100.45.0/24

# Sambungkan live (compose traefik & mail juga mendeklarasikan network ini untuk recreate berikutnya).
docker network inspect mail-mcp-edge --format '{{range .Containers}}{{.Name}} {{end}}' | grep -qw traefik \
  || docker network connect mail-mcp-edge traefik
docker network inspect mail-mcp-mail --format '{{range .Containers}}{{.Name}} {{end}}' | grep -qw mailserver \
  || docker network connect --ip 10.100.45.2 mail-mcp-mail mailserver

if [[ ! -f $STACK/.env ]]; then
  install -m 600 -o root -g root "$STACK/.env.example" "$STACK/.env"
  echo "BUAT: $STACK/.env — isi MCP_EMAIL_SERVER_PASSWORD (password ade@bimacreative.tech) sebelum 'docker compose up -d'."
fi

if [[ ! -f $AUTH_YML || $ROTATE == --rotate ]]; then
  SECRET=$(openssl rand -hex 24)
  HASH=$(openssl passwd -apr1 "$SECRET")
  umask 077
  {
    echo "# DIBUAT mail-mcp/scripts/bootstrap.sh $(date -Iseconds) — JANGAN di-commit (.gitignore). Rotasi: bootstrap.sh --rotate."
    echo "http:"
    echo "  middlewares:"
    echo "    mail-mcp-auth:"
    echo "      basicAuth:"
    echo "        removeHeader: true"
    echo "        users:"
    echo "          - \"claude:$HASH\""
  } > "$AUTH_YML.tmp"
  chown 65532:65532 "$AUTH_YML.tmp"; chmod 400 "$AUTH_YML.tmp"; mv "$AUTH_YML.tmp" "$AUTH_YML"
  printf 'Basic %s\n' "$(printf 'claude:%s' "$SECRET" | base64 -w0)" > "$HEADER_OUT"
  chmod 600 "$HEADER_OUT"
  echo "AUTH: hash → $AUTH_YML ; nilai header Authorization → $HEADER_OUT (600). Traefik memuat ulang file otomatis."
fi
