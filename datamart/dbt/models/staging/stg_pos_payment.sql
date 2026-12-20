-- Staging: gabungan raw_<slug>_<env>.pos_payment tenant profil _pos (Dashboard Penjualan); kosong bila belum ada tenant.
{{ union_tenants('pos_payment', empty="SELECT NULL::int AS id, NULL::int AS pos_order_id, NULL::int AS payment_method_id, NULL::numeric AS amount") }}
