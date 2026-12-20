-- Staging: gabungan raw_<slug>_<env>.pos_config tenant profil _pos (Dashboard Penjualan); kosong bila belum ada tenant.
{{ union_tenants('pos_config', empty="SELECT NULL::int AS id, NULL::text AS name, NULL::boolean AS active") }}
