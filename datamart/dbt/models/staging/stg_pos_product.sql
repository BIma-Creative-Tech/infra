-- Staging: gabungan raw_<slug>_<env>.pos_product tenant profil _pos (Dashboard Penjualan); kosong bila belum ada tenant.
{{ union_tenants('pos_product', empty="SELECT NULL::int AS id, NULL::text AS name, NULL::text AS category, NULL::boolean AS is_storable, NULL::boolean AS active") }}
