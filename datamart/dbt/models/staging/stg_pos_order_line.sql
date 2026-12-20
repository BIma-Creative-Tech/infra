-- Staging: gabungan raw_<slug>_<env>.pos_order_line tenant profil _pos (Dashboard Penjualan); kosong bila belum ada tenant.
{{ union_tenants('pos_order_line', empty="SELECT NULL::int AS id, NULL::int AS order_id, NULL::int AS product_id, NULL::numeric AS qty, NULL::numeric AS price_subtotal, NULL::numeric AS price_subtotal_incl") }}
