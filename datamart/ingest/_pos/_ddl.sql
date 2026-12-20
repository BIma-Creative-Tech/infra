-- Profil ingest `pos` (BCTOne fnb/retail; owner 2026-12-20 Dashboard Penjualan). Schema {{schema}} = raw_<slug>_<env>.
-- Minimisasi data (ADR 0016 #1): tanpa pelanggan/kontak — hanya transaksi, produk, outlet, metode bayar, stok.
-- Nama tabel diawali pos_/retail_/stock_ agar tidak bertabrakan dengan tabel profil expomedia di union_tenants.
CREATE TABLE IF NOT EXISTS {{schema}}.odoo_user (id int PRIMARY KEY, name text, login text, keycloak_sub text,
  active boolean, can_see_value boolean, is_project_user boolean, is_ae boolean);
CREATE TABLE IF NOT EXISTS {{schema}}.pos_order (id int PRIMARY KEY, name text, state text, date_order timestamp,
  config_id int, amount_total numeric, amount_tax numeric, is_refund boolean);
CREATE TABLE IF NOT EXISTS {{schema}}.pos_order_line (id int PRIMARY KEY, order_id int, product_id int, qty numeric,
  price_subtotal numeric, price_subtotal_incl numeric);
CREATE TABLE IF NOT EXISTS {{schema}}.pos_payment (id int PRIMARY KEY, pos_order_id int, payment_method_id int,
  amount numeric);
CREATE TABLE IF NOT EXISTS {{schema}}.pos_payment_method (id int PRIMARY KEY, name text, type text);
CREATE TABLE IF NOT EXISTS {{schema}}.pos_config (id int PRIMARY KEY, name text, active boolean);
CREATE TABLE IF NOT EXISTS {{schema}}.pos_product (id int PRIMARY KEY, name text, category text, is_storable boolean,
  active boolean);
CREATE TABLE IF NOT EXISTS {{schema}}.retail_sale_order (id int PRIMARY KEY, name text, state text, date_order timestamp,
  amount_untaxed numeric, amount_total numeric);
CREATE TABLE IF NOT EXISTS {{schema}}.retail_sale_line (id int PRIMARY KEY, order_id int, product_id int, qty numeric,
  price_subtotal numeric, price_total numeric);
CREATE TABLE IF NOT EXISTS {{schema}}.stock_level (product_id int PRIMARY KEY, qty_on_hand numeric, min_qty numeric);
