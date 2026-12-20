-- Staging: gabungan raw_<slug>_<env>.pos_order tenant profil _pos (Dashboard Penjualan); kosong bila belum ada tenant.
{{ union_tenants('pos_order', empty="SELECT NULL::int AS id, NULL::text AS name, NULL::text AS state, NULL::timestamp AS date_order, NULL::int AS config_id, NULL::numeric AS amount_total, NULL::numeric AS amount_tax, NULL::boolean AS is_refund") }}
