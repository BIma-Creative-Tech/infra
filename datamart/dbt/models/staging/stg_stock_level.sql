-- Staging: gabungan raw_<slug>_<env>.stock_level tenant profil _pos (Dashboard Penjualan); kosong bila belum ada tenant.
{{ union_tenants('stock_level', empty="SELECT NULL::int AS product_id, NULL::numeric AS qty_on_hand, NULL::numeric AS min_qty") }}
