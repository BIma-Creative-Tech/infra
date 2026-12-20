-- Profil `_repair` (bengkel & servis; owner 2026-12-20), dipakai bersama `_base` + `_pos`: Order Servis (repair.order)
-- dan suku cadang terpakai. Minimisasi data: tanpa pelanggan; nama unit = produk yang diservis.
CREATE TABLE IF NOT EXISTS {{schema}}.bengkel_repair (id int PRIMARY KEY, name text, state text, priority text,
  unit text, under_warranty boolean, create_date timestamp, schedule_date timestamp, done_date timestamp,
  sale_order_id int);
CREATE TABLE IF NOT EXISTS {{schema}}.bengkel_part (id int PRIMARY KEY, repair_id int, product_id int, qty numeric,
  line_type text);
