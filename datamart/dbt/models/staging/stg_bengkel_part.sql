-- Staging: gabungan raw_<slug>_<env>.bengkel_part tenant BCTOne (profil _repair); kosong bila belum ada tenant.
{{ union_tenants('bengkel_part', empty="SELECT NULL::int AS id, NULL::int AS repair_id, NULL::int AS product_id, NULL::numeric AS qty, NULL::text AS line_type") }}
