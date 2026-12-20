-- Staging: gabungan raw_<slug>_<env>.retail_sale_line tenant profil _pos (Dashboard Penjualan); kosong bila belum ada tenant.
{{ union_tenants('retail_sale_line', empty="SELECT NULL::int AS id, NULL::int AS order_id, NULL::int AS product_id, NULL::numeric AS qty, NULL::numeric AS price_subtotal, NULL::numeric AS price_total") }}
