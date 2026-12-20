-- Staging: gabungan raw_<slug>_<env>.pos_payment_method tenant profil _pos (Dashboard Penjualan); kosong bila belum ada tenant.
{{ union_tenants('pos_payment_method', empty="SELECT NULL::int AS id, NULL::text AS name, NULL::text AS type") }}
