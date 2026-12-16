# Mail MCP (Claude custom connector) — runbook

ADR 0020. Stack `/opt/infra/mail-mcp`, container `mail-mcp`, URL `https://mcp-mail.bimacreative.tech/mcp`, mailbox `ade@bimacreative.tech`.

## Pasang (root)

```bash
cd /opt/infra/mail-mcp
sudo scripts/bootstrap.sh                 # network mail-mcp-edge/-mail + connect traefik/mailserver live, .env, auth Traefik
sudo nano .env                            # isi MCP_EMAIL_SERVER_PASSWORD (password ade@)
sudo docker compose up -d
sudo docker exec traefik kill -HUP 1        # file baru di dynamic/platform tidak selalu terdeteksi watch (13-12: router 404 sampai HUP)
sudo cat /root/mail-mcp-connector-header.txt   # nilai header untuk dialog connector (jangan dibagikan)
```

## Daftarkan di Claude (Duet / claude.ai)

Settings → Connectors → **Add custom connector**:
- Name: `Mail bimacreative (ade@)`
- URL: `https://mcp-mail.bimacreative.tech/mcp`
- Sign-in: **API key / Request headers** → header **`authorization`**, nilai = isi `/root/mail-mcp-connector-header.txt`
  (sudah termasuk awalan `Basic `), tandai Required. Bukan OAuth.

## Verifikasi

```bash
curl -s -o /dev/null -w '%{http_code}\n' https://mcp-mail.bimacreative.tech/mcp    # dari VPS: 403 (bukan IP Anthropic)
docker logs --tail 50 mail-mcp
docker exec traefik wget -qO- --header 'Content-Type: application/json' \
  --header 'Accept: application/json, text/event-stream' --header 'Host: mcp-mail.bimacreative.tech' \
  --post-data '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"t","version":"0"}}}' \
  http://mail-mcp:9557/mcp | head -c 300
```

## Rotasi secret

`sudo scripts/bootstrap.sh --rotate` → hapus connector di Claude → tambah ulang dengan nilai baru.

## Rollback

Lihat ADR 0020 §Konsekuensi.
