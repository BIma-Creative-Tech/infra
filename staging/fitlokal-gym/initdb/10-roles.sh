#!/bin/bash
# Dijalankan sekali oleh image postgres saat volume masih kosong.
# gym_owner = pemilik tabel (migrasi). gym_login = aplikasi, hanya anggota gym_app, terikat RLS.
set -euo pipefail
psql -v ON_ERROR_STOP=1 -U postgres -v owner_pw="$(</run/secrets/pg_owner)" -v login_pw="$(</run/secrets/pg_login)" <<'SQL'
create role gym_app nologin;
create role gym_owner login password :'owner_pw' connection limit 5;
create role gym_login login password :'login_pw' connection limit 20;
grant gym_app to gym_login;
create database gym owner gym_owner;
revoke all on database gym from public;
grant connect on database gym to gym_login;
SQL
