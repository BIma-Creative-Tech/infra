-- Profil `_base` (semua tenant BCTOne yang ditemukan otomatis): user + hak nilai, produk, Sales Order terkonfirmasi,
-- invoice pelanggan. Digabung dengan profil bisnis (`_pos`, `_jasa`, `_repair`) lewat ingest.sh <profile>=_base+…
-- Minimisasi data (ADR 0016 #1): tanpa pelanggan/kontak (nama pelanggan tidak diambil).
CREATE TABLE IF NOT EXISTS {{schema}}.odoo_user (id int PRIMARY KEY, name text, login text, keycloak_sub text,
  active boolean, can_see_value boolean, is_project_user boolean, is_ae boolean);
CREATE TABLE IF NOT EXISTS {{schema}}.pos_product (id int PRIMARY KEY, name text, category text, is_storable boolean,
  active boolean);
CREATE TABLE IF NOT EXISTS {{schema}}.retail_sale_order (id int PRIMARY KEY, name text, state text, date_order timestamp,
  amount_untaxed numeric, amount_total numeric);
CREATE TABLE IF NOT EXISTS {{schema}}.retail_sale_line (id int PRIMARY KEY, order_id int, product_id int, qty numeric,
  price_subtotal numeric, price_total numeric);
CREATE TABLE IF NOT EXISTS {{schema}}.biz_invoice (id int PRIMARY KEY, name text, move_type text, invoice_date date,
  invoice_date_due date, amount_untaxed numeric, amount_total numeric, amount_residual numeric, payment_state text);
-- 2026-12-20 (dashboard jasa/bengkel): status penagihan SO, kolom baru di AKHIR (COPY tanpa daftar kolom).
ALTER TABLE {{schema}}.retail_sale_order ADD COLUMN IF NOT EXISTS invoice_status text;
