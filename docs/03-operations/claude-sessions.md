# Operasi — sesi Claude Code saat boot (`claude-sessions`)

Role Ansible `claude_sessions` (`ansible/roles/claude_sessions`). Setelah VPS reboot, service ini menyalakan sesi Claude
Code di tmux dengan Remote Control, sehingga bisa dibuka dari HP atau browser tanpa login SSH lebih dulu.

| Sesi | Folder kerja | Setelah reboot |
|---|---|---|
| `proyekkas` | `/home/admin` | langsung aktif |
| `proyekkas-2` | `/home/admin` | langsung aktif |
| `bctone-store` | `/home/admin` | langsung aktif |
| `infra-lead` | `/root` | menunggu konfirmasi trust (lihat §2) |

Daftar sesi diatur di `claude_sessions_list` (`defaults/main.yml` role), bukan di host. Sesi yang belum pernah diberi nama
dikenali dari link Remote Control-nya lewat `claude_sessions_links`.

## 1. Pasang atau ubah

```bash
cd /opt/infra/ansible
/opt/ansible-venv/bin/ansible-playbook site.yml --tags claude_sessions --check --diff
/opt/ansible-venv/bin/ansible-playbook site.yml --tags claude_sessions
```

Prasyarat: tmux, CLI `claude` milik root di `/root/.local/bin`, dan sudah login akun claude.ai (Remote Control
memerlukannya).

## 2. Cara kerja

- Untuk tiap nama, skrip melanjutkan percakapan terbaru yang memakai nama itu. Kalau tidak ada, percakapan baru dibuat.
- Sesi tmux yang sudah ada, dan percakapan yang sedang terbuka di terminal lain, dilewati, jadi `systemctl restart claude-sessions` tidak mengganggu sesi yang berjalan.
- Service hanya bekerja saat boot atau saat di-restart. Kalau Claude keluar, tmux tetap ada dengan shell biasa. Tutup dulu
  dengan `tmux kill-session -t <nama>`, lalu restart service.
- `KillMode=process`: menghentikan service tidak mematikan server tmux.
- **`infra-lead`**: Claude tidak menyimpan persetujuan trust untuk home folder, jadi `/root` ditanyakan setiap kali.
  Jalankan `tmux attach -t infra-lead`, lalu pilih "Yes, I trust this folder". Sebelum itu Remote Control belum aktif.
  Konfirmasi ini sengaja tidak diotomatiskan.

Keamanan: sesi berjalan sebagai **root** dan bisa dikendalikan dari akun claude.ai yang login di VPS. Akses ke akun itu
berarti akses ke host, jadi lindungi akunnya setara akses SSH.

## 3. Cek

```bash
systemctl status claude-sessions --no-pager
journalctl -u claude-sessions -b --no-pager
tmux ls
claude-sessions-start --dry-run      # percakapan yang akan dilanjutkan, tanpa menyalakan apa pun
```

Skrip gagal kalau `claude` tidak ditemukan di PATH; `OnFailure=infra-unit-failure@` lalu mengirim email.

## 4. Rollback

```bash
/opt/ansible-venv/bin/ansible-playbook site.yml --tags claude_sessions -e claude_sessions_state=absent
```

Sesi tmux yang sedang berjalan tidak ikut dihentikan.
